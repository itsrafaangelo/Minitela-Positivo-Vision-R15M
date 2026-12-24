import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../format.dart';
import '../project_root.dart';
import '../python.dart';

const gifSlotCount = 3;
const gifFactoryNames = <String>[
  '1i1h1e37393671471.gif',
  '1h1k1e37393671464.gif',
  '1h1m1e37393671466.gif',
];

/// Maior GIF de fábrica aceito pela minitela.
const gifMaxBytes = 1450785;

/// Maior quantidade de quadros de um GIF de fábrica.
const gifMaxFrames = 44;

class GifCycleSettings {
  const GifCycleSettings({
    this.enabled = false,
    this.seconds = 8,
    this.slots = const [true, true, true],
  });

  final bool enabled;
  final int seconds;
  final List<bool> slots;

  GifCycleSettings copyWith({
    bool? enabled,
    int? seconds,
    List<bool>? slots,
  }) {
    return GifCycleSettings(
      enabled: enabled ?? this.enabled,
      seconds: seconds ?? this.seconds,
      slots: slots ?? this.slots,
    );
  }

  Map<String, Object> toJson() => {
        'enabled': enabled,
        'seconds': seconds,
        'slots': slots,
      };

  factory GifCycleSettings.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'];
    final slots = <bool>[
      for (var i = 0; i < gifSlotCount; i++)
        rawSlots is List && i < rawSlots.length ? rawSlots[i] == true : true,
    ];
    final seconds = json['seconds'];
    return GifCycleSettings(
      enabled: json['enabled'] == true,
      seconds: seconds is int ? seconds.clamp(3, 30) : 8,
      slots: slots,
    );
  }
}

class GifStore {
  GifStore({Directory? root}) : root = root ?? findProjectRoot();

  final Directory root;

  Directory get gifDir => Directory('${root.path}/assets/gifs');

  String slotPath(int index) => '${gifDir.path}/slot-${index + 1}.gif';

  String emptyMarker(int index) => '${gifDir.path}/slot-${index + 1}.empty';

  File get cycleFile => File('${gifDir.path}/cycle.json');

  List<String> slotPaths() => [
        for (var i = 0; i < gifSlotCount; i++) slotPath(i),
      ];

  List<bool> emptyFlags() => [
        for (var i = 0; i < gifSlotCount; i++) isEmpty(i),
      ];

  bool isEmpty(int index) {
    _checkIndex(index);
    return File(emptyMarker(index)).existsSync() ||
        !File(slotPath(index)).existsSync();
  }

  Future<void> ensureReady() async {
    await gifDir.create(recursive: true);
    for (var i = 0; i < gifSlotCount; i++) {
      final dest = File(slotPath(i));
      if (await dest.exists()) {
        continue;
      }
      final factory =
          File('${root.path}/ahmi/factory/file/${gifFactoryNames[i]}');
      if (await factory.exists()) {
        await convert(factory.path, dest.path);
        await _setEmpty(i, false);
      } else {
        await clear(i);
      }
    }
  }

  Future<void> importFile(int index, String source) async {
    _checkIndex(index);
    await convert(source, slotPath(index));
    await _setEmpty(index, false);
  }

  Future<void> clear(int index) async {
    _checkIndex(index);
    await gifDir.create(recursive: true);
    await _runConvert(['--empty', slotPath(index)]);
    await _setEmpty(index, true);
  }

  Future<GifCycleSettings> loadCycle() async {
    if (!await cycleFile.exists()) {
      return const GifCycleSettings();
    }
    try {
      final decoded = jsonDecode(await cycleFile.readAsString());
      if (decoded is Map<String, dynamic>) {
        return GifCycleSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const GifCycleSettings();
  }

  Future<void> saveCycle(GifCycleSettings settings) async {
    await gifDir.create(recursive: true);
    await cycleFile.writeAsString(jsonEncode(settings.toJson()));
  }

  Future<void> convert(
    String source,
    String dest, {
    int maxBytes = gifMaxBytes,
    int maxFrames = gifMaxFrames,
  }) async {
    await _runConvert([
      dest,
      source,
      '--max-bytes',
      '$maxBytes',
      '--max-frames',
      '$maxFrames',
    ]);
    await ensureWithinLimit(dest, maxBytes: maxBytes);
  }

  Future<void> ensureWithinLimit(
    String path, {
    int maxBytes = gifMaxBytes,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw AppException('O GIF convertido não foi encontrado.');
    }
    final size = await file.length();
    if (size > maxBytes) {
      throw AppException(
        'O arquivo tem $size bytes e passa do máximo de $maxBytes bytes da minitela.',
      );
    }
  }

  Future<void> compressSlots({
    int maxBytes = gifMaxBytes,
    int maxFrames = gifMaxFrames,
  }) async {
    for (var i = 0; i < gifSlotCount; i++) {
      if (isEmpty(i)) {
        continue;
      }
      final path = slotPath(i);
      await convert(path, path, maxBytes: maxBytes, maxFrames: maxFrames);
    }
  }

  Future<void> _setEmpty(int index, bool empty) async {
    final marker = File(emptyMarker(index));
    if (empty) {
      await marker.writeAsString('1');
    } else if (await marker.exists()) {
      await marker.delete();
    }
  }

  Future<void> _runConvert(List<String> args) async {
    final script = File('${root.path}/tool/convert_gif_slot.py');
    if (!await script.exists()) {
      throw AppException('O conversor de GIF não foi encontrado.');
    }
    final result = await runPython(
      [script.path, ...args],
      workingDirectory: root.path,
    );
    if (result.exitCode != 0) {
      throw AppException(
        'Não foi possível converter o arquivo: ${result.stderr}'.trim(),
      );
    }
  }

  void _checkIndex(int index) {
    if (index < 0 || index >= gifSlotCount) {
      throw AppException('Slot de GIF inválido.');
    }
  }
}

Future<String?> pickGifOrImage() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['gif', 'png', 'jpg', 'jpeg', 'webp'],
    allowMultiple: false,
  );
  if (result == null || result.files.isEmpty) {
    return null;
  }
  return result.files.single.path;
}
