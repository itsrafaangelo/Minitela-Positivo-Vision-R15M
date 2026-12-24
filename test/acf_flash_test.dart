import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/acf_flash.dart';

void main() {
  test('preenche o ACF até o tamanho de fábrica', () {
    final padded = padAcf(Uint8List.fromList([1, 2, 3]));
    expect(padded.length, factoryAcfSize);
    expect(padded[0], 1);
    expect(padded[1], 2);
    expect(padded[2], 3);
    expect(padded[3], 0);
    expect(padded.last, 0);
  });

  test('não reduz um ACF maior que o tamanho de fábrica', () {
    final source = Uint8List(factoryAcfSize + 4);
    source[0] = 9;
    final padded = padAcf(source);
    expect(padded.length, factoryAcfSize + 4);
    expect(padded[0], 9);
  });

  test('preenche até o maior ACF já gravado para limpar o resíduo', () {
    final padded = padAcf(Uint8List.fromList([1, 2, 3]), size: texturePadSize);
    expect(padded.length, texturePadSize);
    expect(padded.length, greaterThan(factoryAcfSize));
    expect(padded.last, 0);
  });

  test('o identificador do arquivo é o MD5 do conteúdo', () {
    expect(
      acfFileId(const [1, 2, 3]),
      '5289df737df57326fcdd22597afb1fac',
    );
  });
}
