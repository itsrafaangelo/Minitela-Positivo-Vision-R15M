import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/gif_apply.dart';
import 'package:minitela/src/serial/linux_serial.dart';
import 'package:minitela/src/serial/serial_ports.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-serial-');
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('lê o nome USB além de ttyACM', () {
    expect(
      linuxSerialPortLabel(
        nodeName: 'ttyACM0',
        vendor: 'CherryUSB',
        model: 'sxw-admin_CDC_DEMO',
        serial: '2022123456',
      ),
      'CherryUSB sxw-admin_CDC_DEMO · 2022123456 · ttyACM0',
    );
    expect(
      parseUsbByIdName('usb-CherryUSB_sxw-admin_CDC_DEMO_2022123456-if00')
          .model,
      'sxw-admin_CDC_DEMO',
    );
  });

  test('lista ttyACM do sysfs e do by-id mesmo sem nó em /dev', () async {
    if (!Platform.isLinux) {
      return;
    }
    final sys = Directory('${root.path}/sys/class/tty/ttyACM0/device')
      ..createSync(recursive: true);
    File('${sys.path}/manufacturer').writeAsStringSync('CherryUSB\n');
    File('${sys.path}/product').writeAsStringSync('sxw-admin_CDC_DEMO\n');
    File('${sys.path}/serial').writeAsStringSync('2022123456\n');
    Directory('${root.path}/sys/class/tty/ttyACM1').createSync(recursive: true);
    Directory('${root.path}/dev/serial/by-id').createSync(recursive: true);
    Link('${root.path}/dev/serial/by-id/usb-CherryUSB_sxw-admin_CDC_DEMO_2022123456-if00')
        .createSync('../../ttyACM0');
    File('${root.path}/dev/ttyACM9').writeAsStringSync('sobra');

    final devices = listLinuxSerialDevices(
      sysClassTty: '${root.path}/sys/class/tty',
      devDir: '${root.path}/dev',
      byIdDir: '${root.path}/dev/serial/by-id',
    );

    expect(devices.map((device) => device.nodeName), ['ttyACM0', 'ttyACM1']);
    expect(devices.first.vendor, 'CherryUSB');
    expect(devices.first.model, 'sxw-admin_CDC_DEMO');
    expect(devices.first.serial, '2022123456');
    expect(devices.first.nodePresent, isFalse);
    expect(
      devices.first.label,
      'CherryUSB sxw-admin_CDC_DEMO · 2022123456 · ttyACM0 · sem nó em /dev',
    );
    expect(devices.last.label, 'ttyACM1 · sem nó em /dev');
  });

  test('encontra o ttyACM real quando o kernel já o publicou', () {
    if (!Platform.isLinux ||
        !Directory('/sys/class/tty/ttyACM0').existsSync()) {
      return;
    }
    final ports = listLinuxSerialPorts();
    expect(ports, contains('/dev/ttyACM0'));
    final info = describeLinuxSerialPort('/dev/ttyACM0');
    expect(info.nodeName, 'ttyACM0');
    expect(info.label, contains('ttyACM0'));
    if (info.model != null) {
      expect(info.label, contains(info.model));
    }
  });

  test('abrir ttyACM sem nó em /dev explica o nome USB', () {
    if (!Platform.isLinux ||
        linuxSerialNodePresent('/dev/ttyACM0') ||
        !Directory('/sys/class/tty/ttyACM0').existsSync()) {
      return;
    }
    final port = LinuxSerialPort();
    expect(
      () => port.open('/dev/ttyACM0'),
      throwsA(
        isA<SerialException>().having(
          (error) => error.message,
          'message',
          contains('ttyACM0'),
        ),
      ),
    );
  });

  test('reconhece dispositivo de caractere existente', () {
    if (!Platform.isLinux) {
      return;
    }
    expect(linuxSerialNodePresent('/dev/null'), isTrue);
    expect(linuxSerialNodePresent('/dev/ttyACM0-inexistente'), isFalse);
  });

  test('espera a porta só quando o nó serial existe', () {
    if (!Platform.isLinux) {
      return;
    }
    if (linuxSerialNodePresent('/dev/ttyACM0')) {
      expect(
        newestAcmPort(const ['/dev/ttyACM0'], readyOnly: true),
        '/dev/ttyACM0',
      );
    } else {
      expect(newestAcmPort(const ['/dev/ttyACM0'], readyOnly: true), isNull);
      expect(newestAcmPort(const ['/dev/ttyACM0']), '/dev/ttyACM0');
    }
  });
}
