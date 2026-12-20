import 'dart:async';
import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../device/screen_link.dart';
import '../format.dart';
import '../metrics/system_metrics.dart';
import '../protocol/frame.dart';
import '../protocol/registers.dart';
import '../serial/linux_serial.dart';
import '../serial/serial_port.dart';
import '../weather/weather_client.dart';
import 'minitela_view.dart';

part 'minitela_controller.g.dart';

final screenLinkProvider = Provider<ScreenLink>((ref) => SerialScreenLink());

final listPortsProvider =
    Provider<List<String> Function()>((ref) => listSerialPorts);

final dialoutCheckProvider =
    Provider<Future<bool> Function()>((ref) => userInDialout);

@Riverpod(keepAlive: true)
class MinitelaController extends _$MinitelaController {
  late ScreenLink _link;
  Timer? _timer;
  Future<void> _queue = Future<void>.value();
  bool _closed = false;
  bool _ticking = false;
  int _syncFailures = 0;
  bool _started = false;
  WeatherNow? _lastWeather;
  int? _previousRxBytes;
  int? _previousTxBytes;
  DateTime? _previousNetAt;
  int _rxRate = 0;
  int _txRate = 0;

  @override
  MinitelaView build() {
    _link = ref.read(screenLinkProvider);
    ref.onDispose(_shutdown);
    if (!_started) {
      _started = true;
      Future<void>.microtask(() {
        if (!_closed) {
          start();
        }
      });
    }
    return const MinitelaView();
  }

