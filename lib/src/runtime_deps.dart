import 'dart:io';

import 'format.dart';

class RuntimeDeps {
  const RuntimeDeps();

  bool get wineReady {
    if (!Platform.isLinux) {
      return true;
    }
    if (_which('wine') || _which('wine64')) {
      return true;
    }
    final steam = Directory(
      '${Platform.environment['HOME'] ?? ''}/.local/share/Steam/steamapps/common',
    );
    if (!steam.existsSync()) {
      return false;
    }
    return steam
        .listSync()
        .whereType<Directory>()
        .any((dir) => File('${dir.path}/files/bin/wine').existsSync());
  }

  Future<void> installWine() async {
    if (!Platform.isLinux || wineReady) {
      return;
    }
    final command = _installCommand();
    if (command == null) {
      throw AppException(
        'Instale o Wine ou o Proton para compilar os GIFs da minitela.',
      );
    }
    final result = await Process.run('pkexec', command);
    if (result.exitCode != 0 || !wineReady) {
      throw AppException(
        'Não foi possível instalar o Wine: ${result.stderr}'.trim(),
      );
    }
  }

  List<String>? _installCommand() {
    if (_which('dnf')) {
      return const ['dnf', 'install', '-y', 'wine'];
    }
    if (_which('apt-get')) {
      return const ['apt-get', 'install', '-y', 'wine'];
    }
    return null;
  }

  bool _which(String command) {
    final path = Platform.environment['PATH'] ?? '';
    for (final dir in path.split(':')) {
      if (dir.isEmpty) {
        continue;
      }
      if (File('$dir/$command').existsSync()) {
        return true;
      }
    }
    return false;
  }
}
