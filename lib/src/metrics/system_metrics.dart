import 'dart:io';

class MachineSnapshot {
  const MachineSnapshot({
    required this.cpuPercent,
    required this.temperature,
    required this.ramUsedMb,
    required this.ramTotalMb,
    required this.ramPercent,
    required this.batteryPercent,
    required this.batteryStatus,
    required this.interfaceName,
    required this.ssid,
    required this.wifiQuality,
    required this.bluetoothName,
    required this.rxBytes,
    required this.txBytes,
    required this.gpuPercent,
    required this.gpuTemperature,
    required this.uptime,
    required this.now,
  });

  final double cpuPercent;
  final double temperature;
  final int ramUsedMb;
  final int ramTotalMb;
  final int ramPercent;
  final int batteryPercent;
  final String batteryStatus;
  final String interfaceName;
  final String ssid;
  final int wifiQuality;
  final String bluetoothName;
  final int rxBytes;
  final int txBytes;
  final int? gpuPercent;
  final double? gpuTemperature;
  final Duration uptime;
  final DateTime now;
}

class SystemMetrics {
  int? _previousIdle;
  int? _previousTotal;

  Future<MachineSnapshot> collect() async {
    final cpu = _cpu();
    final memory = _memory();
    final battery = _battery();
    final network = _network();
    final wifi = await _wifi(network.name);
    final bluetooth = await _bluetooth();
    final gpu = _gpu();
    return MachineSnapshot(
      cpuPercent: cpu,
      temperature: _temperature(),
      ramUsedMb: memory.$1,
      ramTotalMb: memory.$2,
      ramPercent: memory.$2 == 0 ? 0 : (100 * memory.$1 / memory.$2).round(),
      batteryPercent: battery.$1,
      batteryStatus: battery.$2,
      interfaceName: network.name,
      ssid: wifi.$1,
      wifiQuality: wifi.$2,
      bluetoothName: bluetooth,
      rxBytes: network.rx,
      txBytes: network.tx,
      gpuPercent: gpu.$1,
      gpuTemperature: gpu.$2,
      uptime: _uptime(),
      now: DateTime.now(),
    );
  }

  double _cpu() {
    final sample = _readCpu();
    final previousIdle = _previousIdle;
    final previousTotal = _previousTotal;
    _previousIdle = sample.$1;
    _previousTotal = sample.$2;
    if (previousIdle == null || previousTotal == null) {
      return 0;
    }
    final idle = sample.$1 - previousIdle;
    final total = sample.$2 - previousTotal;
    if (total <= 0) {
      return 0;
    }
    final usage = (total - idle) / total * 100;
    if (usage < 0) return 0;
    if (usage > 100) return 100;
    return usage;
  }

  (int, int) _readCpu() {
    try {
      final line = File('/proc/stat').readAsLinesSync().first;
      final fields = line.split(RegExp(r'\s+'));
      if (fields.length < 6) {
        return (0, 0);
      }
      var total = 0;
      final values = <int>[];
      for (final field in fields.skip(1)) {
        final value = int.tryParse(field);
        if (value == null) {
          break;
        }
        values.add(value);
        total += value;
      }
      final idle = values.length > 3 ? values[3] : 0;
      return (idle, total);
    } catch (_) {
      return (0, 0);
    }
  }

  (int, int) _memory() {
    try {
      var total = 0;
      var available = 0;
      for (final line in File('/proc/meminfo').readAsLinesSync()) {
        final fields = line.split(RegExp(r'\s+'));
        if (fields.length < 2) {
          continue;
        }
        final value = int.tryParse(fields[1]) ?? 0;
        if (fields[0] == 'MemTotal:') {
          total = value;
        } else if (fields[0] == 'MemAvailable:') {
          available = value;
        }
      }
      return ((total - available) ~/ 1024, total ~/ 1024);
    } catch (_) {
      return (0, 0);
    }
  }

  (int, String) _battery() {
    final base = Directory('/sys/class/power_supply');
    if (!base.existsSync()) {
      return (0, '');
    }
    for (final entry in base.listSync()) {
      final name = entry.path.split('/').last;
      if (!name.startsWith('BAT')) {
        continue;
      }
      final capacity = _readTrim('${entry.path}/capacity');
      final status = _readTrim('${entry.path}/status');
      return (int.tryParse(capacity) ?? 0, status);
    }
    return (0, '');
  }

