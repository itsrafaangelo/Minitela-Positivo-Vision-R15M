import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/config/env.dart';

void main() {
  test('lê chave, cidade e ignora comentários', () {
    const contents = '''
# comentário
OPENWEATHER_API_KEY=abc123
WEATHER_CITY="São Paulo"
WEATHER_STATE=SP
WEATHER_COUNTRY=BR
''';
    final env = AppEnv.fromMap(parseEnv(contents));
    expect(env.openWeatherApiKey, 'abc123');
    expect(env.city, 'São Paulo');
    expect(env.state, 'SP');
    expect(env.country, 'BR');
    expect(env.hasApiKey, isTrue);
  });

  test('marca a chave como ausente quando o valor está vazio', () {
    final env = AppEnv.fromMap(parseEnv('OPENWEATHER_API_KEY=\n'));
    expect(env.hasApiKey, isFalse);
  });
}
