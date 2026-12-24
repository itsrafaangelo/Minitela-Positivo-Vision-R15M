import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/device/brightness_policy.dart';
import 'package:minitela/src/metrics/host_power.dart';

void main() {
  test('mantém o brilho escolhido com o notebook em uso normal', () {
    final plan = planBrightness(
      userBrightness: 80,
      host: const HostPowerSnapshot(batteryPercent: 77, onBattery: true),
    );
    expect(plan.level, 80);
    expect(plan.reason, PowerSaveReason.none);
    expect(plan.label, isNull);
  });

  test('baixa o brilho para 20% com bateria em 20%', () {
    final plan = planBrightness(
      userBrightness: 80,
      host: const HostPowerSnapshot(batteryPercent: 20, onBattery: true),
    );
    expect(plan.level, 20);
    expect(plan.reason, PowerSaveReason.battery);
  });

  test('baixa o brilho para 20% no modo de economia de energia', () {
    final plan = planBrightness(
      userBrightness: 90,
      host: const HostPowerSnapshot(
        batteryPercent: 80,
        onBattery: false,
        powerSaver: true,
      ),
    );
    expect(plan.level, 20);
    expect(plan.reason, PowerSaveReason.battery);
  });

  test('não sobe um brilho que o usuário já deixou abaixo de 20%', () {
    final plan = planBrightness(
      userBrightness: 10,
      host: const HostPowerSnapshot(batteryPercent: 15, onBattery: true),
    );
    expect(plan.level, 10);
  });

  test('não aplica a economia de bateria enquanto carrega', () {
    final plan = planBrightness(
      userBrightness: 80,
      host: const HostPowerSnapshot(batteryPercent: 12, onBattery: false),
    );
    expect(plan.level, 80);
    expect(plan.reason, PowerSaveReason.none);
  });

  test('entra em economia quando o notebook reduz o brilho por inatividade',
      () {
    final plan = planBrightness(
      userBrightness: 80,
      host: const HostPowerSnapshot(idleDimmed: true),
    );
    expect(plan.level, 20);
    expect(plan.reason, PowerSaveReason.idle);
  });

  test('desliga a minitela com a tampa fechada', () {
    final plan = planBrightness(
      userBrightness: 80,
      host: const HostPowerSnapshot(lidClosed: true, idleDimmed: true),
    );
    expect(plan.level, 0);
    expect(plan.reason, PowerSaveReason.lid);
  });

  test('respeita o desligar manual mesmo com a tampa aberta', () {
    final plan = planBrightness(
      userBrightness: 0,
      host: const HostPowerSnapshot(),
    );
    expect(plan.level, 0);
    expect(plan.reason, PowerSaveReason.none);
  });
}
