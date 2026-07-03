import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:yapping_core/yapping_core.dart';

import 'hotkey_service.dart';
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
  AppSettings _settings = AppSettings();
  List<HistoryEntry> _history = [];
  Phase _phase = Phase.idle;
  String _status = '';
  String? _error;
  String _result = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final store = await SettingsStore.load();
    final settings = await store.readSettings();
    setState(() {
      _store = store;
      _settings = settings;
      _history = store.readHistory();
    });
    await _syncHotkey();
  }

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
      _result = '';
    });
    if (!await _recorder.hasPermission()) {
      setState(() => _error = 'Microphone permission denied');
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
      final entry = HistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: result.text,
        providerId: result.providerId,
        model: result.model,
        createdAt: DateTime.now(),
      );
      final history = [entry, ..._history];
      await _store?.writeHistory(history);
      await Clipboard.setData(ClipboardData(text: result.text));
      var status = 'Copied to clipboard';
      if (_settings.autoPaste && await _paste.isAccessAllowed()) {
        await _paste.pasteClipboard();
        status = 'Pasted into the focused app';
      }
      setState(() {
        _result = result.text;
        _history = history;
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
                        Phase.idle => 'Tap to dictate',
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
            if (_result.isNotEmpty) _resultCard(theme),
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
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_result),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _result));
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
