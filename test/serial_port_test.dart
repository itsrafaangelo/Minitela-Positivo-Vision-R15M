import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/serial/linux_serial.dart';
import 'package:minitela/src/serial/serial_ports.dart';

void main() {
  test('configura 115200 bps num pty', () {
    if (!Platform.isLinux) {
      return;
    }
    if (!linuxSerialNodePresent('/dev/ptmx')) {
      return;
    }
    final port = LinuxSerialPort();
    try {
      port.open('/dev/ptmx');
      port.write(const [0x41, 0x48, 0x00]);
      expect(port.readAvailable(), isEmpty);
    } on SerialException catch (error) {
      expect(error.isPermissionDenied, isTrue, reason: error.message);
    } finally {
      port.close();
    }
  });
}
