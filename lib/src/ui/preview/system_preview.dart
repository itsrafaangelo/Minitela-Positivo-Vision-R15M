import 'package:material_ui/material_ui.dart';

import '../../metrics/system_metrics.dart';
import '../../protocol/registers.dart';
import 'screen_frame.dart';
import 'screen_theme.dart';

class SystemPreview extends StatelessWidget {
  const SystemPreview({super.key, required this.snapshot});

  final MachineSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final machine = snapshot;
    return ScreenFrame(
      title: 'Sistema',
      clock: screenClockLabel(machine?.now),
      child: Stack(
        children: [
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/cpu.png',
            left: 12,
            top: 46,
            width: 28,
            height: 28,
          ),
          const ScreenText(
            text: 'CPU',
            left: 48,
            top: 40,
            width: 72,
            height: 18,
            style: ScreenTheme.labelStyle,
          ),
          ScreenText(
            text: usagePercentLabel(machine?.cpuPercent),
            left: 48,
            top: 56,
            width: 72,
            height: 26,
            style: ScreenTheme.valueStyle,
          ),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/temperatura.png',
            left: 136,
            top: 54,
            width: 22,
            height: 22,
          ),
          ScreenText(
            text: chipTempLabel(machine?.temperature),
            left: 160,
            top: 50,
            width: 68,
            height: 26,
            style: ScreenTheme.valueStyle,
          ),
          const ScreenRule(top: 92),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/ram.png',
            left: 12,
            top: 110,
            width: 28,
            height: 28,
          ),
          const ScreenText(
            text: 'RAM',
            left: 48,
            top: 104,
            width: 72,
            height: 18,
            style: ScreenTheme.labelStyle,
          ),
          ScreenText(
            text: ramAmountLabel(machine?.ramUsedMb, machine?.ramTotalMb),
            left: 86,
            top: 104,
            width: 142,
            height: 18,
            align: TextAlign.right,
            style: ScreenTheme.labelStyle,
          ),
          ScreenText(
            text: machine == null ? '—' : usagePercentLabel(machine.ramPercent),
            left: 48,
            top: 120,
            width: 168,
            height: 26,
            style: ScreenTheme.valueStyle,
          ),
          const ScreenRule(top: 156),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/gpu.png',
            left: 12,
            top: 174,
            width: 28,
            height: 28,
          ),
          const ScreenText(
            text: 'GPU',
            left: 48,
            top: 168,
            width: 72,
            height: 18,
            style: ScreenTheme.labelStyle,
          ),
          ScreenText(
            text: usagePercentLabel(machine?.gpuPercent),
            left: 48,
            top: 184,
            width: 72,
            height: 26,
            style: ScreenTheme.valueStyle,
          ),
          const ScreenIcon(
            asset: 'assets/icons/png/sistema/temperatura.png',
            left: 136,
            top: 182,
            width: 22,
            height: 22,
          ),
          ScreenText(
            text: chipTempLabel(machine?.gpuTemperature),
            left: 160,
            top: 178,
            width: 68,
            height: 26,
            style: ScreenTheme.valueStyle,
          ),
        ],
      ),
    );
  }
}
