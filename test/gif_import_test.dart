import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/gif_store.dart';
import 'package:minitela/src/format.dart';
import 'package:minitela/src/python.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-gif-import-');
    Directory('${root.path}/tool').createSync();
    Directory('${root.path}/assets/gifs').createSync(recursive: true);
    File('tool/convert_gif_slot.py').copySync(
      '${root.path}/tool/convert_gif_slot.py',
    );
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('comprime um GIF grande para o limite da minitela', () async {
    final source = File('${root.path}/grande.gif');
    final generated = await runPython([
      '-c',
      '''
from PIL import Image
frames = []
for i in range(80):
    frames.append(Image.new("RGB", (320, 320), (i * 3 % 256, 40, 180)))
frames[0].save(
    r"${source.path}",
    save_all=True,
    append_images=frames[1:],
    duration=40,
    loop=0,
)
''',
    ]);
    expect(generated.exitCode, 0, reason: generated.stderr.toString());
    expect(source.lengthSync(), greaterThan(0));

    final store = GifStore(root: root);
    await store.importFile(0, source.path);

    final slot = File(store.slotPath(0));
    expect(slot.existsSync(), isTrue);
    expect(slot.lengthSync(), lessThanOrEqualTo(gifMaxBytes));
    expect(store.isEmpty(0), isFalse);
  });

  test('recusa o slot quando o arquivo continua acima do máximo', () async {
    final store = GifStore(root: root);
    final slot = File(store.slotPath(0));
    await slot.writeAsBytes(List<int>.filled(32, 1));
    expect(
      () => store.ensureWithinLimit(slot.path, maxBytes: 8),
      throwsA(isA<AppException>()),
    );
  });
}
