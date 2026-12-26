import 'dart:io';

import '../format.dart';
import '../project_root.dart';
import '../python.dart';
import '../serial/serial_port.dart';
import '../serial/serial_ports.dart';
import 'acf_flash.dart';
import 'acf_store.dart';
import 'gif_store.dart';

const _acfCompressPasses = <({int maxBytes, int maxFrames})>[
  (maxBytes: gifMaxBytes, maxFrames: gifMaxFrames),
  (maxBytes: 900000, maxFrames: 32),
  (maxBytes: 600000, maxFrames: 24),
  (maxBytes: 400000, maxFrames: 16),
];

abstract class GifApply {
  Future<List<int>> load();

  Future<int> firmwareVersion();

  Future<int> bumpFirmwareVersion();

  Future<bool> matchesDevice({
    required String port,
    required List<int> data,
  });

  Future<List<int>> compile({
    void Function(int percent)? onProgress,
  });

  Future<void> flash({
    required String port,
    required List<int> data,
    void Function(int percent)? onProgress,
  });
}

class ProjectGifApply implements GifApply {
  ProjectGifApply({
    Directory? root,
    GifStore? store,
    AcfFlash? flash,
    AcfStore? acfStore,
  })  : root = root ?? findProjectRoot(),
        store = store ?? GifStore(root: root ?? findProjectRoot()),
        acfFlash = flash ?? AcfFlash(),
        acfStore = acfStore ?? AcfStore(root: root ?? findProjectRoot());

  final Directory root;
  final GifStore store;
  final AcfFlash acfFlash;
  final AcfStore acfStore;

  @override
  Future<List<int>> load() => acfStore.load();

  @override
  Future<int> firmwareVersion() => acfStore.firmwareVersion();

  @override
  Future<int> bumpFirmwareVersion() => acfStore.bumpFirmwareVersion();

  @override
  Future<bool> matchesDevice({
    required String port,
    required List<int> data,
  }) async {
    final status = await acfFlash.readStatus(port);
    return status.fileId == acfFileId(padAcf(data, size: texturePadSize));
  }

  @override
  Future<List<int>> compile({
    void Function(int percent)? onProgress,
  }) async {
    await store.ensureReady();
    await store.compressSlots();
    onProgress?.call(2);
    final prepare = File('${root.path}/tool/prepare_app_assets.py');
    if (!await prepare.exists()) {
      throw AppException('O script de compilação do ACF não foi encontrado.');
    }
    for (var pass = 0; pass < _acfCompressPasses.length; pass++) {
      if (pass > 0) {
        final step = _acfCompressPasses[pass];
        await store.compressSlots(
          maxBytes: step.maxBytes,
          maxFrames: step.maxFrames,
        );
      }
      final compiled = await runPython(
        [prepare.path],
        workingDirectory: root.path,
        environment: {
          ...Platform.environment,
          'MINITELA_GIF_DIR': store.gifDir.path,
        },
      );
      if (compiled.exitCode != 0) {
        throw AppException(
          'A compilação do ACF falhou: ${compiled.stderr}'.trim(),
        );
      }
      final acf = File('${root.path}/assets/acf/Texture.acf');
      if (!await acf.exists()) {
        throw AppException('A compilação não gerou o Texture.acf.');
      }
      final size = await acf.length();
      if (size <= maxAcfBytes) {
        onProgress?.call(40);
        final data = await acfStore.load();
        await acfStore.save(data);
        await acfStore.saveFirmwareVersion(await acfStore.firmwareVersion());
        return data;
      }
    }
    throw AppException(
      'O Texture.acf passou do tamanho máximo da flash da minitela.',
    );
  }

  @override
  Future<void> flash({
    required String port,
    required List<int> data,
    void Function(int percent)? onProgress,
  }) async {
    await acfFlash.writeTexture(
      port: port,
      data: data,
      onProgress: (percent) {
        onProgress?.call(40 + (percent * 0.6).floor());
      },
    );
    onProgress?.call(100);
  }
}

String? newestAcmPort(List<String> ports, {bool readyOnly = false}) {
  bool usable(String port) => !readyOnly || serialPortReady(port);
  final acm =
      ports.where((port) => port.contains('ttyACM') && usable(port)).toList();
  if (acm.isEmpty) {
    final fallback = ports.where(usable).toList();
    return fallback.isEmpty ? null : fallback.first;
  }
  acm.sort((a, b) {
    final left =
        File(a).existsSync() ? File(a).statSync().modified : DateTime(0);
    final right =
        File(b).existsSync() ? File(b).statSync().modified : DateTime(0);
    return right.compareTo(left);
  });
  return acm.first;
}

Future<String> waitForMinitelaPort({
  List<String> Function()? listPorts,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final list = listPorts ?? listSerialPorts;
  final deadline = DateTime.now().add(timeout);
  String? fallback;
  while (DateTime.now().isBefore(deadline)) {
    final ports = list();
    final ready = newestAcmPort(ports, readyOnly: true);
    if (ready != null) {
      return ready;
    }
    fallback = newestAcmPort(ports) ?? fallback;
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
  if (fallback != null) {
    return fallback;
  }
  throw AppException('A minitela não voltou a aparecer depois da gravação.');
}
