import 'dart:io';

/// Pasta de dados do usuário. GIFs, flash e a cópia gravável do runtime ficam aqui.
Directory defaultDataDir() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return Directory('${Directory.systemTemp.path}/minitela-data');
  }
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return Directory('$appData\\minitela');
    }
  }
  final xdg = Platform.environment['XDG_DATA_HOME'];
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  final base = (xdg != null && xdg.isNotEmpty) ? xdg : '$home/.local/share';
  return Directory('$base/minitela');
}

bool isProjectRoot(Directory directory) {
  return File('${directory.path}/ahmi/compile_acf.py').existsSync() &&
      Directory('${directory.path}/assets').existsSync();
}

bool isWritableDirectory(Directory directory) {
  try {
    directory.createSync(recursive: true);
    final probe = File(
      '${directory.path}/.minitela-write-${DateTime.now().microsecondsSinceEpoch}',
    );
    probe.writeAsStringSync('ok');
    probe.deleteSync();
    return true;
  } catch (_) {
    return false;
  }
}

/// Pasta do projeto Minitela, com `ahmi/` e `assets/`.
Directory findProjectRoot() {
  final located = locateProjectRoot();
  if (located == null) {
    return Directory.current;
  }
  if (isWritableDirectory(located)) {
    return located;
  }
  return ensureWritableRuntime(located);
}

Directory? locateProjectRoot() {
  final starts = <Directory>[
    Directory.current,
    File(Platform.resolvedExecutable).parent,
  ];
  final appDir = Platform.environment['APPDIR'];
  if (appDir != null && appDir.isNotEmpty) {
    starts.add(Directory('$appDir/usr/share/minitela'));
  }
  final executableDir = File(Platform.resolvedExecutable).parent;
  starts.addAll([
    Directory('${executableDir.path}/share/minitela'),
    Directory('${executableDir.parent.path}/share/minitela'),
  ]);

  for (final start in starts) {
    if (isProjectRoot(start)) {
      return start;
    }
    var directory = start;
    for (var i = 0; i < 6; i++) {
      if (isProjectRoot(directory)) {
        return directory;
      }
      final parent = directory.parent;
      if (parent.path == directory.path) {
        break;
      }
      directory = parent;
    }
  }
  return null;
}

/// Copia o pacote somente leitura para uma pasta gravável do usuário.
Directory ensureWritableRuntime(Directory bundled) {
  final runtime = Directory('${defaultDataDir().path}/runtime');
  final stampFile = File('${runtime.path}/runtime.stamp');
  final bundledStamp = File('${bundled.path}/runtime.stamp');
  final wanted = _readStamp(bundledStamp) ?? bundled.path;
  final current = _readStamp(stampFile) ?? '';
  final bundledPython =
      File('${bundled.path}/python/bin/python3').existsSync() ||
          File('${bundled.path}/python/python.exe').existsSync();
  final runtimePython =
      File('${runtime.path}/python/bin/python3').existsSync() ||
          File('${runtime.path}/python/python.exe').existsSync();
  if (current != wanted ||
      !isProjectRoot(runtime) ||
      (bundledPython && !runtimePython)) {
    _copyRuntime(bundled, runtime);
    _makeWritable(runtime);
    stampFile.writeAsStringSync(wanted);
  }
  return runtime;
}

void _copyRuntime(Directory bundled, Directory runtime) {
  runtime.createSync(recursive: true);
  for (final name in const ['tool', 'ahmi', 'assets', 'python']) {
    final source = Directory('${bundled.path}/$name');
    if (!source.existsSync()) {
      continue;
    }
    final dest = Directory('${runtime.path}/$name');
    if (name == 'assets') {
      _copyAssets(source, dest);
    } else {
      _copyDirectory(source, dest);
    }
  }
  final stamp = File('${bundled.path}/runtime.stamp');
  if (stamp.existsSync()) {
    stamp.copySync('${runtime.path}/runtime.stamp');
  }
}

void _copyAssets(Directory source, Directory dest) {
  dest.createSync(recursive: true);
  for (final entity in source.listSync()) {
    final name =
        entity.uri.pathSegments.where((segment) => segment.isNotEmpty).last;
    if (name == 'gifs' && Directory('${dest.path}/gifs').existsSync()) {
      continue;
    }
    final target = '${dest.path}/$name';
    if (entity is Directory) {
      _copyDirectory(entity, Directory(target));
    } else if (entity is File) {
      entity.copySync(target);
    }
  }
}

String? _readStamp(File file) {
  try {
    if (!file.existsSync()) {
      return null;
    }
    return file.readAsStringSync();
  } catch (_) {
    return null;
  }
}

void _makeWritable(Directory directory) {
  if (Platform.isWindows || !directory.existsSync()) {
    return;
  }
  Process.runSync('chmod', ['-R', 'u+rwX', directory.path]);
}

void _copyDirectory(Directory source, Directory dest) {
  dest.createSync(recursive: true);
  for (final entity in source.listSync(recursive: true)) {
    final relative = entity.path.substring(source.path.length);
    final target = '${dest.path}$relative';
    if (entity is Directory) {
      Directory(target).createSync(recursive: true);
    } else if (entity is File) {
      File(target).parent.createSync(recursive: true);
      entity.copySync(target);
    }
  }
}
