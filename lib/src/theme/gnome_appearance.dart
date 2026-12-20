import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cores de realce do GNOME 47+, iguais às do libadwaita 1.10.
const gnomeAccentColors = <String, Color>{
  'blue': Color(0xFF3584E4),
  'teal': Color(0xFF2190A4),
  'green': Color(0xFF3A944A),
  'yellow': Color(0xFFC88800),
  'orange': Color(0xFFED5B00),
  'red': Color(0xFFE62D42),
  'pink': Color(0xFFD56199),
  'purple': Color(0xFF9141AC),
  'slate': Color(0xFF6F8396),
};

const gnomeDefaultAccent = 'blue';

class GnomeAppearance {
  const GnomeAppearance({
    required this.accentName,
    required this.accent,
    required this.brightness,
  });

  final String accentName;
  final Color accent;
  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  static GnomeAppearance fallback({Brightness brightness = Brightness.dark}) {
    return GnomeAppearance.fromSettings(
      accentName: gnomeDefaultAccent,
      colorScheme:
          brightness == Brightness.dark ? 'prefer-dark' : 'prefer-light',
    );
  }

  static GnomeAppearance fromSettings({
    required String accentName,
    required String colorScheme,
    Brightness fallbackBrightness = Brightness.light,
  }) {
    final name = gnomeAccentColors.containsKey(accentName)
        ? accentName
        : gnomeDefaultAccent;
    return GnomeAppearance(
      accentName: name,
      accent: gnomeAccentColors[name]!,
      brightness:
          brightnessForScheme(colorScheme, fallback: fallbackBrightness),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is GnomeAppearance &&
        other.accentName == accentName &&
        other.accent == accent &&
        other.brightness == brightness;
  }

  @override
  int get hashCode => Object.hash(accentName, accent, brightness);
}

Brightness brightnessForScheme(
  String colorScheme, {
  Brightness fallback = Brightness.light,
}) {
  switch (colorScheme) {
    case 'prefer-dark':
      return Brightness.dark;
    case 'prefer-light':
      return Brightness.light;
    default:
      return fallback;
  }
}

String parseGsettingsValue(String raw) {
  final value = raw.trim();
  if (value.length >= 2 && value.startsWith("'") && value.endsWith("'")) {
    return value.substring(1, value.length - 1);
  }
  return value;
}

bool isGnomeAppearanceChange(String line) {
  return line.startsWith('accent-color:') || line.startsWith('color-scheme:');
}

/// No Windows não há GNOME. A cor de destaque do sistema entra no lugar do
/// realce, e as superfícies continuam as do Adwaita.
Future<GnomeAppearance> windowsAppearance({
  required Brightness brightness,
}) async {
  final accent = await _windowsAccent();
  final scheme = await _windowsColorScheme(brightness);
  if (accent == null) {
    return GnomeAppearance.fromSettings(
      accentName: gnomeDefaultAccent,
      colorScheme: scheme,
      fallbackBrightness: brightness,
    );
  }
  return GnomeAppearance(
    accentName: nearestGnomeAccent(accent),
    accent: accent,
    brightness: brightnessForScheme(scheme, fallback: brightness),
  );
}

String nearestGnomeAccent(Color color) {
  var best = gnomeDefaultAccent;
  var bestDistance = 1 << 30;
  gnomeAccentColors.forEach((name, candidate) {
    final distance = _colorDistance(color, candidate);
    if (distance < bestDistance) {
      best = name;
      bestDistance = distance;
    }
  });
  return best;
}

int _colorDistance(Color a, Color b) {
  final dr = a.red - b.red;
  final dg = a.green - b.green;
  final db = a.blue - b.blue;
  return dr * dr + dg * dg + db * db;
}

Future<Color?> _windowsAccent() async {
  try {
    final result = await Process.run('reg', [
      'query',
      r'HKCU\Software\Microsoft\Windows\DWM',
      '/v',
      'AccentColor',
    ]);
    if (result.exitCode != 0) {
      return null;
    }
    final match = RegExp(r'0x([0-9a-fA-F]+)').firstMatch('${result.stdout}');
    if (match == null) {
      return null;
    }
    final value = int.parse(match.group(1)!, radix: 16);
    final blue = (value >> 16) & 0xFF;
    final green = (value >> 8) & 0xFF;
    final red = value & 0xFF;
    return Color.fromARGB(255, red, green, blue);
  } catch (_) {
    return null;
  }
}

Future<String> _windowsColorScheme(Brightness fallback) async {
  try {
    final result = await Process.run('reg', [
      'query',
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize',
      '/v',
      'AppsUseLightTheme',
    ]);
    if (result.exitCode == 0) {
      final match = RegExp(r'0x([0-9a-fA-F]+)').firstMatch('${result.stdout}');
      if (match != null) {
        final light = int.parse(match.group(1)!, radix: 16) != 0;
        return light ? 'prefer-light' : 'prefer-dark';
      }
    }
  } catch (_) {}
  return fallback == Brightness.dark ? 'prefer-dark' : 'prefer-light';
}

abstract class GnomeAppearanceSource {
  Future<GnomeAppearance> read();

