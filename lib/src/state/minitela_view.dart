import '../metrics/system_metrics.dart';
import '../protocol/registers.dart';

class MinitelaView {
  const MinitelaView({
    this.ports = const [],
    this.selectedPort,
    this.connectedPort,
    this.snapshot,
    this.busy = false,
    this.syncEnabled = true,
    this.inDialout = true,
    this.brightness = 80,
    this.page = pageWhatsApp,
    this.error,
    this.networkOverride = '',
    this.log = const [],
    this.loading = true,
  });

  final List<String> ports;
  final String? selectedPort;
  final String? connectedPort;
  final MachineSnapshot? snapshot;
  final bool busy;
  final bool syncEnabled;
  final bool inDialout;
  final int brightness;
  final int page;
  final String? error;
  final String networkOverride;
  final List<String> log;
  final bool loading;

  bool get connected => connectedPort != null;

  MinitelaView copyWith({
    List<String>? ports,
    Object? selectedPort = _keep,
    Object? connectedPort = _keep,
    Object? snapshot = _keep,
    bool? busy,
    bool? syncEnabled,
    bool? inDialout,
    int? brightness,
    int? page,
    Object? error = _keep,
    String? networkOverride,
    List<String>? log,
    bool? loading,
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
      syncEnabled: syncEnabled ?? this.syncEnabled,
      inDialout: inDialout ?? this.inDialout,
      brightness: brightness ?? this.brightness,
      page: page ?? this.page,
      error: identical(error, _keep) ? this.error : error as String?,
      networkOverride: networkOverride ?? this.networkOverride,
      log: log ?? this.log,
      loading: loading ?? this.loading,
    );
  }
}

const _keep = Object();
