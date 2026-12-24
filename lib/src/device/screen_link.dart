import 'dart:async';

import '../format.dart';
import '../protocol/frame.dart';
import '../protocol/registers.dart';
import '../serial/serial_port.dart';

abstract class ScreenLink {
  bool get isOpen;

  Future<int> openAndHandshake(String port);

  Future<void> close();

  Future<void> setBrightness(int level);

  Future<void> reboot();

  Future<void> showPage(int page);

  Future<void> writeNumbers(
    List<RegisterValue> registers, {
    Duration? timeout,
    int? retries,
  });

  Future<void> writeText(
    int register,
    String text, {
    Duration? timeout,
    int? retries,
  });

  Future<int?> readNumber(int register);

  Future<String?> readText(int register, {int maxLength = 48});
}

class SerialScreenLink implements ScreenLink {
  SerialScreenLink({SerialPort? port}) : _port = port ?? createSerialPort();

  final SerialPort _port;
  final FrameParser _parser = FrameParser();
  Future<void> _queue = Future<void>.value();

  @override
  bool get isOpen => _port.isOpen;

  @override
  Future<int> openAndHandshake(String port) {
    return _exclusive(() async {
      if (_port.isOpen) {
        _port.close();
      }
      _parser.clear();
      _port.open(port);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        final response = await _transact(
          cmdHandshake,
          const [],
          expect: cmdHandshakeResponse,
          timeout: const Duration(seconds: 2),
          retries: 4,
        );
        return readU32(response.content);
      } catch (error) {
        _port.close();
        rethrow;
      }
    });
  }

  @override
  Future<void> close() {
    return _exclusive(() async {
      _parser.clear();
      _port.close();
    });
  }

  @override
  Future<void> setBrightness(int level) {
    final clamped = level.clamp(0, 100);
    return writeNumbers([RegisterValue(regBrightness, clamped)]);
  }

  @override
  Future<void> reboot() {
    return _exclusive(() async {
      await _transact(
        cmdReboot,
        const [],
        expect: cmdRebootResponse,
        timeout: const Duration(seconds: 2),
        retries: 1,
      );
    });
  }

  @override
  Future<void> showPage(int page) {
    return writeNumbers([RegisterValue(regCurrentPage, page)]);
  }

  @override
  Future<void> writeNumbers(
    List<RegisterValue> registers, {
    Duration? timeout,
    int? retries,
  }) {
    return _exclusive(() async {
      for (var index = 0; index < registers.length; index += 16) {
        final end =
            index + 16 < registers.length ? index + 16 : registers.length;
        await _transact(
          cmdSetRegister,
          encodeNumberWrite(registers.sublist(index, end)),
          expect: cmdSetRegisterResponse,
          timeout: timeout ?? const Duration(seconds: 2),
          retries: retries ?? 3,
        );
      }
    });
  }

  @override
  Future<void> writeText(
    int register,
    String text, {
    Duration? timeout,
    int? retries,
  }) {
    final bytes = _clip(text);
    return _exclusive(() async {
      await _transact(
        cmdSetRegister,
        encodeTextWrite(register, bytes),
        expect: cmdSetRegisterResponse,
        timeout: timeout ?? const Duration(seconds: 2),
        retries: retries ?? 3,
      );
    });
  }

  @override
  Future<int?> readNumber(int register) {
    return _exclusive(() async {
      final response = await _transact(
        cmdSetRegister,
        encodeNumberRead([register]),
        expect: cmdSetRegisterResponse,
      );
      return parseNumberRead(response.content, register);
    });
  }

  @override
  Future<String?> readText(int register, {int maxLength = 48}) {
    return _exclusive(() async {
      final response = await _transact(
        cmdSetRegister,
        encodeTextRead(register, maxLength),
        expect: cmdSetRegisterResponse,
      );
      return parseTextRead(response.content, register);
    });
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<ProtocolFrame> _transact(
    int type,
    List<int> content, {
    required int expect,
    Duration timeout = const Duration(seconds: 2),
    int retries = 3,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt <= retries; attempt++) {
      _port.drain();
      _parser.clear();
      _port.write(buildFrame(type, content));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final deadline = DateTime.now().add(timeout);
      while (DateTime.now().isBefore(deadline)) {
        final chunk = _port.readAvailable();
        if (chunk.isNotEmpty) {
          _parser.add(chunk);
        }
        ProtocolFrame? frame;
        while ((frame = _parser.next()) != null) {
          if (frame!.type == expect) {
            return frame;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      lastError = TimeoutException('A tela não respondeu.');
    }
    throw lastError ?? TimeoutException('A tela não respondeu.');
  }
}

List<int> _clip(String text) => encodeScreenText(text);
