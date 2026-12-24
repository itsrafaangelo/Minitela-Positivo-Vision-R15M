import 'package:flutter/material.dart';

/// Interruptor da inicialização automática com o sistema.
class AutostartSwitch extends StatelessWidget {
  const AutostartSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile(
        key: const Key('autostart-switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Iniciar com o sistema'),
        subtitle: Text(
          'Abre a Minitela automaticamente ao entrar na sessão.',
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}

/// Formulário da chave da Current Weather API 2.5.
class OpenWeatherApiForm extends StatelessWidget {
  const OpenWeatherApiForm({
    super.key,
    required this.controller,
    required this.onSave,
    this.error,
    this.saveLabel = 'Salvar',
    this.onSkip,
  });

  final TextEditingController controller;
  final VoidCallback onSave;
  final String? error;
  final String saveLabel;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cadastre a chave da API OpenWeather para consultar o clima. '
          'A chave fica salva neste computador.',
          style: TextStyle(
            color: colors.onSurfaceVariant,
            fontSize: 13,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('openweather-api-key'),
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Chave da API OpenWeather',
          ),
          onSubmitted: (_) => onSave(),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: TextStyle(color: colors.error, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            if (onSkip != null)
              TextButton(
                key: const Key('openweather-api-skip'),
                onPressed: onSkip,
                child: const Text('Agora não'),
              ),
            FilledButton(
              key: const Key('openweather-api-save'),
              onPressed: onSave,
              child: Text(saveLabel),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> showOpenWeatherSettings({
  required BuildContext context,
  required String currentKey,
  required Future<void> Function(String apiKey) onSave,
  required bool autostartEnabled,
  required Future<void> Function(bool enabled) onAutostartChanged,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      return _OpenWeatherSettingsDialog(
        currentKey: currentKey,
        onSave: onSave,
        autostartEnabled: autostartEnabled,
        onAutostartChanged: onAutostartChanged,
      );
    },
  );
}

class _OpenWeatherSettingsDialog extends StatefulWidget {
  const _OpenWeatherSettingsDialog({
    required this.currentKey,
    required this.onSave,
    required this.autostartEnabled,
    required this.onAutostartChanged,
  });

  final String currentKey;
  final Future<void> Function(String apiKey) onSave;
  final bool autostartEnabled;
  final Future<void> Function(bool enabled) onAutostartChanged;

  @override
  State<_OpenWeatherSettingsDialog> createState() =>
      _OpenWeatherSettingsDialogState();
}

class _OpenWeatherSettingsDialogState
    extends State<_OpenWeatherSettingsDialog> {
  late final TextEditingController _controller;
  late bool _autostartEnabled;
  String? _error;
  String? _autostartError;
  bool _saving = false;
  bool _savingAutostart = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentKey);
    _autostartEnabled = widget.autostartEnabled;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _controller.text.trim();
    if (key.isEmpty) {
      setState(() => _error = 'Informe a chave da API OpenWeather.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await widget.onSave(key);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _setAutostart(bool enabled) async {
    setState(() {
      _savingAutostart = true;
      _autostartError = null;
    });
    try {
      await widget.onAutostartChanged(enabled);
      if (mounted) {
        setState(() => _autostartEnabled = enabled);
      }
    } catch (caught) {
      if (mounted) {
        setState(() => _autostartError = caught.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _savingAutostart = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      key: const Key('settings-dialog'),
      title: const Text('Configuração'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AutostartSwitch(
              value: _autostartEnabled,
              onChanged: _savingAutostart ? null : _setAutostart,
            ),
            if (_autostartError != null) ...[
              const SizedBox(height: 8),
              Text(
                _autostartError!,
                style: TextStyle(color: colors.error, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            OpenWeatherApiForm(
              controller: _controller,
              error: _error,
              onSave: _saving ? () {} : _save,
            ),
          ],
        ),
      ),
    );
  }
}
