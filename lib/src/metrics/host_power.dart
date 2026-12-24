import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Estado de energia do notebook usado para a minitela.
class HostPowerSnapshot {
  const HostPowerSnapshot({
    this.batteryPercent = 100,
    this.onBattery = false,
    this.powerSaver = false,
    this.idleDimmed = false,
    this.lidClosed = false,
  });

  final int batteryPercent;
  final bool onBattery;
  final bool powerSaver;
  final bool idleDimmed;
  final bool lidClosed;
}

/// Lê bateria, economia de energia, inatividade e tampa.
class HostPowerMonitor {
  HostPowerMonitor();

  int? _activeBacklight;
  _WindowsPowerWatch? _windows;

  Future<HostPowerSnapshot> collect() async {
    if (Platform.isWindows) {
      _windows ??= _WindowsPowerWatch()..start();
      return _windows!.snapshot();
    }
    if (Platform.isLinux) {
      return _linuxSnapshot();
    }
    return const HostPowerSnapshot();
  }

  void dispose() {
    _windows?.dispose();
    _windows = null;
  }

  Future<HostPowerSnapshot> _linuxSnapshot() async {
    final battery = _linuxBattery();
    final idleMs = await _linuxIdleMs();
    final backlight = _linuxBacklight();
    final screensaver = await _linuxScreensaverActive();
    final idleDim = await _linuxIdleDimEnabled();
    final idleDelay = await _linuxIdleDelaySeconds();
    final idle = idleMs >= 15000;
    if (!idle && backlight != null) {
      _activeBacklight = backlight;
    }
    final dimmed = linuxIdleDimmed(
      idleMs: idleMs,
      backlight: backlight,
      activeBacklight: _activeBacklight,
      screensaverActive: screensaver,
      idleDimEnabled: idleDim,
      idleDelaySeconds: idleDelay,
    );
    return HostPowerSnapshot(
      batteryPercent: battery.$1,
      onBattery: battery.$2,
      powerSaver: await _linuxPowerSaver(),
      idleDimmed: dimmed,
      lidClosed: linuxLidClosed(),
    );
  }
}

/// Interpreta `/proc/acpi/button/lid/*/state`.
bool parseLidClosed(String state) {
  return state.toLowerCase().contains('closed');
}

/// Lê o tempo ocioso em milissegundos na resposta do IdleMonitor.
int parseIdleMs(String stdout) {
  final match = RegExp(r'uint64\s+(\d+)').firstMatch(stdout);
  if (match == null) {
    return 0;
  }
  return int.tryParse(match.group(1)!) ?? 0;
}

/// Lê o perfil ativo do Power Profiles.
bool parsePowerSaverProfile(String stdout) {
  final value = stdout.toLowerCase();
  return value.contains('power-saver') || value.contains('low-power');
}

/// Diz se o notebook reduziu o brilho por inatividade.
bool linuxIdleDimmed({
  required int idleMs,
  required int? backlight,
  required int? activeBacklight,
  required bool screensaverActive,
  required bool idleDimEnabled,
  required int idleDelaySeconds,
}) {
  if (screensaverActive) {
    return true;
  }
  if (idleDimEnabled &&
      idleDelaySeconds > 0 &&
      idleMs >= idleDelaySeconds * 1000) {
    return true;
  }
  if (idleMs < 15000 || backlight == null || activeBacklight == null) {
    return false;
  }
  if (activeBacklight <= 0) {
    return false;
  }
  return backlight < (activeBacklight * 0.9);
}

bool linuxLidClosed({String lidDir = '/proc/acpi/button/lid'}) {
  final directory = Directory(lidDir);
  if (!directory.existsSync()) {
    return false;
  }
  for (final entry in directory.listSync()) {
    final state = _readTrim('${entry.path}/state');
    if (parseLidClosed(state)) {
      return true;
    }
  }
  return false;
}

(int, bool) _linuxBattery() {
  final base = Directory('/sys/class/power_supply');
  if (!base.existsSync()) {
    return (100, false);
  }
  var onBattery = true;
  for (final entry in base.listSync()) {
    final name = entry.path.split('/').last;
    if (name.startsWith('AC') || name.startsWith('ADP')) {
      final online = _readTrim('${entry.path}/online');
      if (online == '1') {
        onBattery = false;
      }
    }
  }
  for (final entry in base.listSync()) {
    final name = entry.path.split('/').last;
    if (!name.startsWith('BAT')) {
      continue;
    }
    final capacity = int.tryParse(_readTrim('${entry.path}/capacity')) ?? 100;
    final status = _readTrim('${entry.path}/status').toLowerCase();
    if (status == 'charging' || status == 'full') {
      onBattery = false;
    }
    return (capacity.clamp(0, 100), onBattery);
  }
  return (100, false);
}

