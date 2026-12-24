import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/protocol/registers.dart';
import 'package:minitela/src/weather/weather_client.dart';

void main() {
  test('monta a consulta pelo nome da cidade e do país', () {
    expect(
      cityQuery(city: 'Maricá', state: 'RJ', country: 'BR'),
      'Maricá,BR',
    );
    expect(
      cityQuery(city: 'Austin', state: 'TX', country: 'US'),
      'Austin,TX,US',
    );
  });

  test('interpreta a resposta da Current Weather API 2.5', () {
    final weather = parseCurrentWeather(
      {
        'name': 'Maricá',
        'coord': {'lat': -22.9194, 'lon': -42.8186},
        'main': {
          'temp': 26.4,
          'feels_like': 28.1,
          'temp_min': 24.0,
          'temp_max': 28.2,
          'humidity': 74,
        },
        'wind': {'speed': 3.6},
        'weather': [
          {'id': 800, 'main': 'Clear', 'description': 'céu limpo'},
        ],
        'sys': {
          'country': 'BR',
          'sunrise': 1735719120,
          'sunset': 1735767660,
        },
        'timezone': -10800,
      },
      'Maricá,BR',
    );
    expect(weather.place, 'Maricá, BR');
    expect(weather.city, 'Maricá');
    expect(weather.temperature, 26.4);
    expect(weather.tempMin, 24.0);
    expect(weather.tempMax, 28.2);
    expect(weather.description, 'céu limpo');
    expect(weather.weatherMain, 'Clear');
    expect(weather.weatherId, 800);
    expect(weather.humidity, 74);
    expect(weather.windSpeed, 3.6);
    expect(weather.timezone, -10800);
    expect(climateClockLabel(weather.sunrise), '05:12');
    expect(climateClockLabel(weather.sunset), '18:41');
  });

  test('escolhe o ícone de clima da tela', () {
    expect(weatherIconType('Clear'), 0);
    expect(weatherIconType('Clear', night: true), 4);
    expect(weatherIconType('Clouds', id: 801), 1);
    expect(weatherIconType('Clouds', id: 803), 2);
    expect(weatherIconType('Clouds', id: 803, night: true), 5);
    expect(weatherIconType('Rain'), 3);
    expect(weatherIconType('Snow'), 6);
    expect(weatherIconType('Tornado'), 7);
    expect(weatherIconType('', id: 500), 3);
    expect(weatherIconType(''), 8);
    expect(
      climateIsNight(
        timezoneSeconds: -10800,
        sunrise: DateTime.utc(2025, 1, 1, 5, 12),
        sunset: DateTime.utc(2025, 1, 1, 18, 41),
        nowUtc: DateTime.utc(2026, 12, 20, 16, 0),
      ),
      isFalse,
    );
    expect(
      climateIsNight(
        timezoneSeconds: -10800,
        sunrise: DateTime.utc(2025, 1, 1, 5, 12),
        sunset: DateTime.utc(2025, 1, 1, 18, 41),
        nowUtc: DateTime.utc(2026, 12, 20, 23, 0),
      ),
      isTrue,
    );
    expect(climateTempLabel(30.5), '30.5°');
    expect(climateFeelsLikeLabel(32.1), 'Sensação 32.1°');
    expect(climateHumidityLabel(81), 'Umidade 81%');
    expect(climateMinLabel(28.0), 'Mín 28.0°');
    expect(climateMaxLabel(31.4), 'Máx 31.4°');
    expect(
      climateSunriseLabel(DateTime.utc(2025, 1, 1, 5, 12)),
      'Nascer 05:12',
    );
    expect(
      climateSunsetLabel(DateTime.utc(2025, 1, 1, 18, 41)),
      'Pôr 18:41',
    );
    expect(climateSunriseLabel(null), 'Nascer --:--');
    expect(climateCityLines('Maricá'), ['Maricá']);
    expect(climateCityWraps('Maricá'), isFalse);
    expect(climateCityLines('São João da Boa Vista'), [
      'São João da',
      'Boa Vista',
    ]);
    expect(climateLayoutShift('São João da Boa Vista'), climateDetailShift);
  });

  test('consulta a Current Weather API 2.5 pelo nome da cidade', () async {
    late RequestOptions captured;
    final dio = Dio()
      ..httpClientAdapter = _CaptureAdapter(
        onFetch: (options) {
          captured = options;
          return _jsonResponse(200, {
            'name': 'Maricá',
            'coord': {'lat': -22.9194, 'lon': -42.8186},
            'main': {
              'temp': 25.0,
              'feels_like': 26.0,
              'humidity': 70,
            },
            'wind': {'speed': 2.5},
            'weather': [
              {'description': 'nuvens dispersas'},
            ],
            'sys': {'country': 'BR'},
          });
        },
      );

    final weather = await WeatherClient(dio: dio).fetch(
      apiKey: 'chave',
      city: 'Maricá',
      state: 'RJ',
      country: 'BR',
    );

    expect(captured.uri.path, '/data/2.5/weather');
    expect(captured.uri.queryParameters['q'], 'Maricá,BR');
    expect(captured.uri.queryParameters['units'], 'metric');
    expect(weather.place, 'Maricá, BR');
    expect(weather.description, 'nuvens dispersas');
  });

  test('pede a chave quando ela ainda não foi cadastrada', () async {
    expect(
      () => WeatherClient(dio: Dio()).fetch(
        apiKey: '',
        city: 'Maricá',
        state: 'RJ',
        country: 'BR',
      ),
      throwsA(isA<WeatherException>()),
    );
  });
}

ResponseBody _jsonResponse(int status, Object body) {
  return ResponseBody.fromBytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _CaptureAdapter implements HttpClientAdapter {
  _CaptureAdapter({required this.onFetch});

  final ResponseBody Function(RequestOptions options) onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return onFetch(options);
  }

  @override
  void close({bool force = false}) {}
}
