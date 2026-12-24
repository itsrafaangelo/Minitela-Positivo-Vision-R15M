import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'serial_ports.dart';

class SerialException implements Exception {
  SerialException(this.message, {this.errno});

  final String message;
  final int? errno;

  bool get isPermissionDenied => errno == 13;

  @override
  String toString() => message;
}

/// Porta serial USB (ttyACM / ttyUSB) em modo cru, 8N1, 115200.
///
/// No glibc deste Fedora, `B115200` vale 115200 de verdade. A velocidade é
/// aplicada por `cfsetispeed` / `cfsetospeed`, sem gravar o código antigo
/// de baud na máscara CBAUD.
class LinuxSerialPort {
  LinuxSerialPort() {
    _open = _libc.lookupFunction<_OpenC, _OpenDart>('open');
    _close = _libc.lookupFunction<_FdC, _FdDart>('close');
    _read = _libc.lookupFunction<_IoC, _IoDart>('read');
    _write = _libc.lookupFunction<_IoC, _IoDart>('write');
    _tcgetattr = _libc.lookupFunction<_TermiosC, _TermiosDart>('tcgetattr');
    _tcsetattr = _libc.lookupFunction<_TcsetattrC, _TcsetattrDart>('tcsetattr');
    _tcflush = _libc.lookupFunction<_FdArgC, _FdArgDart>('tcflush');
    _cfsetispeed = _libc.lookupFunction<_CfsetC, _CfsetDart>('cfsetispeed');
    _cfsetospeed = _libc.lookupFunction<_CfsetC, _CfsetDart>('cfsetospeed');
    _errnoLocation =
        _libc.lookupFunction<_ErrnoC, _ErrnoDart>('__errno_location');
    _strerror = _libc.lookupFunction<_StrerrorC, _StrerrorDart>('strerror');
  }

  static const _oRdwr = 2;
  static const _oNoctty = 256;
  static const _oNonblock = 2048;
  static const _baud = 115200;
  // glibc tradicional (Ubuntu) usa B115200 = 0x1002; no Fedora o valor é 115200.
  static const _b115200 = 0x1002;
  static const _tcsanow = 0;
  static const _tcioflush = 2;
  static const _eagain = 11;

  final ffi.DynamicLibrary _libc = ffi.DynamicLibrary.open('libc.so.6');
  int? _fd;

  late final _OpenDart _open;
  late final _FdDart _close;
  late final _IoDart _read;
  late final _IoDart _write;
  late final _TermiosDart _tcgetattr;
  late final _TcsetattrDart _tcsetattr;
  late final _FdArgDart _tcflush;
  late final _CfsetDart _cfsetispeed;
  late final _CfsetDart _cfsetospeed;
  late final _ErrnoDart _errnoLocation;
  late final _StrerrorDart _strerror;

  bool get isOpen => _fd != null;

  void open(String path) {
    if (_fd != null) {
      close();
    }
    final openPath = resolveLinuxSerialOpenPath(path);
    if (!linuxSerialNodePresent(openPath)) {
      throw SerialException(missingLinuxSerialNodeMessage(path), errno: 2);
    }
    final nativePath = openPath.toNativeUtf8();
    final fd = _open(nativePath, _oRdwr | _oNoctty | _oNonblock);
    malloc.free(nativePath);
    if (fd < 0) {
      throw _error('Não foi possível abrir $path');
    }

    final termios = calloc<ffi.Uint8>(64);
    try {
      if (_tcgetattr(fd, termios) != 0) {
        _close(fd);
        throw _error('Não foi possível ler a configuração de $path');
      }
      if (!_applyBaud(termios)) {
        _close(fd);
        throw _error('Não foi possível definir 115200 bps em $path');
      }
      _makeRaw(termios);
      if (_tcsetattr(fd, _tcsanow, termios) != 0) {
        _close(fd);
        throw _error('Não foi possível configurar $path');
      }
    } finally {
      calloc.free(termios);
    }

    _tcflush(fd, _tcioflush);
    _fd = fd;
  }

  void close() {
    final fd = _fd;
    _fd = null;
    if (fd != null) {
      _close(fd);
    }
  }

  void write(List<int> data) {
    final fd = _requireFd();
    var offset = 0;
    while (offset < data.length) {
      final remaining = data.length - offset;
      final buffer = malloc<ffi.Uint8>(remaining);
      try {
        buffer.asTypedList(remaining).setAll(0, data.skip(offset));
        final written = _write(fd, buffer, remaining);
        if (written < 0) {
          final code = _errno();
          if (code == _eagain) {
            continue;
          }
          throw _error('Falha ao escrever na porta');
        }
        offset += written;
      } finally {
        malloc.free(buffer);
      }
    }
  }

