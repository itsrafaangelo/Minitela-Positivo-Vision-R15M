import '../metrics/system_metrics.dart';
import '../protocol/registers.dart';
import '../weather/weather_client.dart';

class MinitelaView {
  const MinitelaView({
    this.ports = const [],
    this.selectedPort,
    this.connectedPort,
    this.snapshot,
    this.busy = false,
    this.inDialout = true,
    this.brightness = 80,
    this.appliedBrightness = 80,
    this.powerSaveLabel,
    this.page = pageSystemDetail,
    this.error,
    this.networkOverride = '',
    this.log = const [],
    this.loading = true,
    this.noteText = '',
    this.weather,
    this.gifPaths = const ['', '', ''],
    this.gifEmpty = const [false, false, false],
    this.gifCycleEnabled = false,
    this.gifCycleSeconds = 8,
    this.gifCycleSlots = const [true, true, true],
    this.gifDirty = false,
    this.gifRevision = 0,
    this.flashProgress,
    this.rxRateLabel = '0 B/s',
    this.txRateLabel = '0 B/s',
  });

  final List<String> ports;
  final String? selectedPort;
  final String? connectedPort;
  final MachineSnapshot? snapshot;
  final bool busy;
  final bool inDialout;
  final int brightness;
  final int appliedBrightness;
  final String? powerSaveLabel;
  final int page;
  final String? error;
  final String networkOverride;
  final List<String> log;
  final bool loading;
  final String noteText;
  final WeatherNow? weather;
  final List<String> gifPaths;
  final List<bool> gifEmpty;
  final bool gifCycleEnabled;
  final int gifCycleSeconds;
  final List<bool> gifCycleSlots;
  final bool gifDirty;
  final int gifRevision;
  final int? flashProgress;
  final String rxRateLabel;
  final String txRateLabel;

  bool get connected => connectedPort != null;

  String get wifiLabel {
    final machine = snapshot;
    if (networkOverride.isNotEmpty) {
      return networkOverride;
    }
    if (machine == null) {
      return '—';
    }
    if (machine.ssid.isNotEmpty) {
      return machine.ssid;
    }
    return 'Desconectado';
  }

  String? gifPathForPage(int page) {
    final index = switch (page) {
      pageGif1 => 0,
      pageGif2 => 1,
      pageGif3 => 2,
      _ => -1,
    };
    if (index < 0 || index >= gifPaths.length) {
      return null;
    }
    final path = gifPaths[index];
    return path.isEmpty ? null : path;
  }

  bool gifSlotEmpty(int page) {
    final index = switch (page) {
      pageGif1 => 0,
      pageGif2 => 1,
      pageGif3 => 2,
      _ => -1,
    };
    if (index < 0 || index >= gifEmpty.length) {
      return true;
    }
    return gifEmpty[index];
  }

  MinitelaView copyWith({
    List<String>? ports,
    Object? selectedPort = _keep,
    Object? connectedPort = _keep,
    Object? snapshot = _keep,
    bool? busy,
    bool? inDialout,
    int? brightness,
    int? appliedBrightness,
    Object? powerSaveLabel = _keep,
    int? page,
    Object? error = _keep,
    String? networkOverride,
    List<String>? log,
    bool? loading,
    String? noteText,
    Object? weather = _keep,
    List<String>? gifPaths,
    List<bool>? gifEmpty,
    bool? gifCycleEnabled,
    int? gifCycleSeconds,
    List<bool>? gifCycleSlots,
    bool? gifDirty,
    int? gifRevision,
    Object? flashProgress = _keep,
    String? rxRateLabel,
    String? txRateLabel,
  }) {
    return MinitelaView(
      ports: ports ?? this.ports,
      selectedPort: identical(selectedPort, _keep)
          ? this.selectedPort
          : selectedPort as String?,
      connectedPort: identical(connectedPort, _keep)
          ? this.connectedPort
          : connectedPort as String?,
      snapshot: identical(snapshot, _keep)
          ? this.snapshot
          : snapshot as MachineSnapshot?,
      busy: busy ?? this.busy,
      inDialout: inDialout ?? this.inDialout,
      brightness: brightness ?? this.brightness,
      appliedBrightness: appliedBrightness ?? this.appliedBrightness,
      powerSaveLabel: identical(powerSaveLabel, _keep)
          ? this.powerSaveLabel
          : powerSaveLabel as String?,
      page: page ?? this.page,
      error: identical(error, _keep) ? this.error : error as String?,
      networkOverride: networkOverride ?? this.networkOverride,
      log: log ?? this.log,
      loading: loading ?? this.loading,
      noteText: noteText ?? this.noteText,
      weather:
          identical(weather, _keep) ? this.weather : weather as WeatherNow?,
      gifPaths: gifPaths ?? this.gifPaths,
      gifEmpty: gifEmpty ?? this.gifEmpty,
      gifCycleEnabled: gifCycleEnabled ?? this.gifCycleEnabled,
      gifCycleSeconds: gifCycleSeconds ?? this.gifCycleSeconds,
      gifCycleSlots: gifCycleSlots ?? this.gifCycleSlots,
      gifDirty: gifDirty ?? this.gifDirty,
      gifRevision: gifRevision ?? this.gifRevision,
      flashProgress: identical(flashProgress, _keep)
          ? this.flashProgress
          : flashProgress as int?,
      rxRateLabel: rxRateLabel ?? this.rxRateLabel,
      txRateLabel: txRateLabel ?? this.txRateLabel,
    );
  }
}

const _keep = Object();
