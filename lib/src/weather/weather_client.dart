import 'package:dio/dio.dart';

import '../config/env.dart';
import '../net/tls.dart';

class WeatherNow {
  const WeatherNow({
    required this.place,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.temperature,
    required this.feelsLike,
    required this.tempMin,
    required this.tempMax,
    required this.humidity,
    required this.description,
    required this.weatherMain,
    required this.weatherId,
    required this.windSpeed,
    required this.timezone,
    this.sunrise,
    this.sunset,
  });

  final String place;
  final String city;
  final double latitude;
  final double longitude;
  final double temperature;
  final double feelsLike;
  final double tempMin;
  final double tempMax;
  final int humidity;
  final String description;
  final String weatherMain;
  final int weatherId;
  final double windSpeed;
  final int timezone;
  final DateTime? sunrise;
  final DateTime? sunset;
}

class WeatherException implements Exception {
  WeatherException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Intervalo pedido para a consulta simples do tempo atual.
const weatherRefreshInterval = Duration(hours: 1);

class WeatherClient {
  WeatherClient({Dio? dio}) : _dio = dio ?? createDio();

  final Dio _dio;

  Future<WeatherNow> fetch(
    AppEnv env, {
    String? city,
    String? state,
    String? country,
  }) async {
    if (!env.hasApiKey) {
      throw WeatherException(
        'Preencha OPENWEATHER_API_KEY no arquivo .env.',
      );
    }
    final placeCity = (city ?? env.city).trim();
    final placeState = (state ?? env.state).trim();
    final placeCountry = (country ?? env.country).trim();
    if (placeCity.isEmpty) {
      throw WeatherException('Informe a cidade para buscar o clima.');
    }

    final query = cityQuery(
      city: placeCity,
      state: placeState,
      country: placeCountry,
    );
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://api.openweathermap.org/data/2.5/weather',
        queryParameters: {
          'q': query,
          'units': 'metric',
          'lang': 'pt_br',
          'appid': env.openWeatherApiKey,
        },
      );
      return parseCurrentWeather(response.data ?? {}, query);
    } on DioException catch (error) {
      throw WeatherException(_dioMessage(error, query));
    }
  }
}

/// Monta o parâmetro `q` da Current Weather API 2.5.
/// O código de estado só entra nos EUA; nos demais países a API espera cidade,país.
String cityQuery({
  required String city,
  required String state,
  required String country,
}) {
  final parts = <String>[city];
  if (country.toUpperCase() == 'US' && state.isNotEmpty) {
    parts.add(state);
  }
  if (country.isNotEmpty) {
    parts.add(country);
  }
  return parts.join(',');
}

WeatherNow parseCurrentWeather(
    Map<String, dynamic> json, String fallbackPlace) {
  final main = json['main'];
  if (main is! Map) {
    throw WeatherException('A API de clima não devolveu a leitura atual.');
  }
  var description = '';
  var weatherMain = '';
  var weatherId = 0;
  switch (json['weather']) {
    case [final Map first, ...]:
      description = '${first['description'] ?? ''}';
      weatherMain = '${first['main'] ?? ''}';
      weatherId = _asInt(first['id']);
    default:
      break;
  }
  final coord = json['coord'];
  final wind = json['wind'];
  final name = '${json['name'] ?? fallbackPlace}'.trim();
  final country = switch (json['sys']) {
    final Map sys => '${sys['country'] ?? ''}',
    _ => '',
  };
  final place = [
    if (name.isNotEmpty) name,
    if (country.trim().isNotEmpty) country.trim(),
  ].join(', ');
  final temperature = _asDouble(main['temp']) ?? 0;
  final timezone = _asInt(json['timezone']);
  final (sunriseUnix, sunsetUnix) = switch (json['sys']) {
    {'sunrise': final sunrise, 'sunset': final sunset} => (
        _asInt(sunrise),
        _asInt(sunset),
      ),
    _ => (0, 0),
  };
  return WeatherNow(
    place: place.isEmpty ? fallbackPlace : place,
    city: name.isEmpty ? fallbackPlace : name,
    latitude: coord is Map ? _asDouble(coord['lat']) ?? 0 : 0,
    longitude: coord is Map ? _asDouble(coord['lon']) ?? 0 : 0,
    temperature: temperature,
    feelsLike: _asDouble(main['feels_like']) ?? 0,
    tempMin: _asDouble(main['temp_min']) ?? temperature,
    tempMax: _asDouble(main['temp_max']) ?? temperature,
    humidity: _asInt(main['humidity']),
    description: description,
    weatherMain: weatherMain,
    weatherId: weatherId,
    windSpeed: wind is Map ? _asDouble(wind['speed']) ?? 0 : 0,
    timezone: timezone,
    sunrise: climateLocalTime(sunriseUnix, timezone),
    sunset: climateLocalTime(sunsetUnix, timezone),
  );
}

/// Converte o unix UTC da API para o horário local da cidade.
DateTime? climateLocalTime(int unixUtc, int timezoneSeconds) {
  if (unixUtc <= 0) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch(
    (unixUtc + timezoneSeconds) * 1000,
    isUtc: true,
  );
}

double? _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse('$value');
}

int _asInt(Object? value) {
  if (value is num) {
    return value.round();
  }
  return int.tryParse('$value') ?? 0;
}

String _dioMessage(DioException error, String query) {
  final status = error.response?.statusCode;
  if (status == 401) {
    return 'A chave da OpenWeatherMap foi recusada.';
  }
  if (status == 404) {
    return 'A OpenWeatherMap não encontrou $query.';
  }
  if (status != null) {
    return 'A API de clima respondeu HTTP $status.';
  }
  return 'Não foi possível consultar a API de clima.';
}
