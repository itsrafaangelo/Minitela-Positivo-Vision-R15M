import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:window_manager/window_manager.dart';

import '../config/autostart.dart';
import '../config/settings_store.dart';
import '../runtime_deps.dart';
import '../update/app_update.dart';
import '../protocol/registers.dart';
import '../serial/serial_ports.dart';
import '../state/minitela_controller.dart';
import '../state/minitela_view.dart';
import '../theme/adwaita_theme.dart';
import '../theme/gnome_appearance.dart';
import '../tray/minitela_tray.dart';
import 'preview/page_preview.dart';
import 'settings_dialog.dart';
import 'weather_card.dart';

class MinitelaApp extends ConsumerWidget {
  const MinitelaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(gnomeAppearanceProvider);
    final theme = adwaitaTheme(appearance);
    ref.listen<GnomeAppearance>(gnomeAppearanceProvider, (previous, next) {
      unawaitedWindowBackground(next);
    });
    return Sizer(
      builder: (context, orientation, deviceType) {
        return MaterialApp(
          title: 'Minitela',
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: theme,
          themeMode: appearance.isDark ? ThemeMode.dark : ThemeMode.light,
          home: const HomePage(),
        );
      },
    );
  }
}

final autostartProvider = Provider<Autostart>((ref) => Autostart());

final appUpdateClientProvider =
    Provider<AppUpdateClient>((ref) => AppUpdateClient());

void unawaitedWindowBackground(GnomeAppearance appearance) {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  windowManager.setBackgroundColor(adwaitaWindowColor(appearance));
}

