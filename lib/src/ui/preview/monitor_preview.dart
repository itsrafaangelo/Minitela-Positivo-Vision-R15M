import 'package:material_ui/material_ui.dart';

import '../../metrics/system_metrics.dart';
import '../../protocol/registers.dart';
import 'screen_frame.dart';
import 'screen_theme.dart';

class MonitorPreview extends StatelessWidget {
  const MonitorPreview({
    super.key,
    required this.snapshot,
    required this.wifiName,
    required this.rxRate,
    required this.txRate,
  });

  final MachineSnapshot? snapshot;
  final String wifiName;
  final String rxRate;
  final String txRate;

  @override
  Widget build(BuildContext context) {
    final machine = snapshot;
    final battery = machine?.batteryPercent ?? 0;
    final bluetooth = machine == null
        ? '—'
        : (machine.bluetoothName.isEmpty
            ? 'Desconectado'
            : machine.bluetoothName);
    return ScreenFrame(
      title: 'Monitor',
      clock: screenClockLabel(machine?.now),
      child: Stack(
        children: [
          ScreenIcon(
            asset: _batteryAsset(machine),
            left: 12,
            top: 42,
            width: 73,
            height: 40,
          ),
          ScreenText(
            text: machine == null ? '—' : '$battery%',
            left: 96,
            top: 40,
            width: 132,
            height: 48,
            style: const TextStyle(
              color: ScreenTheme.ink,
              fontSize: 40,
              fontWeight: FontWeight.w700,
              height: 48 / 40,
            ),
          ),
          const ScreenRule(top: 92),
          ScreenIcon(
            asset: machine == null || machine.ssid.isEmpty
                ? 'assets/icons/png/sistema/wifi-desconectado.png'
                : 'assets/icons/png/sistema/wifi.png',
            left: 12,
            top: 104,
            width: 28,
            height: 28,
          ),
          ScreenText(
            text: wifiName,
            left: 48,
            top: 108,
            width: 180,
            height: 22,
          ),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/recebendo.png',
            left: 48,
            top: 132,
            width: 22,
            height: 22,
          ),
          ScreenText(
            text: rxRate,
            left: 74,
            top: 132,
            width: 154,
            height: 22,
          ),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/enviando.png',
            left: 48,
            top: 156,
            width: 22,
            height: 22,
          ),
          ScreenText(
            text: txRate,
            left: 74,
            top: 156,
            width: 154,
            height: 22,
          ),
          ScreenIcon(
            asset: machine == null || machine.bluetoothName.isEmpty
                ? 'assets/icons/png/sistema/bluetooth-desconectado.png'
                : 'assets/icons/png/sistema/bluetooth.png',
            left: 12,
            top: 192,
            width: 28,
            height: 28,
          ),
          ScreenText(
            text: bluetooth,
            left: 48,
            top: 196,
            width: 180,
            height: 22,
          ),
        ],
      ),
    );
  }

  String _batteryAsset(MachineSnapshot? machine) {
    if (machine == null) {
      return 'assets/icons/png/sistema/bateria-vazia.png';
    }
    switch (batteryIconLevel(
      machine.batteryPercent,
      status: machine.batteryStatus,
    )) {
      case 5:
        return 'assets/icons/png/sistema/bateria-carregando.png';
      case 4:
        return 'assets/icons/png/sistema/bateria-cheia.png';
      case 3:
        return 'assets/icons/png/sistema/bateria-75.png';
      case 2:
        return 'assets/icons/png/sistema/bateria-media.png';
      case 1:
        return 'assets/icons/png/sistema/bateria-baixa.png';
      default:
        return 'assets/icons/png/sistema/bateria-vazia.png';
    }
  }
}
