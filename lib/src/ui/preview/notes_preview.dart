import 'package:material_ui/material_ui.dart';

import '../../metrics/system_metrics.dart';
import 'screen_frame.dart';
import 'screen_theme.dart';

class NotesPreview extends StatelessWidget {
  const NotesPreview({
    super.key,
    required this.note,
    required this.snapshot,
  });

  final String note;
  final MachineSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    return ScreenFrame(
      title: 'Notas',
      clock: screenClockLabel(snapshot?.now),
      child: ScreenText(
        text: note.isEmpty ? ' ' : note,
        left: 12,
        top: 48,
        width: 216,
        height: 176,
        maxLines: 6,
        style: const TextStyle(
          color: ScreenTheme.ink,
          fontSize: 22,
          height: 28 / 22,
        ),
      ),
    );
  }
}
