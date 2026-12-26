import 'dart:ffi' as ffi;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'linux_serial.dart';

/// Porta serial USB (COMx) no Windows, 8N1, 115200.
class WindowsSerialPort {
  WindowsSerialPort() {
    final kernel = ffi.DynamicLibrary.open('kernel32.dll');
    _createFile =
        kernel.lookupFunction<_CreateFileC, _CreateFileDart>('CreateFileW');
    _closeHandle = kernel.lookupFunction<_HandleC, _HandleDart>('CloseHandle');
    _readFile = kernel.lookupFunction<_ReadFileC, _ReadFileDart>('ReadFile');
    _writeFile =
        kernel.lookupFunction<_WriteFileC, _WriteFileDart>('WriteFile');
    _getCommState =
        kernel.lookupFunction<_CommStateC, _CommStateDart>('GetCommState');
    _setCommState =
        kernel.lookupFunction<_CommStateC, _CommStateDart>('SetCommState');
    _setCommTimeouts =
        kernel.lookupFunction<_TimeoutsC, _TimeoutsDart>('SetCommTimeouts');
    _purgeComm = kernel.lookupFunction<_PurgeC, _PurgeDart>('PurgeComm');
    _getLastError =
        kernel.lookupFunction<_LastErrorC, _LastErrorDart>('GetLastError');
  }

  static const _genericRead = 0x80000000;
  static const _genericWrite = 0x40000000;
  static const _openExisting = 3;
  static const _invalidHandle = -1;
  static const _purgeRxClear = 0x0008;
  static const _purgeTxClear = 0x0004;

  late final _CreateFileDart _createFile;
  late final _HandleDart _closeHandle;
  late final _ReadFileDart _readFile;
  late final _WriteFileDart _writeFile;
  late final _CommStateDart _getCommState;
  late final _CommStateDart _setCommState;
  late final _TimeoutsDart _setCommTimeouts;
  late final _PurgeDart _purgeComm;
  late final _LastErrorDart _getLastError;

  int? _handle;

  bool get isOpen => _handle != null;