  Stream<void> get changes;
}

class SystemGnomeAppearanceSource implements GnomeAppearanceSource {
  SystemGnomeAppearanceSource();

  final StreamController<void> _changes = StreamController<void>.broadcast();
  Process? _monitor;
  StreamSubscription<String>? _subscription;
  Timer? _poll;
  bool _watching = false;

  @override
  Stream<void> get changes {
    unawaited(_ensureWatching());
    return _changes.stream;
  }

  @override
  Future<GnomeAppearance> read() async {
    final brightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (Platform.isLinux) {
      final accent = await _gsettings('accent-color');
      final scheme = await _gsettings('color-scheme');
      if (accent != null || scheme != null) {
        return GnomeAppearance.fromSettings(
          accentName: accent ?? gnomeDefaultAccent,
          colorScheme: scheme ?? 'default',
          fallbackBrightness: brightness,
        );
      }
    }
    if (Platform.isWindows) {
      return windowsAppearance(brightness: brightness);
    }
    return GnomeAppearance.fallback(brightness: brightness);
  }

  Future<void> dispose() async {
    _poll?.cancel();
    _poll = null;
    await _subscription?.cancel();
    _subscription = null;
    _monitor?.kill();
    _monitor = null;
    await _changes.close();
  }

  Future<void> _ensureWatching() async {
    if (_watching || !Platform.isLinux) {
      return;
    }
    _watching = true;
    _poll = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_changes.isClosed) {
        _changes.add(null);
      }
    });
    try {
      final process = await Process.start('gsettings', [
        'monitor',
        'org.gnome.desktop.interface',
      ]);
      _monitor = process;
      _subscription = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (isGnomeAppearanceChange(line) && !_changes.isClosed) {
          _changes.add(null);
        }
      });
    } catch (_) {
      _watching = false;
    }
  }

  Future<String?> _gsettings(String key) async {
    try {
      final result = await Process.run('gsettings', [
        'get',
        'org.gnome.desktop.interface',
        key,
      ]);
      if (result.exitCode != 0) {
        return null;
      }
      final value = parseGsettingsValue('${result.stdout}');
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }
}

class GnomeAppearanceController extends StateNotifier<GnomeAppearance> {
  GnomeAppearanceController(this._source) : super(GnomeAppearance.fallback()) {
    unawaited(refresh());
    _subscription = _source.changes.listen((_) {
      unawaited(refresh());
    });
  }

  final GnomeAppearanceSource _source;
  StreamSubscription<void>? _subscription;

  Future<void> refresh() async {
    try {
      final next = await _source.read();
      if (mounted && next != state) {
        state = next;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    final source = _source;
    if (source is SystemGnomeAppearanceSource) {
      unawaited(source.dispose());
    }
    super.dispose();
  }
}

final gnomeAppearanceSourceProvider = Provider<GnomeAppearanceSource>((ref) {
  return SystemGnomeAppearanceSource();
});

final gnomeAppearanceProvider =
    StateNotifierProvider<GnomeAppearanceController, GnomeAppearance>((ref) {
  return GnomeAppearanceController(ref.watch(gnomeAppearanceSourceProvider));
});