  Uint8List readAvailable([int capacity = 512]) {
    final fd = _requireFd();
    final buffer = malloc<ffi.Uint8>(capacity);
    try {
      final count = _read(fd, buffer, capacity);
      if (count < 0) {
        final code = _errno();
        if (code == _eagain) {
          return Uint8List(0);
        }
        throw _error('Falha ao ler a porta');
      }
      if (count == 0) {
        return Uint8List(0);
      }
      return Uint8List.fromList(buffer.asTypedList(count));
    } finally {
      malloc.free(buffer);
    }
  }

  void drain() {
    final fd = _requireFd();
    final buffer = malloc<ffi.Uint8>(256);
    try {
      final deadline = DateTime.now().add(const Duration(milliseconds: 80));
      while (DateTime.now().isBefore(deadline)) {
        final count = _read(fd, buffer, 256);
        if (count <= 0) {
          return;
        }
      }
    } finally {
      malloc.free(buffer);
    }
    _tcflush(fd, _tcioflush);
  }

  int _requireFd() {
    final fd = _fd;
    if (fd == null) {
      throw SerialException('A porta serial não está aberta.');
    }
    return fd;
  }

  bool _applyBaud(ffi.Pointer<ffi.Uint8> termios) {
    if (_cfsetispeed(termios, _baud) == 0 &&
        _cfsetospeed(termios, _baud) == 0) {
      return true;
    }
    return _cfsetispeed(termios, _b115200) == 0 &&
        _cfsetospeed(termios, _b115200) == 0;
  }

  void _makeRaw(ffi.Pointer<ffi.Uint8> termios) {
    final words = termios.cast<ffi.Uint32>();
    words[0] &= ~(1 | 2 | 8 | 32 | 64 | 128 | 256 | 1024);
    words[1] &= ~1;
    var cflag = words[2];
    cflag &= ~48;
    cflag |= 48;
    cflag &= ~(256 | 64);
    cflag |= 2048 | 128;
    words[2] = cflag;
    words[3] &= ~(8 | 64 | 2 | 1 | 32768);
    final control = termios + 17;
    control[5] = 0;
    control[6] = 0;
  }

  int _errno() => _errnoLocation().value;

  SerialException _error(String prefix) {
    final code = _errno();
    final detail = _strerror(code).toDartString();
    if (code == 13) {
      return SerialException(
        'Sem permissão para abrir a porta serial. '
        'Adicione seu usuário ao grupo dialout e entre de novo na sessão.',
        errno: code,
      );
    }
    if (code == 2) {
      return SerialException('A porta serial não existe mais.', errno: code);
    }
    if (code == 16) {
      return SerialException(
        'A porta está em uso por outro programa.',
        errno: code,
      );
    }
    return SerialException('$prefix ($detail).', errno: code);
  }
}

List<String> listLinuxSerialPorts() => listLinuxSerialPortPaths();

typedef _OpenC = ffi.Int32 Function(ffi.Pointer<Utf8> path, ffi.Int32 flags);
typedef _OpenDart = int Function(ffi.Pointer<Utf8> path, int flags);
typedef _FdC = ffi.Int32 Function(ffi.Int32 fd);
typedef _FdDart = int Function(int fd);
typedef _IoC = ffi.IntPtr Function(
    ffi.Int32 fd, ffi.Pointer<ffi.Uint8> buffer, ffi.IntPtr count);
typedef _IoDart = int Function(
    int fd, ffi.Pointer<ffi.Uint8> buffer, int count);
typedef _TermiosC = ffi.Int32 Function(
    ffi.Int32 fd, ffi.Pointer<ffi.Uint8> termios);
typedef _TermiosDart = int Function(int fd, ffi.Pointer<ffi.Uint8> termios);
typedef _TcsetattrC = ffi.Int32 Function(
    ffi.Int32 fd, ffi.Int32 actions, ffi.Pointer<ffi.Uint8> termios);
typedef _TcsetattrDart = int Function(
    int fd, int actions, ffi.Pointer<ffi.Uint8> termios);
typedef _FdArgC = ffi.Int32 Function(ffi.Int32 fd, ffi.Int32 arg);
typedef _FdArgDart = int Function(int fd, int arg);
typedef _CfsetC = ffi.Int32 Function(
    ffi.Pointer<ffi.Uint8> termios, ffi.Uint32 speed);
typedef _CfsetDart = int Function(ffi.Pointer<ffi.Uint8> termios, int speed);
typedef _ErrnoC = ffi.Pointer<ffi.Int32> Function();
typedef _ErrnoDart = ffi.Pointer<ffi.Int32> Function();
typedef _StrerrorC = ffi.Pointer<Utf8> Function(ffi.Int32 err);
typedef _StrerrorDart = ffi.Pointer<Utf8> Function(int err);
