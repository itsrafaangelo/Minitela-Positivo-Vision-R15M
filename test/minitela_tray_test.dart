import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/protocol/registers.dart';
import 'package:minitela/src/tray/minitela_tray.dart';

void main() {
  test('o menu da bandeja lista as páginas e o botão Fechar', () {
    final labels = [
      for (final entry in trayMenuEntries())
        if (!entry.separator) entry.label,
    ];

    expect(labels, [
      'Abrir',
      'Sistema',
      'Notas',
      'Monitor',
      'Clima',
      'GIF 1',
      'GIF 2',
      'GIF 3',
      'Fechar',
    ]);
    expect(
      trayMenuEntries().firstWhere((entry) => entry.key == 'page-$pageClimate').label,
      'Clima',
    );
    expect(
      trayMenuEntries().firstWhere((entry) => entry.key == 'quit').label,
      'Fechar',
    );
  });

  test('a bandeja usa o ícone do app', () {
    expect(trayIconAsset, 'assets/tray/minitela.png');
  });
}
