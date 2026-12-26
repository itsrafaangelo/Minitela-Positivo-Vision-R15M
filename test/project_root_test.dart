import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/gif_store.dart';
import 'package:minitela/src/project_root.dart';

void main() {
  late Directory bundled;
  late Directory dataDir;

  setUp(() async {
    bundled = await Directory.systemTemp.createTemp('minitela-bundle-');
    dataDir = defaultDataDir();
    Directory('${bundled.path}/ahmi').createSync();
    Directory('${bundled.path}/assets/gifs').createSync(recursive: true);
    Directory('${bundled.path}/tool').createSync();
    File('${bundled.path}/ahmi/compile_acf.py')
        .writeAsStringSync('# compile\n');
    File('${bundled.path}/tool/convert_gif_slot.py')
        .writeAsStringSync('# convert\n');
    File('${bundled.path}/assets/gifs/slot-1.gif').writeAsBytesSync([1, 2, 3]);
    File('${bundled.path}/runtime.stamp').writeAsStringSync('1.0.0\n');
  });

  tearDown(() async {
    if (bundled.existsSync()) {
      await setDirectoryWritable(bundled, true);
      await bundled.delete(recursive: true);
    }
    final runtime = Directory('${dataDir.path}/runtime');
    if (runtime.existsSync()) {
      await runtime.delete(recursive: true);
    }
  });

  test('reconhece a pasta do projeto com ahmi e assets', () {
    expect(isProjectRoot(bundled), isTrue);
    expect(isProjectRoot(Directory.systemTemp), isFalse);
  });

  test('copia o pacote somente leitura para uma pasta gravável', () async {
    await setDirectoryWritable(bundled, false);
    expect(isWritableDirectory(bundled), isFalse);

    final runtime = ensureWritableRuntime(bundled);

    expect(runtime.path, '${dataDir.path}/runtime');
    expect(isWritableDirectory(runtime), isTrue);
    expect(
        File('${runtime.path}/tool/convert_gif_slot.py').existsSync(), isTrue);

    final store = GifStore(root: runtime);
    await Directory(store.gifDir.path).create(recursive: true);
    expect(Directory(store.gifDir.path).existsSync(), isTrue);
    expect(isWritableDirectory(store.gifDir), isTrue);
  });

  test('mantém os GIFs do usuário quando o pacote é atualizado', () async {
    final runtime = ensureWritableRuntime(bundled);
    final userGif = File('${runtime.path}/assets/gifs/slot-1.gif');
    await userGif.writeAsBytes([9, 9, 9]);
    File('${bundled.path}/runtime.stamp').writeAsStringSync('1.0.1\n');
    File('${bundled.path}/tool/convert_gif_slot.py')
        .writeAsStringSync('# convert 2\n');

    final updated = ensureWritableRuntime(bundled);

    expect(
      File('${updated.path}/tool/convert_gif_slot.py').readAsStringSync(),
      '# convert 2\n',
    );
    expect(userGif.readAsBytesSync(), [9, 9, 9]);
  });

  test('copia o Python do pacote quando o runtime ainda não o tem', () async {
    final runtime = ensureWritableRuntime(bundled);
    expect(File('${runtime.path}/python/bin/python3').existsSync(), isFalse);

    Directory('${bundled.path}/python/bin').createSync(recursive: true);
    File('${bundled.path}/python/bin/python3').writeAsStringSync('#!/bin/sh\n');

    final updated = ensureWritableRuntime(bundled);
    expect(File('${updated.path}/python/bin/python3').existsSync(), isTrue);
  });
}

Future<void> setDirectoryWritable(Directory directory, bool writable) async {
  if (Platform.isWindows) {
    final user = Platform.environment['USERNAME'] ?? 'Everyone';
    if (writable) {
      await Process.run('icacls', [directory.path, '/remove:d', user, '/T']);
      await Process.run(
        'icacls',
        [directory.path, '/grant', '$user:(OI)(CI)F', '/T'],
      );
    } else {
      await Process.run(
        'icacls',
        [
          directory.path,
          '/deny',
          '$user:(OI)(CI)(WD,AD,WEA,WA,DC)',
          '/T',
        ],
      );
    }
    return;
  }
  await Process.run('chmod', ['-R', writable ? 'u+w' : 'a-w', directory.path]);
}
