import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/metrics/host_power.dart';

void main() {
  test('reconhece a tampa fechada e aberta', () {
    expect(parseLidClosed('state:      closed\n'), isTrue);
    expect(parseLidClosed('state:      open\n'), isFalse);
  });

  test('lê o tempo ocioso do IdleMonitor', () {
    expect(parseIdleMs('(uint64 15320,)'), 15320);
    expect(parseIdleMs(''), 0);
  });

  test('reconhece o perfil de economia de energia', () {
    expect(parsePowerSaverProfile("(<'power-saver'>,)"), isTrue);
    expect(parsePowerSaverProfile('low-power\n'), isTrue);
    expect(parsePowerSaverProfile("(<'balanced'>,)"), isFalse);
  });

  test('marca inatividade quando o protetor de tela está ativo', () {
    expect(
      linuxIdleDimmed(
        idleMs: 0,
        backlight: 80,
        activeBacklight: 80,
        screensaverActive: true,
        idleDimEnabled: false,
        idleDelaySeconds: 0,
      ),
      isTrue,
    );
  });

  test('marca inatividade quando o brilho cai depois do tempo ocioso', () {
    expect(
      linuxIdleDimmed(
        idleMs: 20000,
        backlight: 30,
        activeBacklight: 80,
        screensaverActive: false,
        idleDimEnabled: false,
        idleDelaySeconds: 0,
      ),
      isTrue,
    );
  });

  test('marca inatividade pelo atraso de idle do GNOME', () {
    expect(
      linuxIdleDimmed(
        idleMs: 300000,
        backlight: 80,
        activeBacklight: 80,
        screensaverActive: false,
        idleDimEnabled: true,
        idleDelaySeconds: 300,
      ),
      isTrue,
    );
  });

  test('mantém o uso normal enquanto o notebook está ativo', () {
    expect(
      linuxIdleDimmed(
        idleMs: 2000,
        backlight: 80,
        activeBacklight: 80,
        screensaverActive: false,
        idleDimEnabled: true,
        idleDelaySeconds: 300,
      ),
      isFalse,
    );
  });
}
