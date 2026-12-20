import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:window_manager/window_manager.dart';

import '../format.dart';
import '../protocol/registers.dart';
import '../state/minitela_controller.dart';
import '../state/minitela_view.dart';
import '../theme/adwaita_theme.dart';
import '../theme/gnome_appearance.dart';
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
    final network = useTextEditingController();
    final media = useTextEditingController();
    final reminder = useTextEditingController();
    final reminderTime = useTextEditingController();
    final title = useTextEditingController();
    final body = useTextEditingController();
    final screenText = useTextEditingController();
    final register = useTextEditingController(text: '2');
    final value = useTextEditingController(text: '0');

    useEffect(() {
      unawaitedWindowBackground(appearance);
      return null;
    }, [appearance]);

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          final left = _left(context, view, controller);
          final right = _right(
            context,
            view,
            controller,
            network: network,
            media: media,
            reminder: reminder,
            reminderTime: reminderTime,
            title: title,
            body: body,
            screenText: screenText,
            register: register,
            fieldValue: value,
          );
          return Column(
            children: [
              _header(context, view),
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 34.w,
                            child: ListView(
                              padding:
                                  EdgeInsets.fromLTRB(1.6.w, 0.8.h, 0.8.w, 2.h),
                              children: left,
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              padding:
                                  EdgeInsets.fromLTRB(0.8.w, 0.8.h, 1.6.w, 2.h),
                              children: right,
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: EdgeInsets.fromLTRB(1.6.w, 0.8.h, 1.6.w, 2.h),
                        children: [...left, ...right],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context, MinitelaView view) {
    final colors = Theme.of(context).colorScheme;
    final connected = view.connected;
    return Padding(
      padding: EdgeInsets.fromLTRB(1.6.w, 1.6.h, 1.6.w, 0.6.h),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.primary.withOpacity(0.45)),
            ),
            child: Icon(Icons.monitor, color: colors.primary),
          ),
          SizedBox(width: 1.2.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Minitela',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tela auxiliar de 240×240',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          _statusPill(
            connected ? 'Conectada' : 'Desconectada',
            connected ? AdwaitaColors.success : colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  List<Widget> _left(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    return [
      if (!view.inDialout) _dialoutBanner(context),
      if (view.error != null) _errorBanner(context, view.error!),
      _connectionCard(context, view, controller),
      _powerCard(context, view, controller),
      _pageCard(context, view, controller),
    ];
  }

  List<Widget> _right(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller, {
    required TextEditingController network,
    required TextEditingController media,
    required TextEditingController reminder,
    required TextEditingController reminderTime,
    required TextEditingController title,
    required TextEditingController body,
    required TextEditingController screenText,
    required TextEditingController register,
    required TextEditingController fieldValue,
  }) {
    return [
      _writeTextCard(context, view, controller, screenText),
      _monitorCard(context, view, controller),
      WeatherCard(
        cardBuilder: ({required title, required child}) =>
            _card(context, title: title, child: child),
      ),
      _metricsCard(context, view, controller),
      _textCard(
        context,
        view,
        controller,
        network: network,
        media: media,
        reminder: reminder,
        reminderTime: reminderTime,
        title: title,
        body: body,
      ),
      _advancedCard(context, view, controller, register, fieldValue),
      _logCard(context, view),
    ];
  }

  Widget _connectionCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Conexão',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            value: view.ports.contains(view.selectedPort)
                ? view.selectedPort
                : null,
            decoration: const InputDecoration(labelText: 'Porta serial'),
            dropdownColor: colors.surfaceContainerHighest,
            items: [
              for (final port in view.ports)
                DropdownMenuItem(value: port, child: Text(port)),
            ],
            onChanged: view.busy ? null : controller.selectPort,
            hint: const Text('Nenhuma porta encontrada'),
          ),
          SizedBox(height: 0.8.h),
          Text(
            '115200 bps, 8N1. A tela costuma aparecer como /dev/ttyACM0.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.2.h),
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
              IconButton(
                tooltip: 'Atualizar portas',
                onPressed: view.busy ? null : controller.refreshPorts,
                icon: const Icon(Icons.refresh),
              ),
              if (view.busy)
                const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _powerCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Energia',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: view.busy ? null : () => controller.power(true),
                  icon: const Icon(Icons.power_settings_new),
                  label: const Text('Ligar'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: view.busy ? null : () => controller.power(false),
                  icon: const Icon(Icons.bedtime_outlined),
                  label: const Text('Desligar'),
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
                  onChanged: view.busy
                      ? null
                      : (value) => controller.changeBrightness(value.round()),
                  onChangeEnd: view.connected && !view.busy
                      ? (_) => controller.applyBrightness()
                      : null,
                ),
              ),
              SizedBox(
                  width: 4.w,
                  child:
                      Text('${view.brightness}', textAlign: TextAlign.right)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Página',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'O registrador 2 numera as páginas a partir de 1. A página escolhida é reenviada depois de cada atualização, para a tela não voltar sozinha.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.2.h),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final page in screenPages)
                ChoiceChip(
                  key: Key('page-${page.id}'),
                  label: Text('${page.id} ${page.label}'),
                  selected: view.page == page.id,
                  onSelected:
                      view.busy ? null : (_) => controller.showPage(page.id),
                  selectedColor: colors.primary,
                  labelStyle: TextStyle(
                    color: view.page == page.id
                        ? colors.onPrimary
                        : colors.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricsCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    final machine = view.snapshot;
    return _card(
      context,
      title: 'Métricas',
      trailing: Switch(
        value: view.syncEnabled,
        onChanged: controller.setSync,
      ),
      child: Skeletonizer(
        enabled: view.loading && machine == null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              view.syncEnabled
                  ? 'Enviando bateria, Wi-Fi, Bluetooth, CPU, memória e relógio a cada 2 segundos.'
                  : 'O envio automático está pausado. Os números abaixo são só deste computador.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            SizedBox(height: 1.2.h),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metric(
                    context,
                    'CPU',
                    machine == null
                        ? '—'
                        : '${machine.cpuPercent.toStringAsFixed(0)}%',
                    '${machine?.temperature.toStringAsFixed(0) ?? '—'} °C'),
                _metric(
                    context,
                    'Memória',
                    machine == null ? '—' : '${machine.ramPercent}%',
                    machine == null
                        ? ''
                        : '${machine.ramUsedMb} / ${machine.ramTotalMb} MB'),
                _metric(
                    context,
                    'Bateria',
                    machine == null ? '—' : '${machine.batteryPercent}%',
                    batteryLabel(machine?.batteryStatus ?? '')),
                _metric(
                    context,
                    'Rede',
                    _networkName(view),
                    machine == null
                        ? ''
                        : '${machine.wifiQuality}% · ${machine.interfaceName}'),
                _metric(
                    context,
                    'Bluetooth',
                    machine == null
                        ? '—'
                        : (machine.bluetoothName.isEmpty
                            ? 'Desconectado'
                            : machine.bluetoothName),
                    machine == null
                        ? ''
                        : (machine.bluetoothName.isEmpty
                            ? 'Nenhum aparelho conectado'
                            : 'Conectado')),
                _metric(
                    context,
                    'Tráfego',
                    machine == null ? '—' : '↓ ${formatBytes(machine.rxBytes)}',
                    machine == null ? '' : '↑ ${formatBytes(machine.txBytes)}'),
                _metric(
                    context,
                    'Ligado há',
                    machine == null ? '—' : formatUptime(machine.uptime),
                    _clock(view)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _networkName(MinitelaView view) {
    final machine = view.snapshot;
    if (machine == null) {
      return '—';
    }
    if (view.networkOverride.isNotEmpty) {
      return view.networkOverride;
    }
    if (machine.ssid.isEmpty) {
      return machine.interfaceName.isEmpty
          ? 'Desconectado'
          : machine.interfaceName;
    }
    return machine.ssid;
  }

  String _clock(MinitelaView view) {
    final time = view.snapshot?.now;
    if (time == null) {
      return '';
    }
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Widget _monitorCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    final machine = view.snapshot;
    final wifi = machine == null
        ? '—'
        : (view.networkOverride.isNotEmpty
            ? view.networkOverride
            : (machine.ssid.isEmpty ? 'Desconectado' : machine.ssid));
    final bluetooth = machine == null
        ? '—'
        : (machine.bluetoothName.isEmpty
            ? 'Desconectado'
            : machine.bluetoothName);
    return _card(
      context,
      title: 'Monitor de hardware',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Envia a porcentagem da bateria, a rede Wi-Fi, as taxas de recebimento e envio e o Bluetooth para a página Monitor. A página Sistema mostra CPU, RAM e GPU.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.h),
          Text(
            machine == null
                ? 'Lendo o computador…'
                : 'Bateria ${machine.batteryPercent}% · Wi-Fi $wifi · BT $bluetooth',
            style: TextStyle(color: colors.onSurface),
          ),
          SizedBox(height: 1.2.h),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('send-monitor'),
              onPressed: view.busy ? null : controller.sendMonitor,
              icon: const Icon(Icons.monitor_heart_outlined),
              label: const Text('Enviar ao Monitor'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _writeTextCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
    TextEditingController screenText,
  ) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Escrever na minitela',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'O texto vai para a tela de Notas, no registrador 1090. O firmware desenha o valor desse campo.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.h),
          TextField(
            key: const Key('screen-text-field'),
            controller: screenText,
            maxLength: 48,
            decoration: const InputDecoration(
              labelText: 'Texto',
              hintText: 'Olá, minitela',
            ),
            onSubmitted:
                view.busy ? null : (value) => controller.writeScreenText(value),
          ),
          SizedBox(height: 1.2.h),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('write-screen-text'),
              onPressed: view.busy
                  ? null
                  : () => controller.writeScreenText(screenText.text),
              icon: const Icon(Icons.edit_note),
              label: const Text('Escrever na minitela'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller, {
    required TextEditingController network,
    required TextEditingController media,
    required TextEditingController reminder,
    required TextEditingController reminderTime,
    required TextEditingController title,
    required TextEditingController body,
  }) {
    return _card(
      context,
      title: 'Textos',
      child: Column(
        children: [
          TextField(
              controller: network,
              decoration: const InputDecoration(labelText: 'Nome da rede')),
          SizedBox(height: 1.h),
          TextField(
              controller: media,
              decoration: const InputDecoration(labelText: 'Nome da mídia')),
          SizedBox(height: 1.h),
          TextField(
              controller: reminder,
              decoration: const InputDecoration(labelText: 'Lembrete')),
          SizedBox(height: 1.h),
          TextField(
              controller: reminderTime,
              decoration:
                  const InputDecoration(labelText: 'Horário do lembrete')),
          SizedBox(height: 1.h),
          TextField(
              controller: title,
              decoration:
                  const InputDecoration(labelText: 'Título da notificação')),
          SizedBox(height: 1.h),
          TextField(
              controller: body,
              decoration:
                  const InputDecoration(labelText: 'Texto da notificação')),
          SizedBox(height: 1.2.h),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: view.busy
                  ? null
                  : () => controller.sendTexts(
                        network: network.text,
                        media: media.text,
                        reminder: reminder.text,
                        reminderTime: reminderTime.text,
                        notificationTitle: title.text,
                        notificationBody: body.text,
                      ),
              icon: const Icon(Icons.send),
              label: const Text('Enviar textos'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _advancedCard(
    BuildContext context,
    MinitelaView view,
    MinitelaController controller,
    TextEditingController register,
    TextEditingController fieldValue,
  ) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Avançado',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'A página fica no registrador 2 e o brilho no 7.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.h),
          Row(
            children: [
              Expanded(
                  child: TextField(
                      controller: register,
                      decoration:
                          const InputDecoration(labelText: 'Registrador'),
                      keyboardType: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(
                  child: TextField(
                      controller: fieldValue,
                      decoration: const InputDecoration(labelText: 'Valor'),
                      keyboardType: TextInputType.number)),
            ],
          ),
          SizedBox(height: 1.h),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: view.busy
                    ? null
                    : () => _registerAction(
                        controller, register, fieldValue, false),
                child: const Text('Ler'),
              ),
              FilledButton(
                onPressed: view.busy
                    ? null
                    : () =>
                        _registerAction(controller, register, fieldValue, true),
                child: const Text('Escrever'),
              ),
              OutlinedButton.icon(
                onPressed: view.busy ? null : controller.reboot,
                icon: const Icon(Icons.restart_alt),
                label: const Text('Reiniciar a tela'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _registerAction(
    MinitelaController controller,
    TextEditingController register,
    TextEditingController fieldValue,
    bool write,
  ) {
    final id = int.tryParse(register.text.trim());
    final parsed = int.tryParse(fieldValue.text.trim());
    if (id == null || id < 0 || id > 65535) {
      return;
    }
    if (write) {
      if (parsed == null) {
        return;
      }
      controller.writeRegister(id, parsed);
    } else {
      controller.readRegister(id);
    }
  }

  Widget _logCard(BuildContext context, MinitelaView view) {
    final colors = Theme.of(context).colorScheme;
    return _card(
      context,
      title: 'Atividade',
      child: view.log.isEmpty
          ? Text('Nenhuma ação ainda.',
              style: TextStyle(color: colors.onSurfaceVariant))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in view.log.take(8))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      line,
                      style: TextStyle(
                        fontFamily: 'Adwaita Mono',
                        fontSize: 12,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _dialoutBanner(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.only(bottom: 1.h),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdwaitaColors.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdwaitaColors.warning.withOpacity(0.45)),
      ),
      child: Text(
        'Seu usuário não está no grupo dialout, então o Fedora bloqueia a porta serial. '
        'No terminal: sudo usermod -aG dialout \$USER. Depois saia da sessão e entre de novo.',
        style: TextStyle(color: colors.onSurface, height: 1.35),
      ),
    );
  }

  Widget _errorBanner(BuildContext context, String message) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.only(bottom: 1.h),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.error.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.error.withOpacity(0.55)),
      ),
      child: Text(message,
          style: TextStyle(color: colors.onSurface, height: 1.35)),
    );
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: EdgeInsets.only(bottom: 1.h),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2A2E) : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          SizedBox(height: 1.h),
          child,
        ],
      ),
    );
  }

  Widget _metric(
      BuildContext context, String label, String value, String detail) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 16.w < 150 ? 168 : 16.w,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: dark ? colors.surfaceContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: colors.primary,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(detail,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  Widget _statusPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600)),
    );
  }
}
