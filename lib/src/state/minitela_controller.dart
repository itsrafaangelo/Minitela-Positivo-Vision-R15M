import 'dart:async';
import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../device/brightness_policy.dart';
import '../device/gif_apply.dart';
import '../device/gif_store.dart';
import '../device/screen_link.dart';
import '../format.dart';
import '../metrics/host_power.dart';
import '../metrics/system_metrics.dart';
import '../protocol/frame.dart';
import '../protocol/registers.dart';
import '../serial/linux_serial.dart';
import '../serial/serial_port.dart';
import '../serial/serial_ports.dart';
import '../weather/weather_client.dart';
import 'minitela_view.dart';

part 'minitela_controller.g.dart';

final screenLinkProvider = Provider<ScreenLink>((ref) => SerialScreenLink());

final listPortsProvider =
    Provider<List<String> Function()>((ref) => listSerialPorts);

final dialoutCheckProvider =
    Provider<Future<bool> Function()>((ref) => userInDialout);

final gifStoreProvider = Provider<GifStore>((ref) => GifStore());

final gifApplyProvider = Provider<GifApply>((ref) => ProjectGifApply());

final gifPickerProvider =
    Provider<Future<String?> Function()>((ref) => pickGifOrImage);

@Riverpod(keepAlive: true)
class MinitelaController extends _$MinitelaController {
  late ScreenLink _link;
  Timer? _timer;
  Timer? _powerTimer;
  Timer? _cycleTimer;
  Future<void> _queue = Future<void>.value();
  bool _closed = false;
  bool _ticking = false;
  int _syncFailures = 0;
  bool _started = false;
  WeatherNow? _lastWeather;
  bool? _deviceHasClimateWrap;
  int? _previousRxBytes;
  int? _previousTxBytes;
  DateTime? _previousNetAt;
  int _rxRate = 0;
  int _txRate = 0;
  bool _sendingBrightness = false;
  bool _flashSynced = false;
  bool _syncingPower = false;
  HostPowerSnapshot _hostPower = const HostPowerSnapshot();
  PowerSaveReason _powerReason = PowerSaveReason.none;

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
    unawaited(_loadGifs());
    _timer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(tick());
    });
    _powerTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(syncHostPower());
    });
    await tick();
    await syncHostPower();
    if (!_closed && !state.connected) {
      await detect(quiet: true);
    }
  }

  Future<void> _loadGifs() async {
    try {
      final store = ref.read(gifStoreProvider);
      await store.ensureReady();
      if (_closed) {
        return;
      }
      final cycle = await store.loadCycle();
      if (_closed) {
        return;
      }
      state = state.copyWith(
        gifPaths: store.slotPaths(),
        gifEmpty: store.emptyFlags(),
        gifCycleEnabled: cycle.enabled,
        gifCycleSeconds: cycle.seconds,
        gifCycleSlots: cycle.slots,
      );
      _restartCycle();
    } catch (caught) {
      if (!_closed) {
        _log(explain(caught));
      }
    }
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
      await _openSelected();
    });
  }

  Future<void> detect({bool quiet = false}) {
    return _guard(() => _detectPorts(quiet: quiet));
  }

  Future<void> _detectPorts({bool quiet = false}) async {
    final found = ref.read(listPortsProvider)();
    state = state.copyWith(
        ports: found, selectedPort: found.isEmpty ? null : found.first);
    if (found.isEmpty) {
      if (quiet) {
        _log('Nenhuma porta serial encontrada.');
        return;
      }
      throw AppException(
          'Nenhuma porta serial encontrada. A tela aparece como /dev/ttyACM0.');
    }
    Object? last;
    for (final port in found) {
      state = state.copyWith(selectedPort: port);
      _log('Testando ${serialPortDisplayName(port)}…');
      try {
        final packet = await _link.openAndHandshake(port);
        state = state.copyWith(connectedPort: port);
        _syncFailures = 0;
        _log(
            'Minitela encontrada em ${serialPortDisplayName(port)} ($packet bytes por pacote).');
        await _syncFlashIfNeeded();
        if (!state.connected) {
          throw AppException('A minitela não voltou depois da gravação.');
        }
        await _applyEffectiveBrightness();
        await _restoreNote();
        await _link.showPage(state.page);
        return;
      } catch (error) {
        last = error;
        _log('$port não respondeu.');
      }
    }
    state = state.copyWith(connectedPort: null);
    if (quiet) {
      return;
    }
    throw last ?? AppException('Nenhuma porta respondeu como Minitela.');
  }

  Future<void> disconnect() {
    return _guard(() async {
      await _link.close();
      _flashSynced = false;
      _deviceHasClimateWrap = null;
      state = state.copyWith(connectedPort: null);
      _log('Desconectado.');
    });
  }

  void changeBrightness(int value) {
    state = state.copyWith(brightness: value.clamp(0, 100));
    _refreshBrightnessPlan();
    if (state.connected) {
      unawaited(_flushBrightness());
    }
  }

  Future<void> _flushBrightness() async {
    if (_sendingBrightness || _closed) {
      return;
    }
    _sendingBrightness = true;
    try {
      while (!_closed && state.connected) {
        final level = state.appliedBrightness;
        await _link.setBrightness(level);
        if (state.appliedBrightness == level) {
          break;
        }
      }
    } catch (caught) {
      if (!_closed) {
        _log(explain(caught));
      }
    } finally {
      _sendingBrightness = false;
    }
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
    _refreshBrightnessPlan();
    return applyBrightness();
  }

  Future<void> applyBrightness() {
    return _guard(() async {
      _requireLink();
      await _link.setBrightness(state.appliedBrightness);
      _log(_brightnessLog());
    });
  }

  Future<void> syncHostPower() async {
    if (_closed || _syncingPower) {
      return;
    }
    _syncingPower = true;
    try {
      final host = await ref.read(hostPowerProvider).collect();
      if (_closed) {
        return;
      }
      _hostPower = host;
      final previous = state.appliedBrightness;
      final previousReason = _powerReason;
      _refreshBrightnessPlan();
      if (!state.connected || state.busy) {
        return;
      }
      if (state.appliedBrightness != previous ||
          _powerReason != previousReason) {
        await _link.setBrightness(state.appliedBrightness);
        _log(_brightnessLog());
      }
    } catch (caught) {
      if (!_closed) {
        _log(explain(caught));
      }
    } finally {
      _syncingPower = false;
    }
  }

  void _refreshBrightnessPlan() {
    final plan = planBrightness(
      userBrightness: state.brightness,
      host: _hostPower,
    );
    _powerReason = plan.reason;
    state = state.copyWith(
      appliedBrightness: plan.level,
      powerSaveLabel: plan.label,
    );
  }

  Future<void> _applyEffectiveBrightness() async {
    _refreshBrightnessPlan();
    await _link.setBrightness(state.appliedBrightness);
  }

  String _brightnessLog() {
    final label = state.powerSaveLabel;
    if (state.appliedBrightness == 0) {
      return label ?? 'Tela desligada.';
    }
    if (label != null) {
      return label;
    }
    return 'Brilho em ${state.appliedBrightness}.';
  }

  Future<void> showPage(int value) {
    if (!state.connected) {
      return Future<void>.value();
    }
    state = state.copyWith(page: value);
    return _guard(() async {
      _requireLink();
      await _link.showPage(state.page);
      _restartCycle();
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
      state = state.copyWith(page: pageNotes, noteText: trimmed);
      await _link.showPage(pageNotes);
      final echoed = await _link.readText(regReminderContent);
      if (echoed == null || echoed.isEmpty) {
        _log('Texto enviado para a tela de Notas. Página $pageNotes.');
      } else {
        state = state.copyWith(noteText: echoed);
        _log('Texto na minitela: $echoed');
      }
    });
  }

  Future<void> sendWeather(WeatherNow weather, {bool showPage = true}) {
    _lastWeather = weather;
    state = state.copyWith(weather: weather);
    if (!state.connected) {
      return Future<void>.value();
    }
    return _guard(() async {
      _requireLink();
      _lastWeather = weather;
      await _pushWeather(weather);
      if (showPage) {
        state = state.copyWith(page: pageClimate);
      }
      await _link.showPage(state.page);
      _log(
        'Clima enviado. ${weather.city} '
        '${climateTempLabel(weather.temperature)}. '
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
        state = state.copyWith(noteText: reminder.trim());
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

  Future<void> chooseGif(int slot) {
    return _guard(() async {
      final path = await ref.read(gifPickerProvider)();
      if (path == null || path.isEmpty) {
        return;
      }
      final store = ref.read(gifStoreProvider);
      await store.importFile(slot, path);
      state = state.copyWith(
        gifPaths: store.slotPaths(),
        gifEmpty: store.emptyFlags(),
        gifDirty: true,
        gifRevision: state.gifRevision + 1,
        page: pageGif1 + slot,
      );
      if (state.connected) {
        await _link.showPage(state.page);
      }
      _restartCycle();
      _log('GIF ${slot + 1} atualizado na pré-visualização.');
    });
  }

  Future<void> clearGif(int slot) {
    return _guard(() async {
      final store = ref.read(gifStoreProvider);
      await store.clear(slot);
      state = state.copyWith(
        gifPaths: store.slotPaths(),
        gifEmpty: store.emptyFlags(),
        gifDirty: true,
        gifRevision: state.gifRevision + 1,
        page: pageGif1 + slot,
      );
      if (state.connected) {
        await _link.showPage(state.page);
      }
      _restartCycle();
      _log('GIF ${slot + 1} apagado na pré-visualização.');
    });
  }

  Future<void> setGifCycle({
    bool? enabled,
    int? seconds,
    List<bool>? slots,
  }) async {
    final store = ref.read(gifStoreProvider);
    final next = GifCycleSettings(
      enabled: enabled ?? state.gifCycleEnabled,
      seconds: (seconds ?? state.gifCycleSeconds).clamp(3, 30),
      slots: slots ?? state.gifCycleSlots,
    );
    await store.saveCycle(next);
    state = state.copyWith(
      gifCycleEnabled: next.enabled,
      gifCycleSeconds: next.seconds,
      gifCycleSlots: next.slots,
    );
    _restartCycle();
    _log(next.enabled
        ? 'Ciclo de GIFs a cada ${next.seconds} s.'
        : 'Ciclo de GIFs desligado.');
  }

  void _restartCycle() {
    _cycleTimer?.cancel();
    _cycleTimer = null;
    if (!state.gifCycleEnabled) {
      return;
    }
    _cycleTimer = Timer.periodic(
      Duration(seconds: state.gifCycleSeconds),
      (_) => unawaited(_advanceGifCycle()),
    );
  }

  Future<void> _advanceGifCycle() async {
    if (_closed ||
        !state.connected ||
        state.busy ||
        !state.gifCycleEnabled ||
        state.page < pageGif1 ||
        state.page > pageGif3) {
      return;
    }
    final slots = <int>[
      for (var i = 0; i < gifSlotCount; i++)
        if (i < state.gifCycleSlots.length &&
            state.gifCycleSlots[i] &&
            i < state.gifEmpty.length &&
            !state.gifEmpty[i])
          i,
    ];
    if (slots.length < 2) {
      return;
    }
    final current = (state.page - pageGif1).clamp(0, 2);
    final index = slots.indexOf(current);
    final next = slots[(index < 0 ? 0 : index + 1) % slots.length];
    await showPage(pageGif1 + next);
  }

  Future<void> applyGifs() {
    return _guard(() async {
      _requireLink();
      state = state.copyWith(flashProgress: 0);
      _log('Compilando e gravando os GIFs na minitela…');
      try {
        await ref.read(gifApplyProvider).bumpFirmwareVersion();
        final data = await ref.read(gifApplyProvider).compile(
          onProgress: (percent) {
            if (!_closed) {
              state = state.copyWith(flashProgress: percent);
            }
          },
        );
        await _writeFlash(data);
        await _resumeScreen();
        state = state.copyWith(gifDirty: false, flashProgress: null);
        _log('GIFs gravados na minitela.');
      } catch (caught) {
        state = state.copyWith(flashProgress: null);
        if (!state.connected) {
          try {
            await _detectPorts(quiet: true);
          } catch (_) {}
        }
        rethrow;
      }
    });
  }

  Future<void> flashScreen() {
    return _guard(() async {
      _requireLink();
      state = state.copyWith(flashProgress: 0);
      _log('Gravando a tela na minitela…');
      try {
        final data = await ref.read(gifApplyProvider).load();
        await _writeFlash(data);
        await _resumeScreen();
        state = state.copyWith(flashProgress: null);
        _log('Tela gravada na minitela.');
      } catch (caught) {
        state = state.copyWith(flashProgress: null);
        if (!state.connected) {
          try {
            await _detectPorts(quiet: true);
          } catch (_) {}
        }
        rethrow;
      }
    });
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
      _updateNetworkRates(snapshot);
      state = state.copyWith(
        snapshot: snapshot,
        loading: false,
        rxRateLabel: networkRateLabel(_rxRate),
        txRateLabel: networkRateLabel(_txRate),
      );
      if (!state.connected || state.busy) {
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
          loading: false,
          error: 'Não consegui enviar as informações do sistema. $message',
        );
      } else if (!_closed) {
        state = state.copyWith(loading: false);
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _openSelected() async {
    final port = state.selectedPort;
    if (port == null) {
      throw AppException('Nenhuma porta serial encontrada.');
    }
    final packet = await _link.openAndHandshake(port);
    state = state.copyWith(connectedPort: port);
    _syncFailures = 0;
    _log(
        'Conectado em ${serialPortDisplayName(port)}. A tela aceita pacotes de até $packet bytes.');
    await _syncFlashIfNeeded();
    if (!state.connected) {
      throw AppException('A minitela não voltou depois da gravação.');
    }
    await _applyEffectiveBrightness();
    await _restoreNote();
    final weather = _lastWeather;
    if (weather != null) {
      await _pushWeather(weather);
    }
    await _link.showPage(state.page);
    _log('${_brightnessLog()} Página ${state.page}.');
  }

  Future<void> _syncFlashIfNeeded() async {
    if (_flashSynced) {
      return;
    }
    _flashSynced = true;
    final apply = ref.read(gifApplyProvider);
    late final List<int> data;
    try {
      data = await apply.load();
    } catch (caught) {
      _log(explain(caught));
      return;
    }
    final port = state.connectedPort;
    if (port == null) {
      return;
    }
    final localVersion = await apply.firmwareVersion();
    int? deviceVersion;
    try {
      deviceVersion = await _link.readNumber(regFirmwareVersion);
    } catch (_) {
      deviceVersion = null;
    }
    if (deviceVersion == localVersion) {
      _log('Firmware da minitela na versão $localVersion.');
      return;
    }
    await _link.close();
    state = state.copyWith(connectedPort: null);
    try {
      _log(
        'Firmware da minitela (${deviceVersion ?? 'sem versão'}) '
        'diferente da versão $localVersion. Gravando…',
      );
      state = state.copyWith(flashProgress: 0);
      await _writeFlash(data, alreadyClosed: true, fromPort: port);
      state = state.copyWith(flashProgress: null);
    } catch (caught) {
      state = state.copyWith(flashProgress: null);
      try {
        await _reopenPort(port);
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _writeFlash(
    List<int> data, {
    bool alreadyClosed = false,
    String? fromPort,
  }) async {
    final port = fromPort ?? state.connectedPort;
    if (port == null) {
      throw AppException('Conecte a minitela antes de gravar a flash.');
    }
    if (!alreadyClosed) {
      await _link.close();
      state = state.copyWith(connectedPort: null);
    }
    state = state.copyWith(flashProgress: state.flashProgress ?? 0);
    await ref.read(gifApplyProvider).flash(
          port: port,
          data: data,
          onProgress: (percent) {
            if (!_closed) {
              state = state.copyWith(flashProgress: percent);
            }
          },
        );
    _deviceHasClimateWrap = null;
    await Future<void>.delayed(const Duration(seconds: 4));
    final nextPort = await waitForMinitelaPort(
      listPorts: ref.read(listPortsProvider),
    );
    state = state.copyWith(selectedPort: nextPort, ports: [
      ...{...state.ports, nextPort},
    ]);
    await _reopenPort(nextPort);
    final version = await ref.read(gifApplyProvider).firmwareVersion();
    await _link.writeNumbers([RegisterValue(regFirmwareVersion, version)]);
    _flashSynced = true;
  }

  Future<void> _reopenPort(String port) async {
    final packet = await _link.openAndHandshake(port);
    state = state.copyWith(connectedPort: port, selectedPort: port);
    _log(
        'Minitela pronta em ${serialPortDisplayName(port)} ($packet bytes por pacote).');
  }

  Future<void> _resumeScreen() async {
    _requireLink();
    await _applyEffectiveBrightness();
    await _restoreNote();
    final weather = _lastWeather;
    if (weather != null) {
      await _pushWeather(weather);
    }
    await _link.showPage(state.page);
  }

  Future<void> _restoreNote() async {
    final echoed = await _link.readText(regReminderContent);
    if (echoed != null && echoed.trim().isNotEmpty) {
      state = state.copyWith(noteText: echoed);
      return;
    }
    final note =
        state.noteText.trim().isEmpty ? 'Comprar café e pão.' : state.noteText;
    await _link.writeText(regReminderContent, note);
    state = state.copyWith(noteText: note);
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
    await _link.writeText(regCpuLabel, 'CPU');
    await _link.writeText(regRamLabel, 'RAM');
    await _link.writeText(regGpuLabel, 'GPU');
    await _link.writeText(regCpuDetail, usagePercentLabel(machine.cpuPercent));
    await _link.writeText(regCpuTemp, chipTempLabel(machine.temperature));
    await _link.writeText(regRamDetail, usagePercentLabel(machine.ramPercent));
    await _link.writeText(
      regRamAmount,
      ramAmountLabel(machine.ramUsedMb, machine.ramTotalMb),
    );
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
    final seconds = machine.now.difference(previousAt).inMilliseconds / 1000.0;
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
    final lines = climateCityLines(weather.city);
    final wrapped = lines.length > 1;
    final temperature = climateTempLabel(weather.temperature);
    final minimum = climateMinLabel(weather.tempMin);
    final maximum = climateMaxLabel(weather.tempMax);
    final humidity = climateHumidityLabel(weather.humidity);
    final feels = climateFeelsLikeLabel(weather.feelsLike);
    final sunrise = climateSunriseLabel(weather.sunrise);
    final sunset = climateSunsetLabel(weather.sunset);
    await _link.writeNumbers([RegisterValue(regWeather1Type, icon)]);
    final wrapReady = await _climateWrapReady();
    if (!wrapReady) {
      await _link.writeText(regWeatherCity, weather.city);
      await _link.writeText(regWeatherTempNow, temperature);
      await _link.writeText(regWeatherTempMin, minimum);
      await _link.writeText(regWeatherTempMax, maximum);
      await _link.writeText(regWeatherHumidity, humidity);
      await _link.writeText(regWeatherFeelsLike, feels);
      await _link.writeText(regWeatherSunrise, sunrise);
      await _link.writeText(regWeatherSunset, sunset);
      return;
    }
    // A tela não confirma texto de comprimento zero. Um espaço apaga o
    // conjunto de widgets que não está em uso.
    const hidden = ' ';
    await _link.writeNumbers([
      RegisterValue(regClimateWrap, wrapped ? 1 : 0),
    ]);
    await _link.writeText(regWeatherCity, wrapped ? hidden : lines.first);
    await _link.writeText(
      regWeatherCityLine1,
      wrapped ? lines.first : hidden,
    );
    await _link.writeText(
      regWeatherCityLine2,
      wrapped && lines.length > 1 ? lines[1] : hidden,
    );
    await _link.writeText(regWeatherTempNow, wrapped ? hidden : temperature);
    await _link.writeText(regWeatherTempWrap, wrapped ? temperature : hidden);
    await _link.writeText(regWeatherTempMin, wrapped ? hidden : minimum);
    await _link.writeText(regWeatherMinWrap, wrapped ? minimum : hidden);
    await _link.writeText(regWeatherTempMax, wrapped ? hidden : maximum);
    await _link.writeText(regWeatherMaxWrap, wrapped ? maximum : hidden);
    await _link.writeText(regWeatherHumidity, wrapped ? hidden : humidity);
    await _link.writeText(
      regWeatherHumidityWrap,
      wrapped ? humidity : hidden,
    );
    await _link.writeText(regWeatherFeelsLike, wrapped ? hidden : feels);
    await _link.writeText(regWeatherFeelsWrap, wrapped ? feels : hidden);
    await _link.writeText(regWeatherSunrise, wrapped ? hidden : sunrise);
    await _link.writeText(
      regWeatherSunriseWrap,
      wrapped ? sunrise : hidden,
    );
    await _link.writeText(regWeatherSunset, wrapped ? hidden : sunset);
    await _link.writeText(regWeatherSunsetWrap, wrapped ? sunset : hidden);
  }

  Future<bool> _climateWrapReady() async {
    final known = _deviceHasClimateWrap;
    if (known != null) {
      return known;
    }
    try {
      await _link.writeNumbers(
        [const RegisterValue(regClimateWrap, 0)],
        timeout: const Duration(milliseconds: 400),
        retries: 0,
      );
      _deviceHasClimateWrap = true;
    } catch (_) {
      _deviceHasClimateWrap = false;
      _log(
        'A minitela ainda não confirmou o layout de cidade em duas linhas. '
        'O clima foi enviado no layout compacto.',
      );
    }
    return _deviceHasClimateWrap!;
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
    _powerTimer?.cancel();
    _cycleTimer?.cancel();
    unawaited(_link.close());
  }
}

final metricsProvider = Provider<SystemMetrics>((ref) => SystemMetrics());

final hostPowerProvider = Provider<HostPowerMonitor>((ref) {
  final monitor = HostPowerMonitor();
  ref.onDispose(monitor.dispose);
  return monitor;
});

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