  _Iface _network() {
    try {
      _Iface? best;
      _Iface? wireless;
      for (final line in File('/proc/net/dev').readAsLinesSync()) {
        if (!line.contains(':')) {
          continue;
        }
        final parts = line.split(':');
        final name = parts[0].trim();
        if (name == 'lo') {
          continue;
        }
        final fields = parts[1].trim().split(RegExp(r'\s+'));
        if (fields.length < 9) {
          continue;
        }
        final iface = _Iface(
          name,
          int.tryParse(fields[0]) ?? 0,
          int.tryParse(fields[8]) ?? 0,
        );
        final volume = iface.rx + iface.tx;
        if (best == null || volume > best.rx + best.tx) {
          best = iface;
        }
        if (_isWireless(name)) {
          wireless = iface;
        }
      }
      return wireless ?? best ?? const _Iface('', 0, 0);
    } catch (_) {
      return const _Iface('', 0, 0);
    }
  }

  Future<(String, int)> _wifi(String interfaceName) async {
    final quality = _wirelessQuality(interfaceName);
    try {
      final result = await Process.run(
        'nmcli',
        ['-t', '-f', 'ACTIVE,SSID,SIGNAL', 'dev', 'wifi'],
        environment: const {'LC_ALL': 'C', 'LANG': 'C'},
        includeParentEnvironment: true,
      );
      if (result.exitCode == 0) {
        final parsed = parseNmcliWifi('${result.stdout}');
        if (parsed != null) {
          return (parsed.$1, parsed.$2 > 0 ? parsed.$2 : quality);
        }
      }
    } catch (_) {}
    final fromIw = await _wifiFromIw(interfaceName);
    if (fromIw.$1.isNotEmpty) {
      return (fromIw.$1, fromIw.$2 > 0 ? fromIw.$2 : quality);
    }
    return ('', quality);
  }

  Future<(String, int)> _wifiFromIw(String interfaceName) async {
    try {
      if (interfaceName.isNotEmpty) {
        final link = await Process.run('iw', ['dev', interfaceName, 'link']);
        if (link.exitCode == 0) {
          final parsed = parseIwLink('${link.stdout}');
          if (parsed.$1.isNotEmpty) {
            return parsed;
          }
        }
      }
      final listed = await Process.run('iw', ['dev']);
      if (listed.exitCode == 0) {
        return parseIwDev('${listed.stdout}');
      }
    } catch (_) {}
    return ('', 0);
  }

  bool _isWireless(String name) {
    return Directory('/sys/class/net/$name/wireless').existsSync() ||
        Directory('/sys/class/net/$name/phy80211').existsSync();
  }

  Future<String> _bluetooth() async {
    try {
      final result =
          await Process.run('bluetoothctl', ['devices', 'Connected']);
      if (result.exitCode == 0) {
        return parseBluetoothConnected('${result.stdout}');
      }
    } catch (_) {}
    return '';
  }

  int _wirelessQuality(String interfaceName) {
    try {
      for (final line in File('/proc/net/wireless').readAsLinesSync()) {
        if (interfaceName.isNotEmpty && !line.contains('$interfaceName:')) {
          continue;
        }
        final fields = line.trim().split(RegExp(r'\s+'));
        if (fields.length < 3) {
          continue;
        }
        final raw = double.tryParse(fields[2].replaceAll('.', '')) ?? 0;
        if (raw <= 0) {
          continue;
        }
        if (raw <= 70) {
          return (raw * 100 / 70).round();
        }
        return raw.round().clamp(0, 100);
      }
    } catch (_) {}
    return 0;
  }

  (int?, double?) _gpu() {
    int? usage;
    double? temperature;
    final drm = Directory('/sys/class/drm');
    if (drm.existsSync()) {
      for (final entry in drm.listSync()) {
        final name = entry.path.split('/').last;
        if (!RegExp(r'^card\d+$').hasMatch(name)) {
          continue;
        }
        final busy = int.tryParse(
          _readTrim('${entry.path}/device/gpu_busy_percent'),
        );
        if (busy != null) {
          usage = busy.clamp(0, 100);
          break;
        }
      }
    }
    final hwmon = Directory('/sys/class/hwmon');
    if (hwmon.existsSync()) {
      for (final entry in hwmon.listSync()) {
        final chip = _readTrim('${entry.path}/name').toLowerCase();
        if (chip != 'amdgpu' && chip != 'i915' && chip != 'xe') {
          continue;
        }
        final raw = int.tryParse(_readTrim('${entry.path}/temp1_input')) ?? 0;
        if (raw > 0 && raw <= 150000) {
          temperature = raw / 1000;
          break;
        }
      }
    }
    return (usage, temperature);
  }

  double _temperature() {
    final fromThermal = _thermalTemperature();
    if (fromThermal > 0) {
      return fromThermal;
    }
    return _hwmonCpuTemperature();
  }

