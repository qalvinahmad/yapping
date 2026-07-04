import 'package:flutter/material.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import 'hotkey_service.dart';
import 'paste_service.dart';
import 'settings_store.dart';

/// Bottom sheet returning the edited [AppSettings] via Navigator.pop.
class SettingsSheet extends StatefulWidget {
  final AppSettings settings;

  const SettingsSheet({super.key, required this.settings});

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late ProviderChoice _provider;
  late String _language;
  late bool _llmCleanup;
  late bool _captureEnabled;
  late bool _memoryEnabled;
  late bool _translateEnabled;
  late TranslateLanguage _translateTargetLanguage;
  late bool _commandsEnabled;
  late LocalModelChoice _localModel;
  late bool _hotkeyEnabled;
  late bool _autoPaste;
  late HotKey _hotKey;
  bool _pasteAccessAllowed = false;
  late final TextEditingController _groqKey;
  late final TextEditingController _openaiKey;
  late final TextEditingController _deepgramKey;
  late final TextEditingController _elevenlabsKey;
  late final TextEditingController _openrouterKey;
  late final TextEditingController _localServerUrl;
  late final TextEditingController _llmBaseUrl;

  static const _languages = {
    'auto': 'Auto-detect',
    'id': 'Indonesian',
    'en': 'English',
    'ja': 'Japanese',
    'ko': 'Korean',
    'zh': 'Chinese',
    'es': 'Spanish',
    'fr': 'French',
    'de': 'German',
  };

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    _provider = s.provider;
    _language = s.language;
    _llmCleanup = s.llmCleanup;
    _captureEnabled = s.captureEnabled;
    _memoryEnabled = s.memoryEnabled;
    _translateEnabled = s.translateEnabled;
    _translateTargetLanguage = s.translateTargetLanguage;
    _commandsEnabled = s.commandsEnabled;
    _localModel = s.localModel;
    _hotkeyEnabled = s.hotkeyEnabled;
    _autoPaste = s.autoPaste;
    _hotKey = HotkeyService.fromJsonOrDefault(s.hotkeyJson);
    _groqKey = TextEditingController(text: s.groqApiKey);
    _openaiKey = TextEditingController(text: s.openaiApiKey);
    _deepgramKey = TextEditingController(text: s.deepgramApiKey);
    _elevenlabsKey = TextEditingController(text: s.elevenlabsApiKey);
    _openrouterKey = TextEditingController(text: s.openrouterApiKey);
    _localServerUrl = TextEditingController(text: s.localServerUrl);
    _llmBaseUrl = TextEditingController(text: s.llmBaseUrl);
    // Drives the conditional OpenAI-embeddings-fallback field below.
    _llmBaseUrl.addListener(() => setState(() {}));
    _checkPasteAccess();
  }

  Future<void> _checkPasteAccess() async {
    final allowed = await PasteService().isAccessAllowed();
    if (mounted) setState(() => _pasteAccessAllowed = allowed);
  }

  @override
  void dispose() {
    _groqKey.dispose();
    _openaiKey.dispose();
    _deepgramKey.dispose();
    _elevenlabsKey.dispose();
    _openrouterKey.dispose();
    _localServerUrl.dispose();
    _llmBaseUrl.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(AppSettings(
      provider: _provider,
      language: _language,
      groqApiKey: _groqKey.text.trim(),
      openaiApiKey: _openaiKey.text.trim(),
      deepgramApiKey: _deepgramKey.text.trim(),
      elevenlabsApiKey: _elevenlabsKey.text.trim(),
      openrouterApiKey: _openrouterKey.text.trim(),
      localServerUrl: _localServerUrl.text.trim(),
      llmCleanup: _llmCleanup,
      captureEnabled: _captureEnabled,
      memoryEnabled: _memoryEnabled,
      translateEnabled: _translateEnabled,
      translateTargetLanguage: _translateTargetLanguage,
      commandsEnabled: _commandsEnabled,
      llmBaseUrl: _llmBaseUrl.text.trim(),
      localModel: _localModel,
      hotkeyEnabled: _hotkeyEnabled,
      autoPaste: _autoPaste,
      hotkeyJson: _hotKey.toJson(),
    ));
  }

  Widget _keyField(TextEditingController controller, String label,
      {String? hint, bool obscure = true}) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Text(
          text,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.outline,
            letterSpacing: 1.2,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Settings', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<ProviderChoice>(
              initialValue: _provider,
              decoration: const InputDecoration(
                labelText: 'Provider',
                border: OutlineInputBorder(),
              ),
              items: ProviderChoice.values
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                  .toList(),
              onChanged: (value) =>
                  setState(() => _provider = value ?? _provider),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: const InputDecoration(
                labelText: 'Language',
                border: OutlineInputBorder(),
              ),
              items: _languages.entries
                  .map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (value) =>
                  setState(() => _language = value ?? _language),
            ),
            if (_provider == ProviderChoice.local) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<LocalModelChoice>(
                initialValue: _localModel,
                decoration: const InputDecoration(
                  labelText: 'On-device model (downloads on first use)',
                  border: OutlineInputBorder(),
                ),
                items: LocalModelChoice.values
                    .map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.label)))
                    .toList(),
                onChanged: (value) =>
                    setState(() => _localModel = value ?? _localModel),
              ),
            ],
            if (_provider == ProviderChoice.groq)
              _keyField(_groqKey, 'Groq API key', hint: 'gsk_…'),
            if (_provider == ProviderChoice.openai)
              _keyField(_openaiKey, 'OpenAI API key', hint: 'sk-…'),
            if (_provider == ProviderChoice.deepgram)
              _keyField(_deepgramKey, 'Deepgram API key'),
            if (_provider == ProviderChoice.elevenlabs)
              _keyField(_elevenlabsKey, 'ElevenLabs API key'),
            if (_provider == ProviderChoice.localServer)
              _keyField(_localServerUrl, 'Server URL',
                  hint: 'http://127.0.0.1:8080/v1', obscure: false),
            if (_provider == ProviderChoice.openrouter ||
                _llmCleanup ||
                _captureEnabled ||
                _translateEnabled)
              _keyField(_openrouterKey, 'OpenRouter API key', hint: 'sk-or-…'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('LLM cleanup after transcription'),
              subtitle: const Text('Uses OpenRouter or the LLM endpoint below'),
              value: _llmCleanup,
              onChanged: (value) => setState(() => _llmCleanup = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('AI Capture'),
              subtitle:
                  const Text('Extract tasks, ideas & notes into the AI Inbox'),
              value: _captureEnabled,
              onChanged: (value) => setState(() => _captureEnabled = value),
            ),
            if (_llmCleanup || _captureEnabled || _translateEnabled)
              _keyField(
                _llmBaseUrl,
                'LLM endpoint (optional, e.g. Ollama)',
                hint: 'http://localhost:11434/v1 — empty = OpenRouter',
                obscure: false,
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Instant Translation'),
              subtitle: const Text('Show the result translated into another language'),
              value: _translateEnabled,
              onChanged: (value) => setState(() => _translateEnabled = value),
            ),
            if (_translateEnabled) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<TranslateLanguage>(
                initialValue: _translateTargetLanguage,
                decoration: const InputDecoration(
                  labelText: 'Translate to',
                  border: OutlineInputBorder(),
                ),
                items: TranslateLanguage.values
                    .map((l) => DropdownMenuItem(value: l, child: Text(l.label)))
                    .toList(),
                onChanged: (value) => setState(
                    () => _translateTargetLanguage = value ?? _translateTargetLanguage),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Memory Engine'),
              subtitle: const Text(
                  'Embed captured items and auto-link related ones'),
              value: _memoryEnabled,
              onChanged: (value) => setState(() => _memoryEnabled = value),
            ),
            if (_memoryEnabled &&
                _llmBaseUrl.text.trim().isEmpty &&
                _provider != ProviderChoice.openai)
              _keyField(
                _openaiKey,
                'OpenAI API key (embeddings fallback)',
                hint: 'sk-… — used only when the LLM endpoint above is empty',
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Voice Commands'),
              subtitle: const Text(
                  '"tambah tugas …", "cari …", "ringkas" instead of dictation'),
              value: _commandsEnabled,
              onChanged: (value) => setState(() => _commandsEnabled = value),
            ),
            if (HotkeyService.isSupported) ...[
              _sectionLabel(theme, 'DESKTOP'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Global hotkey'),
                subtitle:
                    const Text('Start/stop dictation from any application'),
                value: _hotkeyEnabled,
                onChanged: (value) => setState(() => _hotkeyEnabled = value),
              ),
              if (_hotkeyEnabled)
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Shortcut (click, then press keys)',
                    border: OutlineInputBorder(),
                  ),
                  child: HotKeyRecorder(
                    initalHotKey: _hotKey,
                    onHotKeyRecorded: (hotKey) => setState(() {
                      _hotKey = HotKey(
                        key: hotKey.key,
                        modifiers: hotKey.modifiers,
                        scope: HotKeyScope.system,
                      );
                    }),
                  ),
                ),
              if (PasteService.isSupported)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-paste'),
                  subtitle: const Text(
                      'Type the result into the focused app (Cmd/Ctrl+V)'),
                  value: _autoPaste,
                  onChanged: (value) => setState(() => _autoPaste = value),
                ),
              if (_autoPaste && !_pasteAccessAllowed)
                OutlinedButton(
                  onPressed: () async {
                    await PasteService().requestAccess();
                    await _checkPasteAccess();
                  },
                  child:
                      const Text('Grant Accessibility access (macOS)'),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'Keys are stored in the OS secure store (Keychain / Keystore / '
              'DPAPI) and sent only to the provider you pick.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.outline),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
