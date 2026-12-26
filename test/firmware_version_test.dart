import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/acf_store.dart';

void main() {
  late Directory root;
  late Directory flashDir;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-fw-root-');
    flashDir = await Directory.systemTemp.createTemp('minitela-fw-flash-');
    Directory('${root.path}/assets/acf').createSync(recursive: true);
    await File('${root.path}/assets/acf/Texture.acf')
        .writeAsBytes(List<int>.filled(100000, 7));
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
    if (flashDir.existsSync()) {
      await flashDir.delete(recursive: true);
    }
  });

  test('lê a versão local do firmware e sobe quando os GIFs mudam', () async {
    await File('${root.path}/assets/acf/firmware.version').writeAsString('4\n');
    final store = AcfStore(root: root, flashDir: flashDir);

    expect(await store.firmwareVersion(), 4);
    expect(await store.bumpFirmwareVersion(), 5);
    expect(
        await File('${flashDir.path}/firmware.version').readAsString(), '5\n');
  });
}