int? _linuxBacklight() {
  final base = Directory('/sys/class/backlight');
  if (!base.existsSync()) {
    return null;
  }
  for (final entry in base.listSync()) {
    final current = int.tryParse(_readTrim('${entry.path}/brightness'));
    final max = int.tryParse(_readTrim('${entry.path}/max_brightness'));
    if (current == null || max == null || max <= 0) {
      continue;
    }
    return ((current * 100) / max).round().clamp(0, 100);
  }
  return null;
}

Future<int> _linuxIdleMs() async {
  try {
    final result = await Process.run('gdbus', [
      'call',
      '--session',
      '--dest',
      'org.gnome.Mutter.IdleMonitor',
      '--object-path',
      '/org/gnome/Mutter/IdleMonitor/Core',
      '--method',
      'org.gnome.Mutter.IdleMonitor.GetIdletime',
    ]);
    if (result.exitCode == 0) {
      return parseIdleMs('${result.stdout}');
    }
  } catch (_) {}
  return 0;
}

Future<bool> _linuxScreensaverActive() async {
  try {
    final result = await Process.run('gdbus', [
      'call',
      '--session',
      '--dest',
      'org.gnome.ScreenSaver',
      '--object-path',
      '/org/gnome/ScreenSaver',
      '--method',
      'org.gnome.ScreenSaver.GetActive',
    ]);
    if (result.exitCode == 0) {
      return '${result.stdout}'.toLowerCase().contains('true');
    }
  } catch (_) {}
  return false;
}

Future<bool> _linuxIdleDimEnabled() async {
  final value = await _gsettings(
    'org.gnome.settings-daemon.plugins.power',
    'idle-dim',
  );
  return value == 'true';
}

Future<int> _linuxIdleDelaySeconds() async {
  final value = await _gsettings('org.gnome.desktop.session', 'idle-delay');
  final match = RegExp(r'(\d+)').firstMatch(value);
  if (match == null) {
    return 0;
  }
  return int.tryParse(match.group(1)!) ?? 0;
}

Future<bool> _linuxPowerSaver() async {
  try {
    final result = await Process.run('powerprofilesctl', ['get']);
    if (result.exitCode == 0 && parsePowerSaverProfile('${result.stdout}')) {
      return true;
    }
  } catch (_) {}
  try {
    final result = await Process.run('gdbus', [
      'call',
      '--system',
      '--dest',
      'net.hadess.PowerProfiles',
      '--object-path',
      '/net/hadess/PowerProfiles',
      '--method',
      'org.freedesktop.DBus.Properties.Get',
      'net.hadess.PowerProfiles',
      'ActiveProfile',
    ]);
    if (result.exitCode == 0 && parsePowerSaverProfile('${result.stdout}')) {
      return true;
    }
  } catch (_) {}
  final platform = _readTrim('/sys/firmware/acpi/platform_profile');
  if (parsePowerSaverProfile(platform)) {
    return true;
  }
  final governor = _readTrim(
    '/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference',
  );
  return governor == 'power';
}

Future<String> _gsettings(String schema, String key) async {
  try {
    final result = await Process.run('gsettings', ['get', schema, key]);
    if (result.exitCode == 0) {
      return '${result.stdout}'.trim();
    }
  } catch (_) {}
  return '';
}

String _readTrim(String path) {
  try {
    final file = File(path);
    if (!file.existsSync()) {
      return '';
    }
    return file.readAsStringSync().trim();
  } catch (_) {
    return '';
  }
}

class _WindowsPowerWatch {
  _WindowsPowerWatch() {
    final kernel = ffi.DynamicLibrary.open('kernel32.dll');
    final user32 = ffi.DynamicLibrary.open('user32.dll');
    final powrprof = ffi.DynamicLibrary.open('powrprof.dll');
    _getSystemPowerStatus =
        kernel.lookupFunction<_PowerStatusC, _PowerStatusDart>(
      'GetSystemPowerStatus',
    );
    _getTickCount = kernel.lookupFunction<_TickC, _TickDart>('GetTickCount');
    _getLastInputInfo =
        user32.lookupFunction<_LastInputC, _LastInputDart>('GetLastInputInfo');
    _registerPowerSetting =
        user32.lookupFunction<_RegisterPowerC, _RegisterPowerDart>(
      'RegisterPowerSettingNotification',
    );
    _unregisterPowerSetting =
        user32.lookupFunction<_UnregisterPowerC, _UnregisterPowerDart>(
      'UnregisterPowerSettingNotification',
    );
    _powerGetEffectiveMode = _lookupEffectiveMode(powrprof);
  }

