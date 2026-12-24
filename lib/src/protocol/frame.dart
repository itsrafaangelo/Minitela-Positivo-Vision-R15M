import 'dart:typed_data';

import '../format.dart';

/// Quadro da Minitela:
/// `[0x41 0x48] [controle 2 BE] [tipo 2 BE] [conteúdo] [crc 2 BE] [0x4D 0x49]`.
/// O campo de CRC existe sempre. Com CRC desligado ele vai zerado.
const cmdHandshake = 0x0080;
const cmdHandshakeResponse = 0x00C0;
const cmdReboot = 0x0070;
const cmdRebootResponse = 0x00B0;
const cmdSwitchState = 0x0071;
const cmdSwitchStateResponse = 0x00B1;
const cmdRequestDownload = 0x0081;
const cmdRequestDownloadResponse = 0x00C1;
const cmdDownloadData = 0x0082;
const cmdDownloadDataResponse = 0x00C2;
const cmdDownloadStatus = 0x0085;
const cmdDownloadStatusResponse = 0x00C5;
const cmdDownloadComplete = 0x008F;
const cmdDownloadCompleteResponse = 0x00CF;
const cmdSetRegister = 0x0090;
const cmdSetRegisterResponse = 0x00D0;

class ProtocolFrame {
  const ProtocolFrame({
    required this.type,
    required this.content,
  });

  final int type;
  final Uint8List content;
}

class RegisterValue {
  const RegisterValue(this.id, this.value);

  final int id;
  final int value;
}

final List<int> _crcTable = List<int>.generate(256, (index) {
  var crc = index;
  for (var bit = 0; bit < 8; bit++) {
    if ((crc & 0x0001) != 0) {
      crc = (crc >> 1) ^ 0xA001;
    } else {
      crc >>= 1;
    }
  }
  return crc;
});

/// CRC-16/ARC (IBM), o mesmo usado pelo firmware.
int crc16(List<int> data) {
  var crc = 0;
  for (final byte in data) {
    crc = ((crc >> 8) ^ _crcTable[(crc ^ byte) & 0xFF]) & 0xFFFF;
  }
  return crc;
}

Uint8List buildFrame(int type, List<int> content, {bool crcEnabled = false}) {
  final dataLength = 2 + content.length;
  var control = dataLength & 0x7FFF;
  if (crcEnabled) {
    control |= 0x8000;
  }

  final builder = BytesBuilder(copy: false);
  builder.add([0x41, 0x48]);
  builder.add([(control >> 8) & 0xFF, control & 0xFF]);
  builder.add([(type >> 8) & 0xFF, type & 0xFF]);
  builder.add(content);

  if (crcEnabled) {
    final soFar = builder.toBytes();
    final crc = crc16(soFar.sublist(2));
    builder.add([(crc >> 8) & 0xFF, crc & 0xFF]);
  } else {
    builder.add([0x00, 0x00]);
  }
  builder.add([0x4D, 0x49]);
  return builder.toBytes();
}

ProtocolFrame parseFrame(Uint8List raw) {
  if (raw.length < 10) {
    throw const FormatException('quadro curto');
  }
  if (raw[0] != 0x41 || raw[1] != 0x48) {
    throw const FormatException('início inválido');
  }

  final control = (raw[2] << 8) | raw[3];
  final crcEnabled = (control & 0x8000) != 0;
  final dataLength = control & 0x7FFF;
  if (dataLength < 2) {
    throw const FormatException('tamanho inválido');
  }

  final contentLength = dataLength - 2;
  final size = 8 + dataLength;
  if (raw.length < size) {
    throw const FormatException('quadro incompleto');
  }

  final type = (raw[4] << 8) | raw[5];
  final content = Uint8List.fromList(raw.sublist(6, 6 + contentLength));
  final crcOffset = 6 + contentLength;
  final crcField = (raw[crcOffset] << 8) | raw[crcOffset + 1];

  // Alguns firmwares marcam CRC ligado e mandam 0x0000. Isso é aceito.
  if (crcEnabled && crcField != 0) {
    final actual = crc16(raw.sublist(2, crcOffset));
    if (actual != crcField) {
      throw const FormatException('CRC inválido');
    }
  }

  final end = crcOffset + 2;
  if (raw[end] != 0x4D || raw[end + 1] != 0x49) {
    throw const FormatException('fim inválido');
  }

  return ProtocolFrame(type: type, content: content);
}

