import 'dart:io';

/// Lê um arquivo `.env` no formato `CHAVE=valor`.
Map<String, String> parseEnv(String contents) {
  final values = <String, String>{};
  for (final raw in contents.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) {
      continue;
    }
    final separator = line.indexOf('=');
    if (separator <= 0) {
      continue;
    }
    final key = line.substring(0, separator).trim();
    var value = line.substring(separator + 1).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    }
    values[key] = value;
  }
  return values;
}

/// Procura o `.env` na pasta atual, ao lado do executável e nos pais imediatos.
Future<Map<String, String>> loadEnvFile({List<String>? searchPaths}) async {
  final paths = searchPaths ?? _defaultEnvPaths();
  for (final path in paths) {
    final file = File(path);
    if (await file.exists()) {
      return parseEnv(await file.readAsString());
    }
  }
  return {};
}

List<String> _defaultEnvPaths() {
  final paths = <String>['.env'];
  final executableDir = File(Platform.resolvedExecutable).parent.path;
  paths.add('$executableDir/.env');
  var directory = Directory.current;
  for (var i = 0; i < 4; i++) {
    paths.add('${directory.path}/.env');
    final parent = directory.parent;
    if (parent.path == directory.path) {
      break;
    }
    directory = parent;
  }
  return paths;
}

class AppEnv {
  const AppEnv({
    required this.openWeatherApiKey,
    required this.city,
    required this.state,
    required this.country,
  });

  final String openWeatherApiKey;
  final String city;
  final String state;
  final String country;

  bool get hasApiKey => openWeatherApiKey.trim().isNotEmpty;

  factory AppEnv.fromMap(Map<String, String> values) {
    return AppEnv(
      openWeatherApiKey: values['OPENWEATHER_API_KEY'] ?? '',
      city: values['WEATHER_CITY'] ?? '',
      state: values['WEATHER_STATE'] ?? '',
      country: values['WEATHER_COUNTRY'] ?? 'BR',
    );
  }
}
