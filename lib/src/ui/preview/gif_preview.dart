import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'screen_theme.dart';

class GifPreview extends StatelessWidget {
  const GifPreview({
    super.key,
    required this.path,
    this.empty = false,
    this.revision = 0,
  });

  final String? path;
  final bool empty;
  final int revision;

  @override
  Widget build(BuildContext context) {
    final file = path == null ? null : File(path!);
    final exists = !empty && file != null && file.existsSync();
    if (exists) {
      imageCache.evict(FileImage(file));
    }
    return SizedBox(
      width: ScreenTheme.size,
      height: ScreenTheme.size,
      child: ColoredBox(
        color: ScreenTheme.paper,
        child: exists
            ? Image.file(
                file,
                key: ValueKey('${file.path}-$revision'),
                width: ScreenTheme.size,
                height: ScreenTheme.size,
                fit: BoxFit.cover,
                gaplessPlayback: false,
              )
            : const Center(
                child: Text(
                  'Sem imagem',
                  style: TextStyle(
                    color: ScreenTheme.muted,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
      ),
    );
  }
}