  double _thermalTemperature() {
    final base = Directory('/sys/class/thermal');
    if (!base.existsSync()) {
      return 0;
    }
    double? fallback;
    for (final zone in base.listSync()) {
      if (!zone.path.split('/').last.startsWith('thermal_zone')) {
        continue;
      }
      final raw = int.tryParse(_readTrim('${zone.path}/temp')) ?? 0;
      if (raw <= 0 || raw > 150000) {
        continue;
      }
      final celsius = raw / 1000;
      final type = _readTrim('${zone.path}/type').toLowerCase();
      if (type.contains('pkg') ||
          type.contains('x86') ||
          type.contains('cpu')) {
        return celsius;
      }
      fallback ??= celsius;
    }
    return fallback ?? 0;
  }

  double _hwmonCpuTemperature() {
    const chips = {'k10temp', 'coretemp', 'zenpower', 'cpu_thermal'};
    final hwmon = Directory('/sys/class/hwmon');
    if (!hwmon.existsSync()) {
      return 0;
    }
    for (final entry in hwmon.listSync()) {
      final chip = _readTrim('${entry.path}/name').toLowerCase();
      if (!chips.contains(chip)) {
        continue;
      }
      final raw = int.tryParse(_readTrim('${entry.path}/temp1_input')) ?? 0;
      if (raw > 0 && raw <= 150000) {
        return raw / 1000;
      }
    }
    return 0;
  }

  Duration _uptime() {
    try {
      final fields =
          File('/proc/uptime').readAsStringSync().trim().split(RegExp(r'\s+'));
      final seconds = double.tryParse(fields.first) ?? 0;
      return Duration(seconds: seconds.floor());
    } catch (_) {
      return Duration.zero;
    }
  }

  String _readTrim(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      return '';
    }
    try {
      return file.readAsStringSync().trim();
    } catch (_) {
      return '';
    }
  }
}

class _Iface {
  const _Iface(this.name, this.rx, this.tx);

  final String name;
  final int rx;
  final int tx;
}

/// Lê a saída de `bluetoothctl devices Connected`.
/// Cada linha vem como `Device AA:BB:CC:DD:EE:FF Nome do aparelho`.
String parseBluetoothConnected(String stdout) {
  final names = <String>[];
  for (final raw in stdout.split('\n')) {
    final line = raw.trim();
    if (!line.startsWith('Device ')) {
      continue;
    }
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 3) {
      continue;
    }
    final name = parts.sublist(2).join(' ').trim();
    if (name.isNotEmpty) {
      names.add(name);
    }
  }
  return names.join(', ');
}

/// Lê `nmcli -t -f ACTIVE,SSID,SIGNAL dev wifi`.
/// Aceita `yes` e `sim`, porque o NetworkManager traduz o campo ACTIVE.
(String, int)? parseNmcliWifi(String stdout) {
  for (final raw in stdout.split('\n')) {
    final parts = _splitNmcli(raw.trim());
    if (parts.length < 2 || parts[1].isEmpty) {
      continue;
    }
    if (!_nmcliActive(parts[0])) {
      continue;
    }
    final signal = parts.length >= 3 ? int.tryParse(parts[2]) ?? 0 : 0;
    return (parts[1], signal);
  }
  return null;
}

bool _nmcliActive(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized == 'yes' || normalized == 'sim';
}

/// Lê `iw dev <iface> link`.
(String, int) parseIwLink(String stdout) {
  var ssid = '';
  var quality = 0;
  for (final raw in stdout.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('SSID:')) {
      ssid = line.substring(5).trim();
    } else if (line.startsWith('signal:')) {
      quality = _dbmToPercent(line);
    }
  }
  return (ssid, quality);
}

/// Lê `iw dev`, onde o SSID aparece como `ssid Nome da rede`.
(String, int) parseIwDev(String stdout) {
  var ssid = '';
  for (final raw in stdout.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('ssid ')) {
      ssid = line.substring(5).trim();
      break;
    }
  }
  return (ssid, 0);
}

int _dbmToPercent(String line) {
  final match = RegExp(r'(-?\d+)').firstMatch(line);
  if (match == null) {
    return 0;
  }
  final dbm = int.tryParse(match.group(1)!) ?? 0;
  if (dbm >= -50) {
    return 100;
  }
  if (dbm <= -100) {
    return 0;
  }
  return 2 * (dbm + 100);
}

List<String> _splitNmcli(String line) {
  final parts = <String>[];
  final buffer = StringBuffer();
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (char == '\\' && i + 1 < line.length) {
      buffer.write(line[i + 1]);
      i++;
    } else if (char == ':') {
      parts.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  parts.add(buffer.toString());
  return parts;
}
