import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/config/env.dart';
import 'package:minitela/src/device/screen_link.dart';
import 'package:minitela/src/metrics/system_metrics.dart';
import 'package:minitela/src/protocol/frame.dart';
import 'package:minitela/src/protocol/registers.dart';
import 'package:minitela/src/state/minitela_controller.dart';
import 'package:dio/dio.dart';
import 'package:minitela/src/theme/gnome_appearance.dart';
import 'package:minitela/src/ui/home_page.dart';
import 'package:minitela/src/ui/weather_card.dart';
import 'package:minitela/src/weather/weather_client.dart';

void main() {
  testWidgets('conecta na porta escolhida e troca a página', (tester) async {
    final link = _FakeLink();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(link),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Minitela'), findsOneWidget);
    expect(find.text('Desconectada'), findsOneWidget);
    final material = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(material.theme?.colorScheme.primary, const Color(0xFFE62D42));
    expect(material.theme?.brightness, Brightness.dark);

    await tester.tap(find.text('Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.opened, isTrue);
    expect(link.port, '/dev/ttyACM0');
    expect(find.text('Conectada'), findsOneWidget);
    expect(link.page, pageWhatsApp);
    expect(find.byKey(const Key('page-1')), findsOneWidget);
    expect(find.text('1 Sistema'), findsOneWidget);
    expect(find.text('4 Clima'), findsOneWidget);
    expect(find.text('10 Vazia'), findsOneWidget);

    final page = find.byKey(const Key('page-3'));
    await tester.ensureVisible(page);
    await tester.pump();
    await tester.tap(page);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.page, 3);

    final context = tester.element(find.text('Minitela'));
    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .tick();
    await tester.pump();

    expect(link.page, 3);
    expect(link.numbers.containsKey(regCurrentPage), isFalse);
    expect(link.texts[regBatteryPercent], '80%');
    expect(link.numbers[regBatteryIcon], batteryIconLevel(80));
    expect(link.texts[regWifiSsid], 'casa');
    expect(link.texts[regBluetoothName], 'Fone BT');
  });

  testWidgets('envia bateria, Wi-Fi e Bluetooth ao Monitor', (tester) async {
    final link = _FakeLink();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(link),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.text('Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final button = find.byKey(const Key('send-monitor'));
    await tester.scrollUntilVisible(
      button,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.texts[regBatteryPercent], '80%');
    expect(link.numbers[regBatteryIcon], batteryIconLevel(80));
    expect(link.texts[regWifiSsid], 'casa');
    expect(link.texts[regBluetoothName], 'Fone BT');
    expect(link.texts[regNetRxRate], '0 B/s');
    expect(link.texts[regNetTxRate], '0 B/s');
    expect(link.texts[regCpuDetail], '12%');
    expect(link.texts[regRamDetail], '12%');
    expect(link.numbers[regWifiStatus], 1);
    expect(link.numbers[regBluetoothStatus], 1);
    expect(link.page, pageMonitor);
  });

  testWidgets('escreve um texto na tela de Notas', (tester) async {
    final link = _FakeLink();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(link),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.text('Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final field = find.byKey(const Key('screen-text-field'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.enterText(field, 'Olá, minitela');
    await tester.pump();

    final button = find.byKey(const Key('write-screen-text'));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.texts[regReminderContent], 'Olá, minitela');
    expect(link.page, pageNotes);

    final logLine = find.textContaining('Texto na minitela: Olá, minitela');
    await tester.scrollUntilVisible(
      logLine,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(logLine, findsOneWidget);
  });

  testWidgets('mostra o cartão de clima', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(_FakeLink()),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final pageScroll = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    final weatherButton = find.byKey(const Key('weather-fetch'));
    await tester.scrollUntilVisible(
      weatherButton,
      300,
      scrollable: pageScroll.last,
    );
    await tester.ensureVisible(weatherButton);
    await tester.pump();
    expect(find.text('Clima'), findsOneWidget);
    expect(find.byKey(const Key('weather-country')), findsOneWidget);
    expect(find.byKey(const Key('weather-state')), findsOneWidget);
    expect(find.byKey(const Key('weather-city')), findsOneWidget);
    expect(weatherButton, findsOneWidget);
    expect(find.byKey(const Key('weather-send')), findsOneWidget);
  });

  testWidgets('busca o clima com cidade, estado e país digitados',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(_FakeLink()),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
          weatherClientProvider.overrideWithValue(_FakeWeather()),
          appEnvLoaderProvider.overrideWithValue(
            () async => const AppEnv(
              openWeatherApiKey: 'chave',
              city: 'Maricá',
              state: 'RJ',
              country: 'BR',
            ),
          ),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final pageScroll = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    final cityField = find.byKey(const Key('weather-city'));
    await tester.scrollUntilVisible(
      cityField,
      300,
      scrollable: pageScroll.last,
    );
    await tester.enterText(cityField, 'Maricá');
    await tester.enterText(find.byKey(const Key('weather-state')), 'RJ');
    await tester.enterText(find.byKey(const Key('weather-country')), 'BR');
    await tester.pump();

    final weatherButton = find.byKey(const Key('weather-fetch'));
    await tester.scrollUntilVisible(
      weatherButton,
      300,
      scrollable: pageScroll.last,
    );
    await tester.ensureVisible(weatherButton);
    await tester.pump();
    await tester.tap(weatherButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final weatherLine = find.textContaining('26.4 °C');
    await tester.scrollUntilVisible(
      weatherLine,
      300,
      scrollable: pageScroll.last,
    );
    expect(weatherLine, findsOneWidget);
    expect(find.text('Maricá, BR'), findsOneWidget);
    expect(find.textContaining('Sensação 28.1 °C'), findsOneWidget);
    expect(find.textContaining('Umidade 74%'), findsOneWidget);
    expect(find.textContaining('Mín 24.0 °C'), findsOneWidget);
    expect(find.textContaining('Máx 28.2 °C'), findsOneWidget);
    expect(find.textContaining('Nascer 05:12'), findsOneWidget);
    expect(find.textContaining('Pôr 18:41'), findsOneWidget);
  });

  testWidgets('envia cidade, temperatura e ícone para a tela de Clima',
      (tester) async {
    final link = _FakeLink();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(link),
          listPortsProvider.overrideWithValue(() => const ['/dev/ttyACM0']),
          dialoutCheckProvider.overrideWithValue(() async => true),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.tap(find.text('Conectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    final context = tester.element(find.text('Minitela'));
    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .sendWeather(
          WeatherNow(
            place: 'Maricá, BR',
            city: 'Maricá',
            latitude: -22.9194,
            longitude: -42.8186,
            temperature: 30.5,
            feelsLike: 32.0,
            tempMin: 28.0,
            tempMax: 31.4,
            humidity: 81,
            description: 'nublado',
            weatherMain: 'Clouds',
            weatherId: 803,
            windSpeed: 3.2,
            timezone: -10800,
            sunrise: DateTime.utc(2025, 1, 1, 5, 12),
            sunset: DateTime.utc(2025, 1, 1, 18, 41),
          ),
        );
    await tester.pump();

    expect(link.texts[regWeatherCity], 'Maricá');
    expect(link.texts[regWeatherTempNow], '30.5°');
    expect(link.texts[regWeatherTempMin], 'Mín 28.0°');
    expect(link.texts[regWeatherTempMax], 'Máx 31.4°');
    expect(link.numbers[regWeather1Type], 2);
    expect(link.texts[regWeatherHumidity], 'Umidade 81%');
    expect(link.texts[regWeatherFeelsLike], 'Sensação 32.0°');
    expect(link.texts[regWeatherSunrise], 'Nascer 05:12');
    expect(link.texts[regWeatherSunset], 'Pôr 18:41');
    expect(link.page, pageClimate);

    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .tick();
    await tester.pump();
    expect(link.texts[regWeatherCity], 'Maricá');
    expect(link.page, pageClimate);
  });

  testWidgets('abre mesmo sem porta serial', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(_FakeLink()),
          listPortsProvider.overrideWithValue(() => const []),
          dialoutCheckProvider.overrideWithValue(() async => false),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Minitela'), findsOneWidget);
    expect(find.textContaining('dialout'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FixedAppearance implements GnomeAppearanceSource {
  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  Future<GnomeAppearance> read() async {
    return GnomeAppearance.fromSettings(
      accentName: 'red',
      colorScheme: 'prefer-dark',
    );
  }
}

class _FakeLink implements ScreenLink {
  bool opened = false;
  String? port;
  int brightness = -1;
  int page = -1;
  final numbers = <int, int>{};
  final texts = <int, String>{};

  @override
  bool get isOpen => opened;

  @override
  Future<int> openAndHandshake(String port) async {
    this.port = port;
    opened = true;
    return 2048;
  }

  @override
  Future<void> close() async {
    opened = false;
  }

  @override
  Future<void> setBrightness(int level) async {
    brightness = level;
  }

  @override
  Future<void> reboot() async {}

  @override
  Future<void> showPage(int page) async {
    this.page = page;
  }

  @override
  Future<void> writeNumbers(List<RegisterValue> registers) async {
    for (final register in registers) {
      numbers[register.id] = register.value;
    }
    if (!registers.any((register) => register.id == regCurrentPage)) {
      page = 0;
    }
  }

  @override
  Future<void> writeText(int register, String text) async {
    texts[register] = text;
  }

  @override
  Future<int?> readNumber(int register) async => numbers[register];

  @override
  Future<String?> readText(int register, {int maxLength = 48}) async =>
      texts[register];
}

class _FakeWeather extends WeatherClient {
  _FakeWeather() : super(dio: Dio());

  @override
  Future<WeatherNow> fetch(
    AppEnv env, {
    String? city,
    String? state,
    String? country,
  }) async {
    return WeatherNow(
      place: 'Maricá, BR',
      city: 'Maricá',
      latitude: -22.9194,
      longitude: -42.8186,
      temperature: 26.4,
      feelsLike: 28.1,
      tempMin: 24.0,
      tempMax: 28.2,
      humidity: 74,
      description: 'céu limpo',
      weatherMain: 'Clear',
      weatherId: 800,
      windSpeed: 3.6,
      timezone: -10800,
      sunrise: DateTime.utc(2025, 1, 1, 5, 12),
      sunset: DateTime.utc(2025, 1, 1, 18, 41),
    );
  }
}

class _FakeMetrics extends SystemMetrics {
  @override
  Future<MachineSnapshot> collect() async {
    return MachineSnapshot(
      cpuPercent: 12,
      temperature: 40,
      ramUsedMb: 1000,
      ramTotalMb: 8000,
      ramPercent: 12,
      batteryPercent: 80,
      batteryStatus: 'Discharging',
      interfaceName: 'wlp0s20f3',
      ssid: 'casa',
      wifiQuality: 70,
      bluetoothName: 'Fone BT',
      rxBytes: 2048,
      txBytes: 1024,
      gpuPercent: 24,
      gpuTemperature: 68,
      uptime: const Duration(hours: 2, minutes: 5),
      now: DateTime(2026, 11, 21, 22, 30, 5),
    );
  }
}
