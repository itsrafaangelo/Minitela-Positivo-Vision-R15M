import 'dart:io';

/// Falha ao gravar ou remover a inicialização automática do sistema.
class AutostartException implements Exception {
  AutostartException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Liga ou desliga a abertura da Minitela junto com a sessão.
class Autostart {
  Autostart({
    String? executable,
    Directory? linuxAutostartDir,
    Future<ProcessResult> Function(String executable, List<String> arguments)?
        runProcess,
    bool? linux,
    bool? windows,
  })  : executable = executable ?? defaultLaunchExecutable(),
        linuxAutostartDir = linuxAutostartDir ?? defaultLinuxAutostartDir(),
        _runProcess = runProcess ?? Process.run,
        linux = linux ?? Platform.isLinux,
        windows = windows ?? Platform.isWindows;

  static const windowsValueName = 'Minitela';
  static const windowsRunKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const desktopFileName = 'minitela.desktop';

  final String executable;
  final Directory linuxAutostartDir;
  final bool linux;
  final bool windows;
  final Future<ProcessResult> Function(
    String executable,
    List<String> arguments,
  ) _runProcess;

  File get linuxDesktopFile => File(
      '${linuxAutostartDir.path}${Platform.pathSeparator}$desktopFileName');

  Future<bool> isEnabled() async {
    if (linux) {
      return _linuxEnabled();
    }
    if (windows) {
      return _windowsEnabled();
    }
    return false;
  }

  Future<void> setEnabled(bool enabled) async {
    if (linux) {
      await _linuxSet(enabled);
      return;
    }
    if (windows) {
      await _windowsSet(enabled);
      return;
    }
    throw AutostartException(
      'A inicialização automática está disponível no Linux e no Windows.',
    );
  }

  Future<bool> _linuxEnabled() async {
    final file = linuxDesktopFile;
    if (!await file.exists()) {
      return false;
    }
    try {
      final values = parseDesktopEntry(await file.readAsString());
      if (_desktopFlag(values['Hidden'])) {
        return false;
      }
      if (values.containsKey('X-GNOME-Autostart-enabled') &&
          !_desktopFlag(values['X-GNOME-Autostart-enabled'], fallback: true)) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _linuxSet(bool enabled) async {
    final file = linuxDesktopFile;
    if (!enabled) {
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }
    await linuxAutostartDir.create(recursive: true);
    await file.writeAsString(linuxDesktopEntry(executable));
  }

  Future<bool> _windowsEnabled() async {
    final result = await _runProcess('reg', [
      'query',
      windowsRunKey,
      '/v',
      windowsValueName,
    ]);
    return result.exitCode == 0;
  }

  Future<void> _windowsSet(bool enabled) async {
    if (enabled) {
      final result = await _runProcess('reg', [
        'add',
        windowsRunKey,
        '/v',
        windowsValueName,
        '/t',
        'REG_SZ',
        '/d',
        quoteWindowsCommand(executable),
        '/f',
      ]);
      if (result.exitCode != 0) {
        throw AutostartException(
          'Não consegui ativar a inicialização automática.',
        );
      }
      return;
    }
    final current = await _windowsEnabled();
    if (!current) {
      return;
    }
    final result = await _runProcess('reg', [
      'delete',
      windowsRunKey,
      '/v',
      windowsValueName,
      '/f',
    ]);
    if (result.exitCode != 0) {
      throw AutostartException(
        'Não consegui desativar a inicialização automática.',
      );
    }
  }
}

/// Caminho usado para reabrir o app no login.
String defaultLaunchExecutable() {
  if (Platform.isLinux) {
    final appImage = Platform.environment['APPIMAGE'];
    if (appImage != null && appImage.trim().isNotEmpty) {
      return appImage;
    }
  }
  return Platform.resolvedExecutable;
}

/// Pasta de autostart do usuário no Linux.
Directory defaultLinuxAutostartDir() {
  final xdg = Platform.environment['XDG_CONFIG_HOME'];
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  final base = (xdg != null && xdg.isNotEmpty) ? xdg : '$home/.config';
  return Directory('$base/autostart');
}

/// Conteúdo do arquivo `.desktop` gravado em `~/.config/autostart`.
String linuxDesktopEntry(String executable) {
  return '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=Minitela\n'
      'Comment=Controle da tela auxiliar Minitela\n'
      'Exec=${quoteDesktopExec(executable)}\n'
      'Icon=minitela\n'
      'Terminal=false\n'
      'X-GNOME-Autostart-enabled=true\n'
      'Hidden=false\n';
}

/// Aspas no `Exec` quando o caminho tem espaço ou caractere reservado.
String quoteDesktopExec(String executable) {
  final escaped = executable.replaceAll('%', '%%');
  final needsQuotes = escaped.contains(RegExp(r'[\s"\\$`]'));
  if (!needsQuotes) {
    return escaped;
  }
  final quoted = escaped.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
  return '"$quoted"';
}

/// Aspas no comando gravado no Registro do Windows.
String quoteWindowsCommand(String executable) {
  if (executable.startsWith('"') && executable.endsWith('"')) {
    return executable;
  }
  if (executable.contains(' ')) {
    return '"$executable"';
  }
  return executable;
}

/// Lê chaves simples de um arquivo `.desktop`.
Map<String, String> parseDesktopEntry(String contents) {
  final values = <String, String>{};
  for (final raw in contents.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith('[')) {
      continue;
    }
    final separator = line.indexOf('=');
    if (separator <= 0) {
      continue;
    }
    values[line.substring(0, separator).trim()] =
        line.substring(separator + 1).trim();
  }
  return values;
}

bool _desktopFlag(String? value, {bool fallback = false}) {
  if (value == null) {
    return fallback;
  }
  final normalized = value.trim().toLowerCase();
  if (normalized == 'true' || normalized == '1') {
    return true;
  }
  if (normalized == 'false' || normalized == '0') {
    return false;
  }
  return fallback;
}
