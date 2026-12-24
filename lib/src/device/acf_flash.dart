import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../format.dart';
import '../protocol/frame.dart';
import '../serial/serial_port.dart';

/// Tamanho do Texture.acf de fábrica.
const factoryAcfSize = 851976;

/// Tamanho gravado na região de textura.
///
/// O pedido de download já apaga os setores desse intervalo antes de gravar.
/// Um arquivo menor que uma gravação anterior deixa o excedente antigo na
/// flash, então o preenchimento cobre o maior ACF já enviado (884744).
const texturePadSize = 884744;

const textureFlashAddress = 0x08100000;
const maxAcfBytes = 6436 * 1024;

Uint8List padAcf(List<int> data, {int size = factoryAcfSize}) {
  if (data.length >= size) {
    return Uint8List.fromList(data);
  }
  final padded = Uint8List(size);
  padded.setAll(0, data);
  return padded;
}

String acfFileId(List<int> data) => md5.convert(data).toString();

class DownloadStatus {
  const DownloadStatus({
    required this.status,
    required this.fileId,
    required this.offset,
  });

  final int status;
  final String fileId;
  final int offset;
}

/// Grava o Texture.acf na flash da minitela pelo protocolo AHMI.
class AcfFlash {
  AcfFlash({SerialPort? port}) : _port = port ?? createSerialPort();

  final SerialPort _port;
  final FrameParser _parser = FrameParser();

  Future<void> writeTexture({
    required String port,
    required List<int> data,
    void Function(int percent)? onProgress,
  }) async {
    if (data.length > maxAcfBytes) {
      throw AppException('O arquivo ACF é grande demais para a flash.');
    }
    final payload = padAcf(data, size: texturePadSize);
    final fileId = acfFileId(payload);
    _open(port);
    try {
      await _handshake();
      final status = await downloadStatus();
      var offset = 0;
      if (status.status == 0x10 || status.status == 0x11) {
        offset = status.fileId == fileId ? status.offset : 0;
      } else if (status.status == 0x20) {
        if (status.fileId == fileId) {
          onProgress?.call(100);
          return;
        }
        final switched = await _transact(
          cmdSwitchState,
          const [0x10],
          expect: cmdSwitchStateResponse,
          timeout: const Duration(seconds: 5),
        );
        if (readU32(switched.content) != 0) {
          throw AppException('A tela recusou entrar no modo de gravação.');
        }
      } else {
        throw AppException(
          'Estado de gravação inesperado: 0x${status.status.toRadixString(16)}.',
        );
      }

      final request = BytesBuilder(copy: false)
        ..add(_u32(textureFlashAddress))
        ..add(_u32(payload.length))
        ..add(_hexBytes(fileId));
      var response = await _transact(
        cmdRequestDownload,
        request.toBytes(),
        expect: cmdRequestDownloadResponse,
        timeout: const Duration(seconds: 60),
        retries: 1,
      );
      var maxPage = readU32(response.content);
      var code = readU32(response.content.sublist(4));
      if (code == 0xFFFFFFFF) {
        final ready = await _waitCode(
          cmdRequestDownloadResponse,
          const Duration(seconds: 60),
        );
        maxPage = readU32(ready);
        code = readU32(ready.sublist(4));
      }
      if (code != 0) {
        throw AppException('A tela recusou o início da gravação.');
      }
      if (maxPage <= 0) {
        maxPage = 1024;
      }

      while (offset < payload.length) {
        final end = offset + maxPage < payload.length
            ? offset + maxPage
            : payload.length;
        final chunk = payload.sublist(offset, end);
        final packet = BytesBuilder(copy: false)
          ..add(_u32(offset))
          ..add(chunk);
        var written = false;
        for (var attempt = 0; attempt < 5 && !written; attempt++) {
          final page = await _transact(
            cmdDownloadData,
            packet.toBytes(),
            expect: cmdDownloadDataResponse,
            timeout: const Duration(seconds: 5),
            retries: 5,
          );
          var pageCode = readU32(page.content);
          if (pageCode == 0xFFFFFFFF) {
            final ready = await _waitCode(
              cmdDownloadDataResponse,
              const Duration(seconds: 60),
            );
            pageCode = readU32(ready);
          }
          written = pageCode == 0;
        }
        if (!written) {
          throw AppException('Falha ao gravar o bloco em $offset.');
        }
        offset = end;
        onProgress?.call((100 * offset / payload.length).floor());
      }

      try {
        await _transact(
          cmdDownloadComplete,
          const [],
          expect: cmdDownloadCompleteResponse,
          timeout: const Duration(seconds: 5),
          retries: 1,
        );
      } on TimeoutException {
        // O firmware reinicia o USB ao terminar; a confirmação pode se perder.
      }
    } finally {
      _port.close();
    }
  }

  Future<DownloadStatus> readStatus(String port) async {
    _open(port);
    try {
      await _handshake();
      return await downloadStatus();
    } finally {
      _port.close();
    }
  }

  Future<DownloadStatus> downloadStatus() async {
    final response = await _transact(
      cmdDownloadStatus,
      const [],
      expect: cmdDownloadStatusResponse,
      timeout: const Duration(seconds: 2),
      retries: 5,
    );
    final content = response.content;
    if (content.length < 21) {
      throw AppException('A tela devolveu um status de gravação incompleto.');
    }
    return DownloadStatus(
      status: content[0],
      fileId: content
          .sublist(1, 17)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
          .join(),
      offset: readU32(content.sublist(17, 21)),
    );
  }

  void _open(String port) {
    if (_port.isOpen) {
      _port.close();
    }
    _parser.clear();
    _port.open(port);
  }

  Future<int> _handshake() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final response = await _transact(
      cmdHandshake,
      const [],
      expect: cmdHandshakeResponse,
      timeout: const Duration(seconds: 2),
      retries: 4,
    );
    return readU32(response.content);
  }

  Future<Uint8List> _waitCode(int expect, Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final chunk = _port.readAvailable(2048);
      if (chunk.isNotEmpty) {
        _parser.add(chunk);
      }
      ProtocolFrame? frame;
      while ((frame = _parser.next()) != null) {
        if (frame!.type == expect) {
          return frame.content;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw TimeoutException('A tela não concluiu a gravação.');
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
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final deadline = DateTime.now().add(timeout);
      while (DateTime.now().isBefore(deadline)) {
        final chunk = _port.readAvailable(2048);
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

List<int> _u32(int value) {
  final masked = value & 0xFFFFFFFF;
  return [
    (masked >> 24) & 0xFF,
    (masked >> 16) & 0xFF,
    (masked >> 8) & 0xFF,
    masked & 0xFF,
  ];
}

List<int> _hexBytes(String hex) {
  final bytes = <int>[];
  for (var i = 0; i < hex.length; i += 2) {
    bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
  }
  return bytes;
}
