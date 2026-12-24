import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/config/autostart.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-autostart-');
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  Autostart linuxAutostart({String executable = '/opt/minitela/minitela'}) {
    return Autostart(
      executable: executable,
      linuxAutostartDir: Directory('${root.path}/autostart'),
      linux: true,
      windows: false,
    );
  }

  test('grava e remove o arquivo de autostart no Linux', () async {
    final autostart = linuxAutostart(
      executable: '/home/user/Apps/Minitela App.AppImage',
    );

    expect(await autostart.isEnabled(), isFalse);

    await autostart.setEnabled(true);
    expect(await autostart.isEnabled(), isTrue);
    expect(autostart.linuxDesktopFile.existsSync(), isTrue);

    final contents = autostart.linuxDesktopFile.readAsStringSync();
    expect(contents, contains('Name=Minitela'));
    expect(
      contents,
      contains('Exec="/home/user/Apps/Minitela App.AppImage"'),
    );
    expect(contents, contains('X-GNOME-Autostart-enabled=true'));

    await autostart.setEnabled(false);
    expect(await autostart.isEnabled(), isFalse);
    expect(autostart.linuxDesktopFile.existsSync(), isFalse);
  });

  test('considera desligado quando o desktop de autostart está oculto',
      () async {
    final autostart = linuxAutostart();
    await autostart.linuxAutostartDir.create(recursive: true);
    await autostart.linuxDesktopFile.writeAsString(
      '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=Minitela\n'
      'Exec=/opt/minitela/minitela\n'
      'Hidden=true\n',
    );

    expect(await autostart.isEnabled(), isFalse);
  });

  test('grava e consulta a chave Run no Windows', () async {
    final registry = <String, String>{};
    final autostart = Autostart(
      executable: r'C:\Program Files\Minitela\minitela.exe',
      linux: false,
      windows: true,
      runProcess: (command, arguments) async {
        expect(command, 'reg');
        if (arguments.first == 'query') {
          final enabled = registry.containsKey(Autostart.windowsValueName);
          return ProcessResult(1, enabled ? 0 : 1, '', '');
        }
        if (arguments.first == 'add') {
          registry[Autostart.windowsValueName] =
              arguments[arguments.length - 2];
          return ProcessResult(1, 0, '', '');
        }
        if (arguments.first == 'delete') {
          registry.remove(Autostart.windowsValueName);
          return ProcessResult(1, 0, '', '');
        }
        return ProcessResult(1, 1, '', 'comando inválido');
      },
    );

    expect(await autostart.isEnabled(), isFalse);
    await autostart.setEnabled(true);
    expect(await autostart.isEnabled(), isTrue);
    expect(
      registry[Autostart.windowsValueName],
      r'"C:\Program Files\Minitela\minitela.exe"',
    );

    await autostart.setEnabled(false);
    expect(await autostart.isEnabled(), isFalse);
  });

  test('escolhe o AppImage como comando de inicialização', () {
    expect(
      linuxDesktopEntry('/usr/bin/minitela'),
      contains('Exec=/usr/bin/minitela'),
    );
    expect(quoteDesktopExec('/opt/minitela'), '/opt/minitela');
    expect(
      quoteWindowsCommand(r'C:\Minitela\minitela.exe'),
      r'C:\Minitela\minitela.exe',
    );
  });

  test('escolhe a pasta de autostart do usuário', () {
    final dir = defaultLinuxAutostartDir();
    expect(dir.path, contains('autostart'));
  });
}