  void open(String path) {
    if (_handle != null) {
      close();
    }
    final device = path.startsWith(r'\\.\') ? path : '\\\\.\\$path';
    final nativePath = device.toNativeUtf16();
    final handle = _createFile(
      nativePath,
      _genericRead | _genericWrite,
      0,
      ffi.nullptr,
      _openExisting,
      0,
      0,
    );
    malloc.free(nativePath);
    if (handle == _invalidHandle || handle == 0) {
      throw _error('Não foi possível abrir $path');
    }

    final dcb = calloc<_Dcb>();
    try {
      dcb.ref.dcBlength = ffi.sizeOf<_Dcb>();
      if (_getCommState(handle, dcb) == 0) {
        _closeHandle(handle);
        throw _error('Não foi possível ler a configuração de $path');
      }
      dcb.ref.baudRate = 115200;
      dcb.ref.byteSize = 8;
      dcb.ref.parity = 0;
      dcb.ref.stopBits = 0;
      dcb.ref.flags = 1; // fBinary
      if (_setCommState(handle, dcb) == 0) {
        _closeHandle(handle);
        throw _error('Não foi possível configurar $path');
      }
    } finally {
      calloc.free(dcb);
    }

    final timeouts = calloc<_CommTimeouts>();
    try {
      timeouts.ref.readIntervalTimeout = 0xffffffff;
      timeouts.ref.readTotalTimeoutMultiplier = 0;
      timeouts.ref.readTotalTimeoutConstant = 0;
      timeouts.ref.writeTotalTimeoutMultiplier = 0;
      timeouts.ref.writeTotalTimeoutConstant = 500;
      _setCommTimeouts(handle, timeouts);
    } finally {
      calloc.free(timeouts);
    }

    _purgeComm(handle, _purgeRxClear | _purgeTxClear);
    _handle = handle;
  }

  void close() {
    final handle = _handle;
    _handle = null;
    if (handle != null) {
      _closeHandle(handle);
    }
  }

  void write(List<int> data) {
    final handle = _requireHandle();
    var offset = 0;
    while (offset < data.length) {
      final remaining = data.length - offset;
      final buffer = malloc<ffi.Uint8>(remaining);
      final written = calloc<ffi.Uint32>();
      try {
        buffer.asTypedList(remaining).setAll(0, data.skip(offset));
        if (_writeFile(handle, buffer, remaining, written, ffi.nullptr) == 0) {
          throw _error('Falha ao escrever na porta');
        }
        if (written.value == 0) {
          throw SerialException('A porta serial não aceitou os dados.');
        }
        offset += written.value;
      } finally {
        malloc.free(buffer);
        calloc.free(written);
      }
    }
  }

  Uint8List readAvailable([int capacity = 512]) {
    final handle = _requireHandle();
    final buffer = malloc<ffi.Uint8>(capacity);
    final read = calloc<ffi.Uint32>();
    try {
      if (_readFile(handle, buffer, capacity, read, ffi.nullptr) == 0) {
        throw _error('Falha ao ler a porta');
      }
      if (read.value == 0) {
        return Uint8List(0);
      }
      return Uint8List.fromList(buffer.asTypedList(read.value));
    } finally {
      malloc.free(buffer);
      calloc.free(read);
    }
  }

  void drain() {
    final deadline = DateTime.now().add(const Duration(milliseconds: 80));
    while (DateTime.now().isBefore(deadline)) {
      if (readAvailable(256).isEmpty) {
        return;
      }
    }
  }

  int _requireHandle() {
    final handle = _handle;
    if (handle == null) {
      throw SerialException('A porta serial não está aberta.');
    }
    return handle;
  }

  SerialException _error(String prefix) {
    final code = _getLastError();
    if (code == 5) {
      return SerialException('Sem permissão para abrir a porta serial.',
          errno: code);
    }
    if (code == 2) {
      return SerialException('A porta serial não existe mais.', errno: code);
    }
    if (code == 32) {
      return SerialException('A porta está em uso por outro programa.',
          errno: code);
    }
    return SerialException('$prefix (erro $code).', errno: code);
  }
}

List<String> listWindowsSerialPorts() {
  final ports = <String>[];
  for (var index = 1; index <= 64; index++) {
    final name = 'COM$index';
    final device = '\\\\.\\$name'.toNativeUtf16();
    final kernel = ffi.DynamicLibrary.open('kernel32.dll');
    final createFile =
        kernel.lookupFunction<_CreateFileC, _CreateFileDart>('CreateFileW');
    final closeHandle =
        kernel.lookupFunction<_HandleC, _HandleDart>('CloseHandle');
    final handle =
        createFile(device, 0x80000000 | 0x40000000, 0, ffi.nullptr, 3, 0, 0);
    malloc.free(device);
    if (handle != -1 && handle != 0) {
      closeHandle(handle);
      ports.add(name);
    }
  }
  return ports;
}

final class _Dcb extends ffi.Struct {
  @ffi.Uint32()
  external int dcBlength;
  @ffi.Uint32()
  external int baudRate;
  @ffi.Uint32()
  external int flags;
  @ffi.Uint16()
  external int wReserved;
  @ffi.Uint16()
  external int xonLim;
  @ffi.Uint16()
  external int xoffLim;
  @ffi.Uint8()
  external int byteSize;
  @ffi.Uint8()
  external int parity;
  @ffi.Uint8()
  external int stopBits;
  @ffi.Int8()
  external int xonChar;
  @ffi.Int8()
  external int xoffChar;
  @ffi.Int8()
  external int errorChar;
  @ffi.Int8()
  external int eofChar;
  @ffi.Int8()
  external int evtChar;
  @ffi.Uint16()
  external int wReserved1;
}

final class _CommTimeouts extends ffi.Struct {
  @ffi.Uint32()
  external int readIntervalTimeout;
  @ffi.Uint32()
  external int readTotalTimeoutMultiplier;
  @ffi.Uint32()
  external int readTotalTimeoutConstant;
  @ffi.Uint32()
  external int writeTotalTimeoutMultiplier;
  @ffi.Uint32()
  external int writeTotalTimeoutConstant;
}

typedef _CreateFileC = ffi.IntPtr Function(
  ffi.Pointer<Utf16> name,
  ffi.Uint32 access,
  ffi.Uint32 share,
  ffi.Pointer<ffi.Void> security,
  ffi.Uint32 creation,
  ffi.Uint32 flags,
  ffi.IntPtr templateFile,
);
typedef _CreateFileDart = int Function(
  ffi.Pointer<Utf16> name,
  int access,
  int share,
  ffi.Pointer<ffi.Void> security,
  int creation,
  int flags,
  int templateFile,
);
typedef _HandleC = ffi.Int32 Function(ffi.IntPtr handle);
typedef _HandleDart = int Function(int handle);
typedef _ReadFileC = ffi.Int32 Function(
  ffi.IntPtr handle,
  ffi.Pointer<ffi.Uint8> buffer,
  ffi.Uint32 size,
  ffi.Pointer<ffi.Uint32> read,
  ffi.Pointer<ffi.Void> overlapped,
);
typedef _ReadFileDart = int Function(
  int handle,
  ffi.Pointer<ffi.Uint8> buffer,
  int size,
  ffi.Pointer<ffi.Uint32> read,
  ffi.Pointer<ffi.Void> overlapped,
);
typedef _WriteFileC = ffi.Int32 Function(
  ffi.IntPtr handle,
  ffi.Pointer<ffi.Uint8> buffer,
  ffi.Uint32 size,
  ffi.Pointer<ffi.Uint32> written,
  ffi.Pointer<ffi.Void> overlapped,
);
typedef _WriteFileDart = int Function(
  int handle,
  ffi.Pointer<ffi.Uint8> buffer,
  int size,
  ffi.Pointer<ffi.Uint32> written,
  ffi.Pointer<ffi.Void> overlapped,
);
typedef _CommStateC = ffi.Int32 Function(
    ffi.IntPtr handle, ffi.Pointer<_Dcb> dcb);
typedef _CommStateDart = int Function(int handle, ffi.Pointer<_Dcb> dcb);
typedef _TimeoutsC = ffi.Int32 Function(
  ffi.IntPtr handle,
  ffi.Pointer<_CommTimeouts> timeouts,
);
typedef _TimeoutsDart = int Function(
  int handle,
  ffi.Pointer<_CommTimeouts> timeouts,
);
typedef _PurgeC = ffi.Int32 Function(ffi.IntPtr handle, ffi.Uint32 flags);
typedef _PurgeDart = int Function(int handle, int flags);
typedef _LastErrorC = ffi.Uint32 Function();
typedef _LastErrorDart = int Function();
