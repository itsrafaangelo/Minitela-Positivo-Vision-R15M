import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../protocol/registers.dart';
import '../../state/minitela_view.dart';
import 'climate_preview.dart';
import 'gif_preview.dart';
import 'monitor_preview.dart';
import 'notes_preview.dart';
import 'screen_theme.dart';
import 'system_preview.dart';

class PagePreview extends StatelessWidget {
  const PagePreview({super.key, required this.view});

  final MinitelaView view;

  @override
  Widget build(BuildContext context) {
    final preview = _preview();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ScreenTheme.paper,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ScreenTheme.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Skeletonizer(
          enabled: !view.connected,
          child: preview,
        ),
      ),
    );
  }

  Widget _preview() {
    switch (view.page) {
      case pageNotes:
        return NotesPreview(note: view.noteText, snapshot: view.snapshot);
      case pageMonitor:
        return MonitorPreview(
          snapshot: view.snapshot,
          wifiName: view.wifiLabel,
          rxRate: view.rxRateLabel,
          txRate: view.txRateLabel,
        );
      case pageClimate:
        return ClimatePreview(weather: view.weather, snapshot: view.snapshot);
      case pageGif1:
      case pageGif2:
      case pageGif3:
        return GifPreview(
          path: view.gifPathForPage(view.page),
          empty: view.gifSlotEmpty(view.page),
          revision: view.gifRevision,
        );
      case pageSystemDetail:
      default:
        return SystemPreview(snapshot: view.snapshot);
    }
  }
}