class FrameParser {
  final List<int> _buffer = [];

  void add(List<int> data) => _buffer.addAll(data);

  void clear() => _buffer.clear();

  ProtocolFrame? next() {
    while (true) {
      final start = _findStart();
      if (start < 0) {
        if (_buffer.isNotEmpty && _buffer.last == 0x41) {
          _buffer
            ..clear()
            ..add(0x41);
        } else {
          _buffer.clear();
        }
        return null;
      }
      if (start > 0) {
        _buffer.removeRange(0, start);
      }
      if (_buffer.length < 10) {
        return null;
      }

      final dataLength = ((_buffer[2] << 8) | _buffer[3]) & 0x7FFF;
      if (dataLength < 2 || dataLength > 8192) {
        _buffer.removeAt(0);
        continue;
      }

      final size = 8 + dataLength;
      if (_buffer.length < size) {
        return null;
      }

      final raw = Uint8List.fromList(_buffer.sublist(0, size));
      try {
        final frame = parseFrame(raw);
        _buffer.removeRange(0, size);
        return frame;
      } on FormatException {
        _buffer.removeAt(0);
      }
    }
  }

  int _findStart() {
    for (var i = 0; i < _buffer.length - 1; i++) {
      if (_buffer[i] == 0x41 && _buffer[i + 1] == 0x48) {
        return i;
      }
    }
    return -1;
  }
}

Uint8List encodeNumberWrite(List<RegisterValue> registers) {
  if (registers.isEmpty || registers.length > 16) {
    throw ArgumentError('um lote aceita de 1 a 16 registradores');
  }
  final builder = BytesBuilder(copy: false);
  builder.addByte(0x80 | (registers.length - 1));
  for (final register in registers) {
    _addU16(builder, register.id);
    _addU32(builder, register.value);
  }
  return builder.toBytes();
}

Uint8List encodeNumberRead(List<int> ids) {
  if (ids.isEmpty || ids.length > 16) {
    throw ArgumentError('um lote aceita de 1 a 16 registradores');
  }
  final builder = BytesBuilder(copy: false);
  builder.addByte(0xC0 | (ids.length - 1));
  for (final id in ids) {
    _addU16(builder, id);
  }
  return builder.toBytes();
}

Uint8List encodeTextWrite(int id, List<int> bytes) {
  final builder = BytesBuilder(copy: false);
  builder.addByte(0xD0);
  _addU16(builder, id);
  _addU16(builder, bytes.length);
  builder.add(bytes);
  return builder.toBytes();
}

Uint8List encodeTextRead(int id, int length) {
  final builder = BytesBuilder(copy: false);
  builder.addByte(0xE0);
  _addU16(builder, id);
  _addU16(builder, length);
  return builder.toBytes();
}

int? parseNumberRead(Uint8List content, int id) {
  if (content.isEmpty) {
    return null;
  }
  final function = (content[0] & 0x70) >> 4;
  if (function != 0) {
    return null;
  }
  final count = (content[0] & 0x0F) + 1;
  if (content.length < 1 + count * 6) {
    return null;
  }
  for (var i = 0; i < count; i++) {
    final offset = 1 + i * 6;
    final register = (content[offset] << 8) | content[offset + 1];
    final value = (content[offset + 2] << 24) |
        (content[offset + 3] << 16) |
        (content[offset + 4] << 8) |
        content[offset + 5];
    if (register == id) {
      return value;
    }
  }
  return null;
}

String? parseTextRead(Uint8List content, int id) {
  if (content.length < 5) {
    return null;
  }
  final function = (content[0] & 0x70) >> 4;
  if (function != 3) {
    return null;
  }
  final register = (content[1] << 8) | content[2];
  if (register != id) {
    return null;
  }
  final length = (content[3] << 8) | content[4];
  if (content.length < 5 + length) {
    return null;
  }
  return decodeScreenText(content.sublist(5, 5 + length));
}

int readU32(Uint8List bytes) {
  if (bytes.length < 4) {
    return 0;
  }
  return (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
}

void _addU16(BytesBuilder builder, int value) {
  builder.add([(value >> 8) & 0xFF, value & 0xFF]);
}

void _addU32(BytesBuilder builder, int value) {
  final masked = value & 0xFFFFFFFF;
  builder.add([
    (masked >> 24) & 0xFF,
    (masked >> 16) & 0xFF,
    (masked >> 8) & 0xFF,
    masked & 0xFF,
  ]);
}