  static const _deviceNotifyCallback = 2;
  static const _displayDimmed = 2;
  static const _displayOff = 0;

  late final _PowerStatusDart _getSystemPowerStatus;
  late final _TickDart _getTickCount;
  late final _LastInputDart _getLastInputInfo;
  late final _RegisterPowerDart _registerPowerSetting;
  late final _UnregisterPowerDart _unregisterPowerSetting;
  late final _EffectiveModeDart? _powerGetEffectiveMode;

  ffi.NativeCallable<_PowerCallbackC>? _callback;
  int? _lidNotify;
  int? _displayNotify;
  bool lidClosed = false;
  int displayState = 1;

  void start() {
    if (_callback != null) {
      return;
    }
    _callback = ffi.NativeCallable<_PowerCallbackC>.listener(_onPowerSetting);
    _lidNotify = _subscribe(_guidLidSwitch, _callback!.nativeFunction);
    _displayNotify = _subscribe(_guidDisplayState, _callback!.nativeFunction);
  }

  HostPowerSnapshot snapshot() {
    final status = calloc<_SystemPowerStatus>();
    try {
      var percent = 100;
      var onBattery = false;
      var powerSaver = false;
      if (_getSystemPowerStatus(status) != 0) {
        final battery = status.ref.batteryLifePercent;
        percent = battery == 255 ? 100 : battery.clamp(0, 100);
        onBattery = status.ref.acLineStatus == 0;
        powerSaver = status.ref.systemStatusFlag == 1;
      }
      final effective = _powerGetEffectiveMode;
      if (effective != null) {
        final mode = calloc<ffi.Int32>();
        try {
          if (effective(mode) == 0 && mode.value == 2) {
            powerSaver = true;
          }
        } finally {
          calloc.free(mode);
        }
      }
      return HostPowerSnapshot(
        batteryPercent: percent,
        onBattery: onBattery,
        powerSaver: powerSaver,
        idleDimmed: _windowsIdleDimmed(),
        lidClosed: lidClosed,
      );
    } finally {
      calloc.free(status);
    }
  }

  void dispose() {
    final lid = _lidNotify;
    final display = _displayNotify;
    if (lid != null) {
      _unregisterPowerSetting(lid);
    }
    if (display != null) {
      _unregisterPowerSetting(display);
    }
    _lidNotify = null;
    _displayNotify = null;
    _callback?.close();
    _callback = null;
  }

  bool _windowsIdleDimmed() {
    if (displayState == _displayDimmed || displayState == _displayOff) {
      return true;
    }
    final info = calloc<_LastInputInfo>();
    try {
      info.ref.cbSize = ffi.sizeOf<_LastInputInfo>();
      if (_getLastInputInfo(info) == 0) {
        return false;
      }
      final idleMs = (_getTickCount() - info.ref.dwTime) & 0xFFFFFFFF;
      return idleMs >= 300000;
    } finally {
      calloc.free(info);
    }
  }

  int? _subscribe(ffi.Pointer<ffi.Uint8> guid,
      ffi.Pointer<ffi.NativeFunction<_PowerCallbackC>> callback) {
    final params = calloc<_SubscribeParams>();
    try {
      params.ref.callback = callback;
      params.ref.context = ffi.nullptr;
      final handle = _registerPowerSetting(
        params.cast(),
        guid,
        _deviceNotifyCallback,
      );
      if (handle == 0) {
        return null;
      }
      return handle;
    } finally {
      calloc.free(params);
    }
  }

  void _onPowerSetting(
      ffi.Pointer<ffi.Void> context, int type, ffi.Pointer<ffi.Void> setting) {
    if (setting == ffi.nullptr) {
      return;
    }
    final broadcast = setting.cast<_PowerBroadcastSetting>();
    final data = broadcast.ref.data;
    if (_guidArrayEquals(broadcast.ref.powerSetting, _guidLidSwitch)) {
      lidClosed = data == 0;
    } else if (_guidArrayEquals(
      broadcast.ref.powerSetting,
      _guidDisplayState,
    )) {
      displayState = data;
    }
  }
}

