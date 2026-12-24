import '../metrics/host_power.dart';

/// Brilho da minitela no modo de economia.
const powerSaveBrightness = 20;

/// Percentual de bateria que dispara a economia.
const lowBatteryPercent = 20;

/// Motivo do ajuste automático de brilho.
enum PowerSaveReason {
  none,
  battery,
  idle,
  lid,
}

/// Brilho efetivo e o motivo do ajuste.
class BrightnessPlan {
  const BrightnessPlan({
    required this.level,
    required this.reason,
  });

  final int level;
  final PowerSaveReason reason;

  String? get label => switch (reason) {
        PowerSaveReason.none => null,
        PowerSaveReason.battery => 'Economia de energia: brilho em 20%.',
        PowerSaveReason.idle => 'Inatividade: economia de energia.',
        PowerSaveReason.lid => 'Tampa fechada: tela desligada.',
      };
}

/// Calcula o brilho da minitela a partir da escolha do usuário e do notebook.
BrightnessPlan planBrightness({
  required int userBrightness,
  required HostPowerSnapshot host,
}) {
  final user = userBrightness.clamp(0, 100);
  if (user == 0) {
    return const BrightnessPlan(level: 0, reason: PowerSaveReason.none);
  }
  if (host.lidClosed) {
    return const BrightnessPlan(level: 0, reason: PowerSaveReason.lid);
  }
  if (host.idleDimmed) {
    return BrightnessPlan(
      level: _capped(user),
      reason: PowerSaveReason.idle,
    );
  }
  final lowBattery = host.onBattery && host.batteryPercent <= lowBatteryPercent;
  if (lowBattery || host.powerSaver) {
    return BrightnessPlan(
      level: _capped(user),
      reason: PowerSaveReason.battery,
    );
  }
  return BrightnessPlan(level: user, reason: PowerSaveReason.none);
}

int _capped(int user) {
  return user < powerSaveBrightness ? user : powerSaveBrightness;
}