class HomePage extends HookConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(minitelaControllerProvider);
    final controller = ref.read(minitelaControllerProvider.notifier);
    final appearance = ref.watch(gnomeAppearanceProvider);
    final store = ref.read(settingsStoreProvider);
    final autostart = ref.read(autostartProvider);
    final note = useTextEditingController(text: view.noteText);
    final settings = useState<AppSettings?>(null);
    final apiPrompt = useState(false);
    final autostartPrompt = useState(false);
    final apiKeyField = useTextEditingController();
    final apiPromptError = useState<String?>(null);
    final autostartPromptError = useState<String?>(null);
    final availableUpdate = useState<AppRelease?>(null);
    final updateClient = ref.read(appUpdateClientProvider);
    final winePrompt = useState(false);
    final winePromptError = useState<String?>(null);
    final wineInstalling = useState(false);

    useEffect(() {
      unawaitedWindowBackground(appearance);
      return null;
    }, [appearance]);

    useEffect(() {
      final tray = MinitelaTray(onShowPage: controller.showPage);
      tray.start();
      return () {
        tray.dispose();
      };
    }, const []);

    useEffect(() {
      if (note.text != view.noteText && view.noteText.isNotEmpty) {
        note.text = view.noteText;
      }
      return null;
    }, [view.noteText]);

    useEffect(() {
      store.load().then((loaded) {
        settings.value = loaded;
        apiKeyField.text = loaded.apiKey;
        if (!loaded.autostartPromptSeen) {
          autostartPrompt.value = true;
        } else if (!loaded.hasApiKey && !loaded.apiPromptSeen) {
          apiPrompt.value = true;
        }
      });
      updateClient.availableUpdate().then((release) {
        availableUpdate.value = release;
      });
      if (!Platform.environment.containsKey('FLUTTER_TEST') &&
          Platform.isLinux &&
          !const RuntimeDeps().wineReady) {
        winePrompt.value = true;
      }
      return null;
    }, const []);

    Future<void> saveApiKey(String apiKey,
        {required bool markPromptSeen}) async {
      final current = settings.value ?? await store.load();
      final next = current.copyWith(
        apiKey: apiKey,
        apiPromptSeen: markPromptSeen || current.apiPromptSeen,
      );
      await store.save(next);
      settings.value = next;
      apiKeyField.text = next.apiKey;
    }

    Future<void> finishAutostartPrompt({required bool enable}) async {
      autostartPromptError.value = null;
      try {
        if (enable) {
          await autostart.setEnabled(true);
        }
      } catch (caught) {
        autostartPromptError.value = caught.toString();
        return;
      }
      final current = settings.value ?? await store.load();
      final next = current.copyWith(autostartPromptSeen: true);
      await store.save(next);
      settings.value = next;
      autostartPrompt.value = false;
      if (!next.hasApiKey && !next.apiPromptSeen) {
        apiPrompt.value = true;
      }
    }

    final flashing = view.flashProgress != null;
    return Scaffold(
      body: Stack(
        children: [
          AbsorbPointer(
            absorbing: flashing,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 280,
                  child: _Sidebar(
                    view: view,
                    controller: controller,
                    updateAvailable: availableUpdate.value != null,
                    onOpenSettings: () async {
                      final current = settings.value ?? await store.load();
                      if (!context.mounted) {
                        return;
                      }
                      final autostartEnabled = await autostart.isEnabled();
                      if (!context.mounted) {
                        return;
                      }
                      await showOpenWeatherSettings(
                        context: context,
                        currentKey: current.apiKey,
                        onSave: (apiKey) =>
                            saveApiKey(apiKey, markPromptSeen: true),
                        autostartEnabled: autostartEnabled,
                        onAutostartChanged: autostart.setEnabled,
                        update: availableUpdate.value,
                        onUpdate: (release) async {
                          final file = await updateClient.download(release);
                          await updateClient.open(file);
                        },
                      );
                    },
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PageBar(view: view, controller: controller),
                      const Divider(height: 1),
                      Expanded(
                        child: _PageBody(
                          view: view,
                          controller: controller,
                          note: note,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (flashing) _FlashModal(progress: view.flashProgress!),
          if (autostartPrompt.value)
            _AutostartPromptModal(
              error: autostartPromptError.value,
              onEnable: () => finishAutostartPrompt(enable: true),
              onSkip: () => finishAutostartPrompt(enable: false),
            ),
          if (winePrompt.value && !autostartPrompt.value && !apiPrompt.value)
            _WinePromptModal(
              error: winePromptError.value,
              installing: wineInstalling.value,
              onInstall: () async {
                winePromptError.value = null;
                wineInstalling.value = true;
                try {
                  await const RuntimeDeps().installWine();
                  winePrompt.value = false;
                } catch (caught) {
                  winePromptError.value = caught.toString();
                } finally {
                  wineInstalling.value = false;
                }
              },
              onSkip: () => winePrompt.value = false,
            ),
          if (apiPrompt.value)
            _ApiPromptModal(
              controller: apiKeyField,
              error: apiPromptError.value,
              onSave: () async {
                final key = apiKeyField.text.trim();
                if (key.isEmpty) {
                  apiPromptError.value = 'Informe a chave da API OpenWeather.';
                  return;
                }
                await saveApiKey(key, markPromptSeen: true);
                apiPrompt.value = false;
                apiPromptError.value = null;
              },
              onSkip: () async {
                await saveApiKey(
                  settings.value?.apiKey ?? '',
                  markPromptSeen: true,
                );
                apiPrompt.value = false;
              },
            ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.view,
    required this.controller,
    required this.onOpenSettings,
    this.updateAvailable = false,
  });

  final MinitelaView view;
  final MinitelaController controller;
  final VoidCallback onOpenSettings;
  final bool updateAvailable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              key: const Key('sidebar-scroll'),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: colors.primary.withValues(alpha: 0.45)),
                      ),
                      child: Icon(Icons.monitor, color: colors.primary),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Minitela',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                          Text(
                            'Tela auxiliar 240×240',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('open-settings'),
                      tooltip: updateAvailable
                          ? 'Configuração · atualização disponível'
                          : 'Configuração',
                      onPressed: onOpenSettings,
                      icon: Badge(
                        isLabelVisible: updateAvailable,
                        child: const Icon(Icons.settings_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _statusPill(
                    view.connected ? 'Conectada' : 'Desconectada',
                    view.connected
                        ? AdwaitaColors.success
                        : colors.onSurfaceVariant,
                  ),
                ),
                if (!view.inDialout) ...[
                  const SizedBox(height: 12),
                  _banner(
                    context,
                    AdwaitaColors.warning,
                    'Seu usuário não está no grupo dialout, então o Fedora bloqueia a porta serial. '
                    'No terminal: sudo usermod -aG dialout \$USER. Depois saia da sessão e entre de novo.',
                  ),
                ],
                if (view.error != null) ...[
                  const SizedBox(height: 12),
                  _banner(context, colors.error, view.error!),
                ],
                const SizedBox(height: 16),
                Text(
                  'Conexão',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey(view.selectedPort),
                  initialValue: view.ports.contains(view.selectedPort)
                      ? view.selectedPort
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Porta serial'),
                  dropdownColor: colors.surfaceContainerHighest,
                  items: [
                    for (final port in view.ports)
                      DropdownMenuItem(
                        value: port,
                        child: Text(
                          serialPortDisplayName(port),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: view.busy ? null : controller.selectPort,
                  hint: const Text('Nenhuma porta encontrada'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: view.busy
                          ? null
                          : () {
                              if (view.connected) {
                                controller.disconnect();
                              } else {
                                controller.connect();
                              }
                            },
                      icon: Icon(view.connected ? Icons.link_off : Icons.usb),
                      label: Text(view.connected ? 'Desconectar' : 'Conectar'),
                    ),
                    OutlinedButton.icon(
                      onPressed: view.busy ? null : controller.detect,
                      icon: const Icon(Icons.radar),
                      label: const Text('Detectar'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('flash-screen'),
                      onPressed: view.connected && !view.busy
                          ? controller.flashScreen
                          : null,
                      icon: const Icon(Icons.system_update_alt),
                      label: const Text('Gravar tela'),
                    ),
                    IconButton(
                      tooltip: 'Atualizar portas',
                      onPressed: view.busy ? null : controller.refreshPorts,
                      icon: const Icon(Icons.refresh),
                    ),
                    if (view.busy)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Energia',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: !view.connected || view.busy
                          ? null
                          : () => controller.power(true),
                      icon: const Icon(Icons.power_settings_new),
                      label: const Text('Ligar'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: !view.connected || view.busy
                          ? null
                          : () => controller.power(false),
                      icon: const Icon(Icons.bedtime_outlined),
                      label: const Text(
                        'Desligar',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Icon(Icons.brightness_6, color: colors.primary, size: 18),
                    Expanded(
                      child: Slider(
                        value: view.brightness.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 100,
                        label: '${view.brightness}',
                        onChanged: (value) =>
                            controller.changeBrightness(value.round()),
                        onChangeEnd: view.connected
                            ? (_) => controller.applyBrightness()
                            : null,
                      ),
                    ),
                    SizedBox(
                      width: 32,
                      child: Text('${view.brightness}',
                          textAlign: TextAlign.right),
                    ),
                  ],
                ),
                if (view.powerSaveLabel != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    view.powerSaveLabel!,
                    key: const Key('power-save-label'),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Atividade',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
          ),
          SizedBox(
            height: 168,
            child: view.log.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      'Nenhuma ação ainda.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  )
                : ListView.builder(
                    key: const Key('activity-log'),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: view.log.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          view.log[index],
                          style: TextStyle(
                            fontFamily: 'Adwaita Mono',
                            fontSize: 11,
                            color: colors.onSurface,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AutostartPromptModal extends StatelessWidget {
  const _AutostartPromptModal({
    required this.onEnable,
    required this.onSkip,
    this.error,
  });

  final VoidCallback onEnable;
  final VoidCallback onSkip;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        const ModalBarrier(
          key: Key('autostart-prompt-barrier'),
          dismissible: false,
          color: Color(0x99000000),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              key: const Key('autostart-prompt-modal'),
              color: colors.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Iniciar com o sistema',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'A Minitela pode abrir sozinha quando você entrar na sessão, '
                      'para a tela auxiliar já receber as informações do computador.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(color: colors.error, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          key: const Key('autostart-prompt-skip'),
                          onPressed: onSkip,
                          child: const Text('Agora não'),
                        ),
                        FilledButton(
                          key: const Key('autostart-prompt-enable'),
                          onPressed: onEnable,
                          child: const Text('Ativar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ApiPromptModal extends StatelessWidget {
  const _ApiPromptModal({
    required this.controller,
    required this.onSave,
    required this.onSkip,
    this.error,
  });

  final TextEditingController controller;
  final VoidCallback onSave;
  final VoidCallback onSkip;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        const ModalBarrier(
          key: Key('api-prompt-barrier'),
          dismissible: false,
          color: Color(0x99000000),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              key: const Key('api-prompt-modal'),
              color: colors.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cadastre a API OpenWeather',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OpenWeatherApiForm(
                      controller: controller,
                      error: error,
                      saveLabel: 'Cadastrar',
                      onSave: onSave,
                      onSkip: onSkip,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FlashModal extends StatelessWidget {
  const _FlashModal({required this.progress});

  final int progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clamped = progress.clamp(0, 100);
    return Stack(
      children: [
        const ModalBarrier(
          key: Key('flash-modal-barrier'),
          dismissible: false,
          color: Color(0x99000000),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              key: const Key('flash-modal'),
              color: colors.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Gravando a minitela',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aguarde o fim da gravação. As outras telas ficam bloqueadas.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: clamped / 100),
                    const SizedBox(height: 10),
                    Text(
                      '$clamped%',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PageBar extends StatelessWidget {
  const _PageBar({required this.view, required this.controller});

  final MinitelaView view;
  final MinitelaController controller;

  @override
  Widget build(BuildContext context) {
    final enabled = view.connected && !view.busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _tab(
            context,
            key: const Key('tab-sistema'),
            label: 'Informações do Sistema',
            selected: view.page == pageSystemDetail,
            enabled: enabled,
            onTap: () => controller.showPage(pageSystemDetail),
          ),
          _tab(
            context,
            key: const Key('tab-notas'),
            label: 'Notas',
            selected: view.page == pageNotes,
            enabled: enabled,
            onTap: () => controller.showPage(pageNotes),
          ),
          _tab(
            context,
            key: const Key('tab-monitor'),
            label: 'Monitor',
            selected: view.page == pageMonitor,
            enabled: enabled,
            onTap: () => controller.showPage(pageMonitor),
          ),
          _tab(
            context,
            key: const Key('tab-clima'),
            label: 'Clima',
            selected: view.page == pageClimate,
            enabled: enabled,
            onTap: () => controller.showPage(pageClimate),
          ),
          _tab(
            context,
            key: const Key('tab-gifs'),
            label: 'GIFs',
            selected: view.page >= pageGif1 && view.page <= pageGif3,
            enabled: enabled,
            onTap: () => controller.showPage(
              view.page >= pageGif1 && view.page <= pageGif3
                  ? view.page
                  : pageGif1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tab(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: selected,
      onSelected: enabled ? (_) => onTap() : null,
      selectedColor: colors.primary,
      labelStyle: TextStyle(
        color: selected ? colors.onPrimary : colors.onSurface,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _PageBody extends StatelessWidget {
  const _PageBody({
    required this.view,
    required this.controller,
    required this.note,
  });

  final MinitelaView view;
  final MinitelaController controller;
  final TextEditingController note;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final preview = Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              PagePreview(view: view),
              const SizedBox(height: 12),
              Text(
                view.connected
                    ? 'Pré-visualização 240×240'
                    : 'Conecte a minitela para escolher a página.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
        final controls = _controls(context);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              preview,
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(8, 24, 24, 24),
                  children: [controls],
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Center(child: preview),
            controls,
          ],
        );
      },
    );
  }

  Widget _controls(BuildContext context) {
    final enabled = view.connected && !view.busy;
    if (view.page == pageNotes) {
      return _panel(
        context,
        title: 'Notas',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('screen-text-field'),
              controller: note,
              enabled: enabled,
              maxLength: 48,
              decoration: const InputDecoration(
                labelText: 'Texto',
                hintText: 'Olá, minitela',
              ),
              onSubmitted:
                  enabled ? (value) => controller.writeScreenText(value) : null,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const Key('write-screen-text'),
                onPressed: enabled
                    ? () => controller.writeScreenText(note.text)
                    : null,
                icon: const Icon(Icons.edit_note),
                label: const Text('Escrever na minitela'),
              ),
            ),
          ],
        ),
      );
    }
    if (view.page == pageClimate) {
      return WeatherCard(
        enabled: enabled,
        cardBuilder: ({required title, required child}) =>
            _panel(context, title: title, child: child),
      );
    }
    if (view.page >= pageGif1 && view.page <= pageGif3) {
      return _gifControls(context, enabled);
    }
    if (view.page == pageMonitor) {
      return _panel(
        context,
        title: 'Monitor',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bateria, Wi-Fi, Bluetooth e taxas de rede são enviados a cada 2 segundos.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }
    return _panel(
      context,
      title: 'Informações do Sistema',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'CPU, memória e GPU são enviados a cada 2 segundos.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _gifControls(BuildContext context, bool enabled) {
    final colors = Theme.of(context).colorScheme;
    final slot = (view.page - pageGif1).clamp(0, 2);
    return _panel(
      context,
      title: 'GIFs',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Slots vazios aceitam GIF, PNG, JPG ou WebP. Arquivos acima do tamanho máximo da minitela são comprimidos na importação. A pré-visualização muda na hora. Aplicar na minitela recompila o ACF e grava a flash.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < 3; i++)
                ChoiceChip(
                  key: Key('gif-slot-$i'),
                  label: Text(
                    view.gifEmpty[i] ? 'GIF ${i + 1} · vazio' : 'GIF ${i + 1}',
                  ),
                  selected: slot == i,
                  onSelected:
                      enabled ? (_) => controller.showPage(pageGif1 + i) : null,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: Key('gif-pick-$slot'),
                onPressed: enabled ? () => controller.chooseGif(slot) : null,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                  view.gifEmpty[slot] ? 'Adicionar' : 'Escolher arquivo',
                ),
              ),
              OutlinedButton.icon(
                key: Key('gif-clear-$slot'),
                onPressed: enabled && !view.gifEmpty[slot]
                    ? () => controller.clearGif(slot)
                    : null,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Apagar'),
              ),
              FilledButton.tonalIcon(
                key: const Key('gif-apply'),
                onPressed: enabled ? controller.applyGifs : null,
                icon: const Icon(Icons.system_update_alt),
                label: const Text('Aplicar na minitela'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            key: const Key('gif-cycle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Ciclo de GIFs e imagens'),
            subtitle: Text(
              'Enquanto a aba GIFs estiver aberta, a minitela troca os slots preenchidos.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            value: view.gifCycleEnabled,
            onChanged: enabled
                ? (value) => controller.setGifCycle(enabled: value)
                : null,
          ),
          Row(
            children: [
              Text(
                'Intervalo ${view.gifCycleSeconds} s',
                style: TextStyle(color: colors.onSurface, fontSize: 12),
              ),
              Expanded(
                child: Slider(
                  key: const Key('gif-cycle-seconds'),
                  value: view.gifCycleSeconds.toDouble(),
                  min: 3,
                  max: 30,
                  divisions: 27,
                  label: '${view.gifCycleSeconds} s',
                  onChanged: enabled
                      ? (value) =>
                          controller.setGifCycle(seconds: value.round())
                      : null,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < 3; i++)
                FilterChip(
                  key: Key('gif-cycle-slot-$i'),
                  label: Text('GIF ${i + 1}'),
                  selected: view.gifCycleSlots[i],
                  onSelected: enabled
                      ? (selected) {
                          final next = [...view.gifCycleSlots];
                          next[i] = selected;
                          controller.setGifCycle(slots: next);
                        }
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _panel(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _WinePromptModal extends StatelessWidget {
  const _WinePromptModal({
    required this.onInstall,
    required this.onSkip,
    required this.installing,
    this.error,
  });

  final VoidCallback onInstall;
  final VoidCallback onSkip;
  final bool installing;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        const ModalBarrier(
          key: Key('wine-prompt-barrier'),
          dismissible: false,
          color: Color(0x99000000),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              key: const Key('wine-prompt-modal'),
              color: colors.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Wine ou Proton',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Para atualizar os GIFs, a Minitela precisa do Wine ou do Proton. '
                      'O Python com Pillow já vai no AppImage. A instalação do Wine pede a senha do sistema.',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(color: colors.error, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          key: const Key('wine-prompt-skip'),
                          onPressed: installing ? null : onSkip,
                          child: const Text('Agora não'),
                        ),
                        FilledButton(
                          key: const Key('wine-prompt-install'),
                          onPressed: installing ? null : onInstall,
                          child: Text(
                              installing ? 'Instalando…' : 'Instalar Wine'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _banner(BuildContext context, Color color, String message) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Text(
      message,
      style: TextStyle(color: colors.onSurface, height: 1.35, fontSize: 12),
    ),
  );
}

Widget _statusPill(String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.5)),
    ),
    child: Text(label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600)),
  );
}
