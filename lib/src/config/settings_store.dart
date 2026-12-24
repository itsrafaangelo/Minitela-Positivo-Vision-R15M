import 'dart:convert';
import 'dart:io';

/// Preferências do usuário gravadas no armazenamento local.
class AppSettings {
  const AppSettings({
    this.apiKey = '',
    this.city = '',
    this.state = '',
    this.country = '',
    this.apiPromptSeen = false,
    this.autostartPromptSeen = false,
  });

  final String apiKey;
  final String city;
  final String state;
  final String country;
  final bool apiPromptSeen;
  final bool autostartPromptSeen;

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  AppSettings copyWith({
    String? apiKey,
    String? city,
    String? state,
    String? country,
    bool? apiPromptSeen,
    bool? autostartPromptSeen,
  }) {
    return AppSettings(
      apiKey: apiKey ?? this.apiKey,
      city: city ?? this.city,
      state: state ?? this.state,
      country: country ?? this.country,
      apiPromptSeen: apiPromptSeen ?? this.apiPromptSeen,
      autostartPromptSeen: autostartPromptSeen ?? this.autostartPromptSeen,
    );
  }

  Map<String, Object> toJson() => {
        'apiKey': apiKey,
        'city': city,
        'state': state,
        'country': country,
        'apiPromptSeen': apiPromptSeen,
        'autostartPromptSeen': autostartPromptSeen,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      apiKey: json['apiKey'] is String ? json['apiKey'] as String : '',
      city: json['city'] is String ? json['city'] as String : '',
      state: json['state'] is String ? json['state'] as String : '',
      country: json['country'] is String ? json['country'] as String : '',
      apiPromptSeen: json['apiPromptSeen'] == true,
      autostartPromptSeen: json['autostartPromptSeen'] == true,
    );
  }
}

/// Arquivo de configuração no diretório do usuário, no Linux e no Windows.
File defaultSettingsFile() {
  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    final base = (appData != null && appData.isNotEmpty)
        ? appData
        : Directory.current.path;
    return File('$base${Platform.pathSeparator}minitela'
        '${Platform.pathSeparator}settings.json');
  }
  final xdg = Platform.environment['XDG_CONFIG_HOME'];
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  final base = (xdg != null && xdg.isNotEmpty) ? xdg : '$home/.config';
  return File('$base/minitela/settings.json');
}

class SettingsStore {
  SettingsStore({File? file}) : file = file ?? defaultSettingsFile();

  final File file;

  Future<AppSettings> load() async {
    if (!await file.exists()) {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const AppSettings();
  }

  Future<void> save(AppSettings settings) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(settings.toJson()),
    );
  }
}
