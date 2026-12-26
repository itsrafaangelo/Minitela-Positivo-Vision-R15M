import 'dart:io';
import 'dart:typed_data';

import 'linux_serial.dart';
import 'windows_serial.dart';

abstract class SerialPort {
  bool get isOpen;

  void open(String path);

  void close();

  void write(List<int> data);

  Uint8List readAvailable([int capacity = 512]);

  void drain();
}

class LinuxSerialAdapter implements SerialPort {
  LinuxSerialAdapter([LinuxSerialPort? port])
      : _port = port ?? LinuxSerialPort();

  final LinuxSerialPort _port;

  @override
  bool get isOpen => _port.isOpen;

  @override
  void open(String path) => _port.open(path);

  @override
  void close() => _port.close();

  @override
  void write(List<int> data) => _port.write(data);

  @override
  Uint8List readAvailable([int capacity = 512]) =>
      _port.readAvailable(capacity);

  @override
  void drain() => _port.drain();
}

class WindowsSerialAdapter implements SerialPort {
  WindowsSerialAdapter([WindowsSerialPort? port])
      : _port = port ?? WindowsSerialPort();

  final WindowsSerialPort _port;

  @override
  bool get isOpen => _port.isOpen;

  @override
  void open(String path) => _port.open(path);

  @override
  void close() => _port.close();

  @override
  void write(List<int> data) => _port.write(data);

  @override
  Uint8List readAvailable([int capacity = 512]) =>
      _port.readAvailable(capacity);

  @override
  void drain() => _port.drain();
}

SerialPort createSerialPort() {
  if (Platform.isWindows) {
    return WindowsSerialAdapter();
  }
  return LinuxSerialAdapter();
}

List<String> listSerialPorts() {
  if (Platform.isWindows) {
    return listWindowsSerialPorts();
  }
  return listLinuxSerialPorts();
}
