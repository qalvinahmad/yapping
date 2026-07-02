import 'package:flutter/material.dart';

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
  late final TextEditingController _groqKey;
  late final TextEditingController _openaiKey;
  late final TextEditingController _deepgramKey;
  late final TextEditingController _elevenlabsKey;
  late final TextEditingController _openrouterKey;
  late final TextEditingController _localServerUrl;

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
    _groqKey = TextEditingController(text: s.groqApiKey);
    _openaiKey = TextEditingController(text: s.openaiApiKey);
    _deepgramKey = TextEditingController(text: s.deepgramApiKey);
    _elevenlabsKey = TextEditingController(text: s.elevenlabsApiKey);
    _openrouterKey = TextEditingController(text: s.openrouterApiKey);
    _localServerUrl = TextEditingController(text: s.localServerUrl);
  }

  @override
  void dispose() {
    _groqKey.dispose();
    _openaiKey.dispose();
    _deepgramKey.dispose();
    _elevenlabsKey.dispose();
    _openrouterKey.dispose();
    _localServerUrl.dispose();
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
            if (_provider == ProviderChoice.openrouter || _llmCleanup)
              _keyField(_openrouterKey, 'OpenRouter API key', hint: 'sk-or-…'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('LLM cleanup after transcription'),
              subtitle: const Text('Uses your OpenRouter key'),
              value: _llmCleanup,
              onChanged: (value) => setState(() => _llmCleanup = value),
            ),
            Text(
              'Keys are stored only on this device and sent only to the provider you pick.',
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
