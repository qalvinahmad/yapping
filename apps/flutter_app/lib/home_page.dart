import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:yapping_core/yapping_core.dart';

import 'actions.dart';
import 'hotkey_service.dart';
import 'memory_engine.dart';
import 'memory_store.dart';
import 'paste_service.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'transcriber.dart';

enum Phase { idle, recording, processing }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _recorder = AudioRecorder();
  final _hotkeys = HotkeyService();
  final _paste = PasteService();

  SettingsStore? _store;
  MemoryStore? _memoryStore;
  AppSettings _settings = AppSettings();
  List<HistoryEntry> _history = [];
  List<InboxItem> _inbox = [];
  Map<String, List<RelatedDisplay>> _related = {};
  Phase _phase = Phase.idle;
  String _status = '';
  String? _error;
  bool _permissionBlocked = false;
  String _result = '';
  String? _translatedResult;
  String? _searchQuery;
  String? _summaryText;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final store = await SettingsStore.load();
    final settings = await store.readSettings();
    final memoryStore = await MemoryStore.open();
    setState(() {
      _store = store;
      _settings = settings;
      _history = store.readHistory();
      _memoryStore = memoryStore;
      _inbox = memoryStore.readAll();
      _related = _computeRelated(memoryStore, _inbox);
    });
    await _syncHotkey();
  }

  List<InboxItem> get _visibleInbox {
    final query = _searchQuery;
    if (query == null) return _inbox;
    final lower = query.toLowerCase();
    return _inbox.where((entry) {
      final item = entry.item;
      return item.title.toLowerCase().contains(lower) ||
          (item.details?.toLowerCase().contains(lower) ?? false);
    }).toList();
  }

  Map<String, List<RelatedDisplay>> _computeRelated(
    MemoryStore store,
    List<InboxItem> items,
  ) =>
      {for (final entry in items) entry.id: store.relatedTitles(entry.id)};

  Future<void> _syncHotkey() async {
    if (!HotkeyService.isSupported) return;
    if (_settings.hotkeyEnabled) {
      await _hotkeys.register(
        HotkeyService.fromJsonOrDefault(_settings.hotkeyJson),
        _toggleRecording,
      );
    } else {
      await _hotkeys.unregisterAll();
    }
  }

  @override
  void dispose() {
    _hotkeys.unregisterAll();
    _recorder.dispose();
    _memoryStore?.close();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    switch (_phase) {
      case Phase.idle:
        await _start();
      case Phase.recording:
        await _stopAndTranscribe();
      case Phase.processing:
        break;
    }
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _permissionBlocked = false;
      _result = '';
      _translatedResult = null;
    });
    if (!await _recorder.hasPermission()) {
      // Not every desktop platform implements permission_handler's status
      // check (e.g. Windows/Linux) — treat "unsupported" as "not blocked".
      bool permanentlyDenied = false;
      try {
        permanentlyDenied = await Permission.microphone.isPermanentlyDenied;
      } catch (_) {}
      setState(() {
        _error = permanentlyDenied
            ? 'Microphone permission denied — enable it in Settings to record.'
            : 'Microphone permission denied';
        _permissionBlocked = permanentlyDenied;
      });
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/yapping-${DateTime.now().millisecondsSinceEpoch}.wav';
    // WAV 16 kHz mono: what whisper servers expect, and the only container
    // (besides mp3) that OpenRouter input_audio accepts.
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    setState(() {
      _phase = Phase.recording;
      _status = 'Listening…';
    });
  }

  Future<void> _cancelRecording() async {
    final path = await _recorder.stop();
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    setState(() {
      _phase = Phase.idle;
      _status = '';
    });
  }

  /// Executes a matched Voice Command; returns the status text to show.
  Future<String> _runVoiceCommand(VoiceCommand command) async {
    switch (command) {
      case AddTaskCommand(:final title):
        final memoryStore = _memoryStore;
        if (memoryStore == null) return 'Task added: $title';
        final item = CapturedItem(kind: CapturedKind.task, title: title);
        final saved = await addCapturedItems(memoryStore, [item], _settings);
        setState(() {
          _inbox = [...saved, ..._inbox];
          _related = _computeRelated(memoryStore, _inbox);
        });
        return 'Task added: $title';
      case SearchCommand(:final query):
        final lower = query.toLowerCase();
        final count = _inbox.where((entry) {
          final item = entry.item;
          return item.title.toLowerCase().contains(lower) ||
              (item.details?.toLowerCase().contains(lower) ?? false);
        }).length;
        setState(() {
          _searchQuery = query;
          _summaryText = null;
        });
        return '$count result(s) for "$query"';
      case SummarizeCommand():
        final llm = makeLlm(_settings);
        if (llm == null) return 'Add an OpenRouter key or LLM endpoint to summarize';
        final recent = _history.take(5).map((h) => h.text).join('\n\n');
        if (recent.isEmpty) return 'No recent dictations to summarize';
        try {
          final summary = await llm.summarize(recent);
          setState(() {
            _summaryText = summary;
            _searchQuery = null;
          });
          return 'Summary ready';
        } catch (e) {
          return 'Summarize failed: $e';
        }
    }
  }

  Future<void> _stopAndTranscribe() async {
    final path = await _recorder.stop();
    if (path == null) {
      setState(() => _phase = Phase.idle);
      return;
    }
    setState(() {
      _phase = Phase.processing;
      _status = 'Transcribing…';
    });
    try {
      final result = await transcribeFile(
        path,
        _settings,
        onStatus: (status) {
          if (mounted) setState(() => _status = status);
        },
      );

      // Voice Commands: execute instead of showing a normal dictation result.
      if (result.command != null) {
        final commandStatus = await _runVoiceCommand(result.command!);
        setState(() {
          _result = '';
          _translatedResult = null;
          _status = commandStatus;
        });
        return;
      }

      final entry = HistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: result.text,
        providerId: result.providerId,
        model: result.model,
        createdAt: DateTime.now(),
      );
      final history = [entry, ..._history];
      await _store?.writeHistory(history);

      var inbox = _inbox;
      var related = _related;
      final memoryStore = _memoryStore;
      if (result.captured.isNotEmpty && memoryStore != null) {
        if (_settings.memoryEnabled) setState(() => _status = 'Linking related items…');
        final saved = await addCapturedItems(memoryStore, result.captured, _settings);
        inbox = [...saved, ..._inbox];
        related = _computeRelated(memoryStore, inbox);
      }

      // Instant Translation: the translated text is the useful paste target.
      final clipboardText = result.translatedText ?? result.text;
      await Clipboard.setData(ClipboardData(text: clipboardText));
      var status = 'Copied to clipboard';
      if (result.captured.isNotEmpty) {
        status = 'Copied — ${result.captured.length} item(s) captured to Inbox';
      }
      if (_settings.autoPaste && await _paste.isAccessAllowed()) {
        await _paste.pasteClipboard();
        status = 'Pasted into the focused app';
      }
      setState(() {
        _result = result.text;
        _translatedResult = result.translatedText;
        _history = history;
        _inbox = inbox;
        _related = related;
        _status = status;
      });
    } on TranscriptionException catch (e) {
      setState(() {
        _error = e.message;
        _status = '';
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _status = '';
      });
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
      setState(() => _phase = Phase.idle);
    }
  }

  Future<void> _openSettings() async {
    final updated = await showModalBottomSheet<AppSettings>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SettingsSheet(settings: _settings),
    );
    if (updated != null) {
      await _store?.writeSettings(updated);
      setState(() => _settings = updated);
      await _syncHotkey();
    }
  }

  Future<void> _clearHistory() async {
    await _store?.clearHistory();
    setState(() => _history = []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missingKey = providerNeedsKey(_settings);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Yapping',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            const SizedBox(height: 24),
            Center(child: _recordButton(theme)),
            const SizedBox(height: 16),
            Center(
              child: Text(
                missingKey
                    ? 'Add an API key in Settings (${_settings.provider.label})'
                    : switch (_phase) {
                        Phase.idle => _status.isEmpty ? 'Tap to dictate' : _status,
                        Phase.recording => 'Recording — tap to finish',
                        Phase.processing => _status,
                      },
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.outline),
                textAlign: TextAlign.center,
              ),
            ),
            if (_phase == Phase.recording)
              Center(
                child: TextButton(
                  onPressed: _cancelRecording,
                  child: const Text('Cancel'),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ),
            if (_permissionBlocked)
              Center(
                child: TextButton(
                  onPressed: openAppSettings,
                  child: const Text('Open Settings'),
                ),
              ),
            if (_result.isNotEmpty) _resultCard(theme),
            if (_summaryText != null) _summaryCard(theme),
            if (_inbox.isNotEmpty) ...[
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _searchQuery != null ? 'SEARCH: "$_searchQuery"' : 'AI INBOX',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.outline,
                      letterSpacing: 1.2,
                    ),
                  ),
                  if (_searchQuery != null)
                    TextButton(
                      onPressed: () => setState(() => _searchQuery = null),
                      child: const Text('Clear search'),
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      tooltip: 'Clear inbox',
                      onPressed: () async {
                        _memoryStore?.clear();
                        setState(() {
                          _inbox = [];
                          _related = {};
                        });
                      },
                    ),
                ],
              ),
              ..._visibleInbox.map((entry) => _inboxCard(theme, entry)),
            ],
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'HISTORY',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.outline,
                      letterSpacing: 1.2,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    tooltip: 'Clear history',
                    onPressed: _clearHistory,
                  ),
                ],
              ),
              ..._history.map((entry) => _historyCard(theme, entry)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _recordButton(ThemeData theme) {
    final color = switch (_phase) {
      Phase.idle => theme.colorScheme.primary,
      Phase.recording => theme.colorScheme.error,
      Phase.processing => theme.colorScheme.outline,
    };
    return Material(
      color: color,
      shape: const CircleBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _phase == Phase.processing ? null : _toggleRecording,
        child: SizedBox(
          width: 96,
          height: 96,
          child: Icon(
            switch (_phase) {
              Phase.idle => Icons.mic_none_rounded,
              Phase.recording => Icons.stop_rounded,
              Phase.processing => Icons.hourglass_top_rounded,
            },
            color: Colors.white,
            size: 34,
          ),
        ),
      ),
    );
  }

  Widget _resultCard(ThemeData theme) {
    final displayText = _translatedResult ?? _result;
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(displayText),
            if (_translatedResult != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Original: $_result',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: displayText));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Copied')),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(ThemeData theme) {
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_summaryText!),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => setState(() => _summaryText = null),
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ),
    );
  }

  static const _kindColors = <CapturedKind, Color>{
    CapturedKind.task: Color(0xFF2E7D43),
    CapturedKind.idea: Color(0xFFA06B1F),
    CapturedKind.reminder: Color(0xFFB04A4A),
    CapturedKind.journal: Color(0xFF6A4FB3),
    CapturedKind.note: Color(0xFF5A5FCF),
    CapturedKind.question: Color(0xFF2E7391),
    CapturedKind.shopping: Color(0xFFA83E77),
    CapturedKind.event: Color(0xFF3565A8),
  };

  Widget _kindChip(CapturedKind kind) {
    final color = _kindColors[kind] ?? const Color(0xFF5A5FCF);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        kind.name,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _inboxCard(ThemeData theme, InboxItem entry) {
    final item = entry.item;
    final meta = <String>[
      if (item.due != null) 'due: ${item.due}',
      if (item.person != null) item.person!,
      if (item.project != null) item.project!,
      if (item.priority != null) item.priority!.name,
      if (item.mood != null) 'mood: ${item.mood}',
      ...item.tags,
    ];
    final action = resolveAction(entry);
    final related = _related[entry.id] ?? const [];

    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: entry.done,
              onChanged: (value) {
                final updated = entry.copyWith(done: value ?? false);
                _memoryStore?.upsert(updated);
                setState(() {
                  _inbox = _inbox.map((e) => e.id == entry.id ? updated : e).toList();
                });
              },
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration:
                          entry.done ? TextDecoration.lineThrough : null,
                      color: entry.done ? theme.colorScheme.outline : null,
                    ),
                  ),
                  if (item.details != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        item.details!,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.outline),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _kindChip(item.kind),
                      ...meta.map((m) => Text(
                            m,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          )),
                    ],
                  ),
                  if (action != null || item.person != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (action?.kind == ItemActionKind.reminder)
                          _actionChip(
                            context,
                            Icons.notifications_none_rounded,
                            'Add reminder',
                            () => openGoogleCalendar(action!, details: item.details),
                          ),
                        if (action?.kind == ItemActionKind.calendar)
                          _actionChip(
                            context,
                            Icons.event_outlined,
                            'Add to calendar',
                            () => openGoogleCalendar(action!, details: item.details),
                          ),
                        if (item.person != null)
                          _actionChip(
                            context,
                            Icons.mail_outline_rounded,
                            'Email',
                            () => openMailto(entry),
                          ),
                      ],
                    ),
                  ],
                  if (related.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(Icons.link_rounded,
                              size: 14, color: theme.colorScheme.outline),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Related: ${related.map((r) => r.title).join(", ")}',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: theme.colorScheme.outline),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              tooltip: 'Delete item',
              onPressed: () {
                _memoryStore?.delete(entry.id);
                setState(() {
                  _inbox = _inbox.where((e) => e.id != entry.id).toList();
                  _related.remove(entry.id);
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionChip(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onPressed,
  ) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _historyCard(ThemeData theme, HistoryEntry entry) {
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: ListTile(
        title: Text(entry.text, maxLines: 3, overflow: TextOverflow.ellipsis),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${entry.createdAt.toLocal().toString().substring(0, 16)}'
            '  ·  ${entry.providerId}',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.outline),
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy_rounded, size: 18),
          tooltip: 'Copy',
          onPressed: () =>
              Clipboard.setData(ClipboardData(text: entry.text)),
        ),
      ),
    );
  }
}