_EffectiveModeDart? _lookupEffectiveMode(ffi.DynamicLibrary powrprof) {
  try {
    return powrprof.lookupFunction<_EffectiveModeC, _EffectiveModeDart>(
      'PowerGetEffectiveMode',
    );
  } catch (_) {
    return null;
  }
}

final ffi.Pointer<ffi.Uint8> _guidLidSwitch = _guid(
  0xBA3E0F4D,
  0xB817,
  0x4094,
  [0xA2, 0xD1, 0xD5, 0x63, 0x79, 0xE6, 0xA0, 0xF3],
);

final ffi.Pointer<ffi.Uint8> _guidDisplayState = _guid(
  0x6FE69556,
  0x704A,
  0x47A0,
  [0x8F, 0x24, 0xC2, 0x8D, 0x93, 0x6F, 0xDA, 0x47],
);

ffi.Pointer<ffi.Uint8> _guid(
  int data1,
  int data2,
  int data3,
  List<int> data4,
) {
  final bytes = calloc<ffi.Uint8>(16);
  final view = bytes.cast<ffi.Uint32>();
  view[0] = data1;
  bytes.cast<ffi.Uint16>()[2] = data2;
  bytes.cast<ffi.Uint16>()[3] = data3;
  for (var i = 0; i < 8; i++) {
    bytes[8 + i] = data4[i];
  }
  return bytes;
}

bool _guidArrayEquals(
  ffi.Array<ffi.Uint8> left,
  ffi.Pointer<ffi.Uint8> right,
) {
  for (var i = 0; i < 16; i++) {
    if (left[i] != right[i]) {
      return false;
    }
  }
  return true;
}

final class _SystemPowerStatus extends ffi.Struct {
  @ffi.Uint8()
  external int acLineStatus;

  @ffi.Uint8()
  external int batteryFlag;

  @ffi.Uint8()
  external int batteryLifePercent;

  @ffi.Uint8()
  external int systemStatusFlag;

  @ffi.Uint32()
  external int batteryLifeTime;

  @ffi.Uint32()
  external int batteryFullLifeTime;
}

final class _LastInputInfo extends ffi.Struct {
  @ffi.Uint32()
  external int cbSize;

  @ffi.Uint32()
  external int dwTime;
}

final class _SubscribeParams extends ffi.Struct {
  external ffi.Pointer<ffi.NativeFunction<_PowerCallbackC>> callback;

  external ffi.Pointer<ffi.Void> context;
}

final class _PowerBroadcastSetting extends ffi.Struct {
  @ffi.Array(16)
  external ffi.Array<ffi.Uint8> powerSetting;

  @ffi.Uint32()
  external int dataLength;

  @ffi.Uint8()
  external int data;
}

typedef _PowerStatusC = ffi.Int32 Function(
    ffi.Pointer<_SystemPowerStatus> status);
typedef _PowerStatusDart = int Function(ffi.Pointer<_SystemPowerStatus> status);
typedef _TickC = ffi.Uint32 Function();
typedef _TickDart = int Function();
typedef _LastInputC = ffi.Int32 Function(ffi.Pointer<_LastInputInfo> info);
typedef _LastInputDart = int Function(ffi.Pointer<_LastInputInfo> info);
typedef _RegisterPowerC = ffi.IntPtr Function(
  ffi.Pointer<ffi.Void> recipient,
  ffi.Pointer<ffi.Uint8> guid,
  ffi.Uint32 flags,
);
typedef _RegisterPowerDart = int Function(
  ffi.Pointer<ffi.Void> recipient,
  ffi.Pointer<ffi.Uint8> guid,
  int flags,
);
typedef _UnregisterPowerC = ffi.Int32 Function(ffi.IntPtr handle);
typedef _UnregisterPowerDart = int Function(int handle);
typedef _EffectiveModeC = ffi.Uint32 Function(ffi.Pointer<ffi.Int32> mode);
typedef _EffectiveModeDart = int Function(ffi.Pointer<ffi.Int32> mode);
typedef _PowerCallbackC = ffi.Void Function(
  ffi.Pointer<ffi.Void> context,
  ffi.Uint32 type,
  ffi.Pointer<ffi.Void> setting,
);
