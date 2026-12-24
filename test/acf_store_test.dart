import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/acf_store.dart';

void main() {
  late Directory root;
  late Directory flashDir;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-acf-root-');
    flashDir = await Directory.systemTemp.createTemp('minitela-acf-flash-');
    Directory('${root.path}/assets/acf').createSync(recursive: true);
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
    if (flashDir.existsSync()) {
      await flashDir.delete(recursive: true);
    }
  });

  test('copia o ACF do projeto para a pasta local da flash', () async {
    final source = File('${root.path}/assets/acf/Texture.acf');
    await source.writeAsBytes(List<int>.filled(100000, 7));
    final store = AcfStore(root: root, flashDir: flashDir);

    final data = await store.load();

    expect(File('${flashDir.path}/Texture.acf').existsSync(), isTrue);
    expect(data.length, greaterThanOrEqualTo(100000));
    expect(data.first, 7);
  });
}
