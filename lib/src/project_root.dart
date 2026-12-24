import 'dart:io';

/// Pasta do projeto Minitela, com `ahmi/` e `assets/`.
Directory findProjectRoot() {
  final candidates = <Directory>[
    Directory.current,
    File(Platform.resolvedExecutable).parent,
  ];
  for (final start in candidates) {
    var directory = start;
    for (var i = 0; i < 6; i++) {
      if (File('${directory.path}/ahmi/compile_acf.py').existsSync() &&
          Directory('${directory.path}/assets').existsSync()) {
        return directory;
      }
      final parent = directory.parent;
      if (parent.path == directory.path) {
        break;
      }
      directory = parent;
    }
  }
  return Directory.current;
}
