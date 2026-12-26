import 'dart:io';

import '../format.dart';
import '../project_root.dart';
import 'acf_flash.dart';

/// Pasta local da flash. O ACF fica aqui e não entra no git.
Directory defaultFlashDir() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return Directory('${Directory.systemTemp.path}/minitela-flash');
  }
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return Directory('$appData\\minitela\\flash');
    }
  }
  final xdg = Platform.environment['XDG_DATA_HOME'];
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  final base = (xdg != null && xdg.isNotEmpty) ? xdg : '$home/.local/share';
  return Directory('$base/minitela/flash');
}

class AcfStore {
  AcfStore({
    Directory? root,
    Directory? flashDir,
  })  : root = root ?? findProjectRoot(),
        flashDir = flashDir ?? defaultFlashDir();

  final Directory root;
  final Directory flashDir;

  File get flashFile => File('${flashDir.path}/Texture.acf');

  File get versionFile => File('${flashDir.path}/firmware.version');

  File get assetAcf => File('${root.path}/assets/acf/Texture.acf');

  File get assetVersionFile => File('${root.path}/assets/acf/firmware.version');

  Future<List<int>> load() async {
    final source = _newestSource();
    if (source == null) {
      throw AppException(
        'Nenhum Texture.acf encontrado. A action do git gera o arquivo; '
        'no computador, rode python3 tool/prepare_app_assets.py ou baixe o artefato.',
      );
    }
    await flashDir.create(recursive: true);
    if (source.path != flashFile.path) {
      await source.copy(flashFile.path);
      await _copyVersionFrom(source.parent);
    }
    final bytes = await flashFile.readAsBytes();
    if (bytes.length < 100000) {
      throw AppException('O Texture.acf local está incompleto.');
    }
    return padAcf(bytes, size: texturePadSize);
  }

  Future<void> save(List<int> data) async {
    await flashDir.create(recursive: true);
    await flashFile.writeAsBytes(data, flush: true);
  }

  Future<int> firmwareVersion() async {
    await load();
    final stored = await _readVersion(versionFile);
    if (stored != null) {
      return stored;
    }
    final bundled = await _readVersion(assetVersionFile);
    final version = bundled ?? 1;
    await saveFirmwareVersion(version);
    return version;
  }

  Future<int> bumpFirmwareVersion() async {
    final next = (await firmwareVersion()) + 1;
    await saveFirmwareVersion(next);
    return next;
  }

  Future<void> saveFirmwareVersion(int version) async {
    await flashDir.create(recursive: true);
    await versionFile.writeAsString('$version\n', flush: true);
    final assets = assetVersionFile.parent;
    if (await assets.exists()) {
      await assetVersionFile.writeAsString('$version\n', flush: true);
    }
  }

  Future<void> _copyVersionFrom(Directory sourceDir) async {
    final source = File('${sourceDir.path}/firmware.version');
    final version =
        await _readVersion(source) ?? await _readVersion(assetVersionFile) ?? 1;
    await saveFirmwareVersion(version);
  }

  Future<int?> _readVersion(File file) async {
    if (!await file.exists()) {
      return null;
    }
    final text = (await file.readAsString()).trim();
    return int.tryParse(text);
  }

  File? _newestSource() {
    final candidates = <File>[
      File('${root.path}/assets/acf/Texture.acf'),
      flashFile,
      File(
        '${File(Platform.resolvedExecutable).parent.path}/data/flutter_assets/assets/acf/Texture.acf',
      ),
    ];
    File? newest;
    DateTime? newestAt;
    for (final file in candidates) {
      if (!file.existsSync() || file.lengthSync() < 100000) {
        continue;
      }
      final modified = file.statSync().modified;
      if (newest == null || modified.isAfter(newestAt!)) {
        newest = file;
        newestAt = modified;
      }
    }
    return newest;
  }
}