  Future<void> start() async {
    await refreshPorts();
    final inDialout = await ref.read(dialoutCheckProvider)();
    if (_closed) {
      return;
    }
    state = state.copyWith(inDialout: inDialout);
    _timer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(tick());
    });
    await tick();
  }

  Future<void> refreshPorts() async {
    if (_closed) {
      return;
    }
    final ports = ref.read(listPortsProvider)();
    final selected = ports.contains(state.selectedPort)
        ? state.selectedPort
        : (ports.isEmpty ? null : ports.first);
    state = state.copyWith(ports: ports, selectedPort: selected);
  }

  void selectPort(String? port) {
    state = state.copyWith(selectedPort: port);
  }

  Future<void> connect() {
    return _guard(() async {
      final port = state.selectedPort;
      if (port == null) {
        throw AppException('Nenhuma porta serial encontrada.');
      }
      final packet = await _link.openAndHandshake(port);
      state = state.copyWith(connectedPort: port);
      _syncFailures = 0;
      _log('Conectado em $port. A tela aceita pacotes de até $packet bytes.');
      await _link.setBrightness(state.brightness);
      await _link.showPage(state.page);
      _log('Brilho em ${state.brightness}. Página ${state.page}.');
    });
  }

  Future<void> detect() {
    return _guard(() async {
      final found = ref.read(listPortsProvider)();
      state = state.copyWith(
          ports: found, selectedPort: found.isEmpty ? null : found.first);
      if (found.isEmpty) {
        throw AppException(
            'Nenhuma porta serial encontrada. A tela aparece como /dev/ttyACM0.');
      }
      Object? last;
      for (final port in found) {
        state = state.copyWith(selectedPort: port);
        _log('Testando $port…');
        try {
          final packet = await _link.openAndHandshake(port);
          state = state.copyWith(connectedPort: port);
          _syncFailures = 0;
          _log('Minitela encontrada em $port ($packet bytes por pacote).');
          await _link.setBrightness(state.brightness);
          await _link.showPage(state.page);
          return;
        } catch (error) {
          last = error;
          _log('$port não respondeu.');
        }
      }
      state = state.copyWith(connectedPort: null);
      throw last ?? AppException('Nenhuma porta respondeu como Minitela.');
    });
  }

  Future<void> disconnect() {
    return _guard(() async {
      await _link.close();
      state = state.copyWith(connectedPort: null);
      _log('Desconectado.');
    });
  }

  void changeBrightness(int value) {
    state = state.copyWith(brightness: value.clamp(0, 100));
  }

  Future<void> power(bool on) {
    var brightness = state.brightness;
    if (on && brightness == 0) {
      brightness = 80;
    }
    if (!on) {
      brightness = 0;
    }
    state = state.copyWith(brightness: brightness);
    return applyBrightness();
  }

  Future<void> applyBrightness() {
    return _guard(() async {
      _requireLink();
      await _link.setBrightness(state.brightness);
      _log(state.brightness == 0
          ? 'Tela desligada.'
          : 'Brilho em ${state.brightness}.');
    });
  }

  Future<void> showPage(int value) {
    state = state.copyWith(page: value);
    return _guard(() async {
      _requireLink();
      await _link.showPage(state.page);
      _log('Página ${state.page} enviada.');
    });
  }

  Future<void> reboot() {
    return _guard(() async {
      _requireLink();
      try {
        await _link.reboot();
        _log('A tela está reiniciando.');
      } on TimeoutException {
        _log(
            'A tela reiniciou antes de confirmar. Conecte de novo em alguns segundos.');
      }
      await _link.close();
      state = state.copyWith(connectedPort: null);
    });
  }

  Future<void> writeScreenText(String text) {
    final trimmed = text.trim();
    return _guard(() async {
      _requireLink();
      if (trimmed.isEmpty) {
        throw AppException('Digite um texto para escrever na minitela.');
      }
      await _link.writeText(regReminderContent, trimmed);
      state = state.copyWith(page: pageNotes);
      await _link.showPage(pageNotes);
      final echoed = await _link.readText(regReminderContent);
      if (echoed == null || echoed.isEmpty) {
        _log('Texto enviado para a tela de Notas. Página $pageNotes.');
      } else {
        _log('Texto na minitela: $echoed');
      }
    });
  }

  Future<void> sendMonitor() {
    return _guard(() async {
      _requireLink();
      final snapshot =
          state.snapshot ?? await ref.read(metricsProvider).collect();
      if (_closed) {
        return;
      }
      state = state.copyWith(snapshot: snapshot, loading: false);
      _updateNetworkRates(snapshot);
      await _pushMonitor(snapshot);
      await _pushSystemDetail(snapshot);
      state = state.copyWith(page: pageMonitor);
      await _link.showPage(pageMonitor);
      final battery = await _link.readText(regBatteryPercent);
      final wifi = await _link.readText(regWifiSsid);
      final bluetooth = await _link.readText(regBluetoothName);
      _log(
        'Monitor enviado. Bateria ${battery ?? _batteryLabel(snapshot)}. '
        'Wi-Fi ${wifi ?? _wifiLabel(snapshot)}. '
        'BT ${bluetooth ?? _bluetoothLabel(snapshot)}.',
      );
    });
  }

  Future<void> sendWeather(WeatherNow weather, {bool showPage = true}) {
    return _guard(() async {
      _requireLink();
      _lastWeather = weather;
      await _pushWeather(weather);
      if (showPage) {
        state = state.copyWith(page: pageClimate);
      }
      await _link.showPage(state.page);
      final city = await _link.readText(regWeatherCity);
      final temp = await _link.readText(regWeatherTempNow);
      _log(
        'Clima enviado. ${city ?? weather.city} '
        '${temp ?? climateTempLabel(weather.temperature)}. '
        'Página ${state.page}.',
      );
    });
  }

  Future<void> sendTexts({
    required String network,
    required String media,
    required String reminder,
    required String reminderTime,
    required String notificationTitle,
    required String notificationBody,
  }) {
    final override = network.trim();
    state = state.copyWith(networkOverride: override);
    return _guard(() async {
      _requireLink();
      if (override.isNotEmpty) {
        await _link.writeText(regWifiSsid, override);
      }
      if (media.trim().isNotEmpty) {
        await _link.writeText(regMediaName, media.trim());
      }
      if (reminder.trim().isNotEmpty) {
        await _link.writeText(regReminderContent, reminder.trim());
      }
      if (reminderTime.trim().isNotEmpty) {
        await _link.writeText(regReminderTime, reminderTime.trim());
      }
      if (notificationTitle.trim().isNotEmpty) {
        await _link.writeText(regNotificationTitle, notificationTitle.trim());
      }
      if (notificationBody.trim().isNotEmpty) {
        await _link.writeText(regNotificationBody, notificationBody.trim());
      }
      await _link.showPage(state.page);
      _log('Textos enviados. Página ${state.page} mantida.');
    });
  }

  Future<void> writeRegister(int id, int value) {
    return _guard(() async {
      _requireLink();
      await _link.writeNumbers([RegisterValue(id, value)]);
      _log('Registrador $id = $value.');
    });
  }

  Future<void> readRegister(int id) {
    return _guard(() async {
      _requireLink();
      final value = await _link.readNumber(id);
      _log(value == null
          ? 'Registrador $id sem valor numérico.'
          : 'Registrador $id = $value.');
    });
  }

  void setSync(bool enabled) {
    state = state.copyWith(syncEnabled: enabled);
    _syncFailures = 0;
    _log(enabled ? 'Envio automático ligado.' : 'Envio automático pausado.');
  }

  Future<void> tick() async {
    if (_closed || _ticking) {
      return;
    }
    _ticking = true;
    try {
      final snapshot = await ref.read(metricsProvider).collect();
      if (_closed) {
        return;
      }
      state = state.copyWith(snapshot: snapshot, loading: false);
      if (!state.syncEnabled || !state.connected || state.busy) {
        return;
      }
      await _push(snapshot);
      _syncFailures = 0;
    } catch (caught) {
      _syncFailures += 1;
      final message = explain(caught);
      _log('Falha ao atualizar a tela: $message');
      if (_syncFailures >= 3) {
        state = state.copyWith(
          syncEnabled: false,
          loading: false,
          error: 'Parei o envio automático depois de três falhas. $message',
        );
      } else if (!_closed) {
        state = state.copyWith(loading: false);
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _push(MachineSnapshot machine) async {
    await _link.writeNumbers([
      RegisterValue(regDate, encodeDate(machine.now)),
      RegisterValue(regTime, encodeTime(machine.now)),
      RegisterValue(regCpuUsage, machine.cpuPercent.round().clamp(0, 100)),
      RegisterValue(regRamUsage, machine.ramPercent.clamp(0, 100)),
      RegisterValue(regRxKilobytes, (machine.rxBytes ~/ 1024) & 0xFFFFFFFF),
      RegisterValue(regTxKilobytes, (machine.txBytes ~/ 1024) & 0xFFFFFFFF),
    ]);
      _updateNetworkRates(machine);
      await _pushMonitor(machine);
      await _pushSystemDetail(machine);
    final weather = _lastWeather;
    if (weather != null) {
      await _pushWeather(weather);
    }
    // O lote de métricas faz a tela voltar para a página inicial.
    // A página escolhida é enviada de novo, sozinha, depois dos dados.
    await _link.showPage(state.page);
  }

  Future<void> _pushMonitor(MachineSnapshot machine) async {
    final wifi = _wifiLabel(machine);
    final bluetooth = _bluetoothLabel(machine);
    final wifiConnected =
        state.networkOverride.isNotEmpty || machine.ssid.isNotEmpty;
    await _link.writeNumbers([
      RegisterValue(
        regBatteryIcon,
        batteryIconLevel(
          machine.batteryPercent,
          status: machine.batteryStatus,
        ),
      ),
      RegisterValue(regWifiQuality, wifiQualityLevel(machine.wifiQuality)),
      RegisterValue(regWifiStatus, wifiConnected ? 1 : 0),
      RegisterValue(
        regBluetoothStatus,
        machine.bluetoothName.isEmpty ? 0 : 1,
      ),
    ]);
    await _link.writeText(regBatteryPercent, _batteryLabel(machine));
    await _link.writeText(regWifiSsid, wifi);
    await _link.writeText(regBluetoothName, bluetooth);
    await _link.writeText(regNetRxRate, networkRateLabel(_rxRate));
    await _link.writeText(regNetTxRate, networkRateLabel(_txRate));
  }

  Future<void> _pushSystemDetail(MachineSnapshot machine) async {
    await _link.writeText(regCpuDetail, usagePercentLabel(machine.cpuPercent));
    await _link.writeText(regCpuTemp, chipTempLabel(machine.temperature));
    await _link.writeText(regRamDetail, usagePercentLabel(machine.ramPercent));
    await _link.writeText(regGpuUsage, usagePercentLabel(machine.gpuPercent));
    await _link.writeText(regGpuTemp, chipTempLabel(machine.gpuTemperature));
  }

  void _updateNetworkRates(MachineSnapshot machine) {
    final previousRx = _previousRxBytes;
    final previousTx = _previousTxBytes;
    final previousAt = _previousNetAt;
    _previousRxBytes = machine.rxBytes;
    _previousTxBytes = machine.txBytes;
    _previousNetAt = machine.now;
    if (previousRx == null || previousTx == null || previousAt == null) {
      _rxRate = 0;
      _txRate = 0;
      return;
    }
    final seconds =
        machine.now.difference(previousAt).inMilliseconds / 1000.0;
    if (seconds <= 0) {
      return;
    }
    final rxDelta = machine.rxBytes - previousRx;
    final txDelta = machine.txBytes - previousTx;
    _rxRate = rxDelta < 0 ? 0 : (rxDelta / seconds).round();
    _txRate = txDelta < 0 ? 0 : (txDelta / seconds).round();
  }

  Future<void> _pushWeather(WeatherNow weather) async {
    final icon = weatherIconType(
      weather.weatherMain,
      id: weather.weatherId,
      night: climateIsNight(
        timezoneSeconds: weather.timezone,
        sunrise: weather.sunrise,
        sunset: weather.sunset,
      ),
    );
    await _link.writeNumbers([
      RegisterValue(regWeather1Type, icon),
    ]);
    await _link.writeText(regWeatherCity, weather.city);
    await _link.writeText(
      regWeatherTempNow,
      climateTempLabel(weather.temperature),
    );
    await _link.writeText(regWeatherTempMin, climateMinLabel(weather.tempMin));
    await _link.writeText(regWeatherTempMax, climateMaxLabel(weather.tempMax));
    await _link.writeText(
      regWeatherHumidity,
      climateHumidityLabel(weather.humidity),
    );
    await _link.writeText(
      regWeatherFeelsLike,
      climateFeelsLikeLabel(weather.feelsLike),
    );
    await _link.writeText(
      regWeatherSunrise,
      climateSunriseLabel(weather.sunrise),
    );
    await _link.writeText(
      regWeatherSunset,
      climateSunsetLabel(weather.sunset),
    );
  }

  String _batteryLabel(MachineSnapshot machine) {
    return '${machine.batteryPercent.clamp(0, 100)}%';
  }

  String _wifiLabel(MachineSnapshot machine) {
    if (state.networkOverride.isNotEmpty) {
      return state.networkOverride;
    }
    if (machine.ssid.isNotEmpty) {
      return machine.ssid;
    }
    return 'Desconectado';
  }

  String _bluetoothLabel(MachineSnapshot machine) {
    if (machine.bluetoothName.isNotEmpty) {
      return machine.bluetoothName;
    }
    return 'Desconectado';
  }

  Future<void> _guard(Future<void> Function() action) {
    final next = _queue.then((_) async {
      if (_closed) {
        return;
      }
      state = state.copyWith(busy: true, error: null);
      try {
        await action();
      } catch (caught) {
        if (_closed) {
          return;
        }
        final message = explain(caught);
        _log(message);
        state = state.copyWith(
          error: message,
          connectedPort: caught is SerialException && !caught.isPermissionDenied
              ? null
              : state.connectedPort,
        );
      } finally {
        if (!_closed) {
          state = state.copyWith(busy: false);
        }
      }
    });
    _queue = next.then((_) {}, onError: (_, __) {});
    return next;
  }

  void _requireLink() {
    if (!state.connected) {
      throw AppException('Conecte a tela antes.');
    }
  }

  void _log(String message) {
    final clock = DateTime.now();
    final stamp =
        '${clock.hour.toString().padLeft(2, '0')}:${clock.minute.toString().padLeft(2, '0')}:${clock.second.toString().padLeft(2, '0')}';
    final lines = <String>['$stamp  $message', ...state.log];
    if (lines.length > 40) {
      lines.removeRange(40, lines.length);
    }
    state = state.copyWith(log: lines);
  }

  void _shutdown() {
    _closed = true;
    _timer?.cancel();
    unawaited(_link.close());
  }
}

final metricsProvider = Provider<SystemMetrics>((ref) => SystemMetrics());

Future<bool> userInDialout() async {
  if (!Platform.isLinux) {
    return true;
  }
  try {
    final result = await Process.run('id', ['-nG']);
    return '${result.stdout}'.split(RegExp(r'\s+')).contains('dialout');
  } catch (_) {
    return true;
  }
}
