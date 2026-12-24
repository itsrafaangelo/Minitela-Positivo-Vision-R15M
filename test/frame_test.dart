import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/format.dart';
import 'package:minitela/src/protocol/frame.dart';
import 'package:minitela/src/protocol/registers.dart';

void main() {
  test('CRC-16/ARC do texto padrão', () {
    expect(crc16('123456789'.codeUnits), 0xBB3D);
  });

  test('quadro de handshake sem conteúdo', () {
    expect(
      buildFrame(cmdHandshake, const []),
      [0x41, 0x48, 0x00, 0x02, 0x00, 0x80, 0x00, 0x00, 0x4D, 0x49],
    );
  });

  test('escrita de brilho no registrador 7', () {
    final frame = buildFrame(
      cmdSetRegister,
      encodeNumberWrite([const RegisterValue(regBrightness, 100)]),
    );
    expect(frame, [
      0x41,
      0x48,
      0x00,
      0x09,
      0x00,
      0x90,
      0x80,
      0x00,
      0x07,
      0x00,
      0x00,
      0x00,
      0x64,
      0x00,
      0x00,
      0x4D,
      0x49,
    ]);
  });

  test('parser aceita resposta com CRC zerado', () {
    final parser = FrameParser()
      ..add([
        0x00,
        0x41,
        0x48,
        0x80,
        0x06,
        0x00,
        0xC0,
        0x00,
        0x00,
        0x04,
        0x00,
        0x00,
        0x00,
        0x4D,
        0x49,
      ]);
    final frame = parser.next();
    expect(frame, isNotNull);
    expect(frame!.type, cmdHandshakeResponse);
    expect(readU32(frame.content), 1024);
  });

  test('escrita de texto no registrador 1090', () {
    final frame = buildFrame(
      cmdSetRegister,
      encodeTextWrite(regReminderContent, 'Oi'.codeUnits),
    );
    expect(frame.sublist(0, 6), [0x41, 0x48, 0x00, 0x09, 0x00, 0x90]);
    expect(frame.sublist(6, 13), [0xD0, 0x04, 0x42, 0x00, 0x02, 0x4F, 0x69]);
    expect(frame.sublist(frame.length - 2), [0x4D, 0x49]);
  });

  test('leitura de texto devolve o conteúdo UTF-8', () {
    final content = [
      0x30,
      0x04,
      0x42,
      0x00,
      0x02,
      0x4F,
      0x69,
    ];
    expect(
        parseTextRead(Uint8List.fromList(content), regReminderContent), 'Oi');
  });

  test('texto da minitela usa UTF-8 para cedilha, til e acento', () {
    expect(encodeScreenText('coração'),
        [0x63, 0x6F, 0x72, 0x61, 0xC3, 0xA7, 0xC3, 0xA3, 0x6F]);
    expect(decodeScreenText([0x70, 0xC3, 0xA3, 0x6F, 0x00, 0x00]), 'pão');
    final content = [
      0x30,
      0x04,
      0x42,
      0x00,
      0x04,
      0x70,
      0xC3,
      0xA3,
      0x6F,
    ];
    expect(
      parseTextRead(Uint8List.fromList(content), regReminderContent),
      'pão',
    );
  });

  test('data e hora vão em BCD', () {
    final time = DateTime(2026, 11, 21, 22, 30, 5);
    expect(encodeDate(time), 0x20261121);
    expect(encodeTime(time), 0x00223005);
  });
}
