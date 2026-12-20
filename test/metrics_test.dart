import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/metrics/system_metrics.dart';
import 'package:minitela/src/protocol/registers.dart';

void main() {
  test('lê os aparelhos Bluetooth conectados', () {
    const output = '''
Device B0:8B:A8:5D:C4:A9 Echo Dot-0UN
Device 30:8A:F7:08:2A:89 HUAWEI FreeBuds 6i
''';
    expect(
      parseBluetoothConnected(output),
      'Echo Dot-0UN, HUAWEI FreeBuds 6i',
    );
  });

  test('devolve vazio quando nenhum Bluetooth está conectado', () {
    expect(parseBluetoothConnected(''), isEmpty);
    expect(
        parseBluetoothConnected('No default controller available\n'), isEmpty);
  });

  test('lê o SSID ativo no nmcli em inglês e em português', () {
    expect(
      parseNmcliWifi('yes:Morais Wireless:85\nno:Outra:40\n'),
      ('Morais Wireless', 85),
    );
    expect(
      parseNmcliWifi('sim:Morais Wireless:87:wlo1\nnão:Outra:40:wlo1\n'),
      ('Morais Wireless', 87),
    );
  });

  test('lê o SSID pelas saídas do iw', () {
    const link = '''
Connected to 3c:b2:33:e0:0d:20 (on wlo1)
	SSID: Morais Wireless
	freq: 5745.0
	signal: -31 dBm
''';
    expect(parseIwLink(link), ('Morais Wireless', 100));

    const listed = '''
phy#0
	Interface wlo1
		ssid Morais Wireless
		type managed
''';
    expect(parseIwDev(listed).$1, 'Morais Wireless');
  });

  test('formata a taxa de rede em tempo real', () {
    expect(networkRateLabel(0), '0 B/s');
    expect(networkRateLabel(800), '800 B/s');
    expect(networkRateLabel(240 * 1024), '240 KB/s');
    expect(networkRateLabel((1.2 * 1024 * 1024).round()), '1.2 MB/s');
  });
}
