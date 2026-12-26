import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/config/autostart.dart';
import 'package:minitela/src/config/settings_store.dart';
import 'package:minitela/src/device/gif_apply.dart';
import 'package:minitela/src/device/gif_store.dart';
import 'package:minitela/src/device/screen_link.dart';
import 'package:minitela/src/metrics/host_power.dart';
import 'package:minitela/src/metrics/system_metrics.dart';
import 'package:minitela/src/protocol/frame.dart';
import 'package:minitela/src/protocol/registers.dart';
import 'package:minitela/src/update/app_update.dart';
import 'package:minitela/src/serial/serial_ports.dart';
import 'package:minitela/src/state/minitela_controller.dart';
import 'package:minitela/src/theme/gnome_appearance.dart';
import 'package:minitela/src/ui/home_page.dart';
import 'package:minitela/src/ui/preview/page_preview.dart';
import 'package:minitela/src/ui/weather_card.dart';
import 'package:minitela/src/weather/weather_client.dart';
import 'package:skeletonizer/skeletonizer.dart';

void main() {
  late Directory gifRoot;
  late _MemorySettingsStore settingsStore;
  late _FakeAutostart autostart;
  late _FakeHostPower hostPower;

  setUp(() async {
    gifRoot = await Directory.systemTemp.createTemp('minitela-gifs-');
    settingsStore = _MemorySettingsStore(
      const AppSettings(
        apiKey: 'chave',
        apiPromptSeen: true,
        autostartPromptSeen: true,
      ),
    );
    autostart = _FakeAutostart();
    hostPower = _FakeHostPower();
    debugSerialPortReady = (_) => true;
  });

  tearDown(() async {
    debugSerialPortReady = null;
    if (gifRoot.existsSync()) {
      await gifRoot.delete(recursive: true);
    }
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    required ScreenLink link,
    List<String> ports = const ['/dev/ttyACM0'],
    bool dialout = true,
    GifStore? store,
    Future<String?> Function()? picker,
    GifApply? apply,
    WeatherClient? weather,
    SettingsStore? settings,
    Autostart? launch,
    HostPowerMonitor? power,
    AppUpdateClient? update,
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          screenLinkProvider.overrideWithValue(link),
          listPortsProvider.overrideWithValue(() => ports),
          dialoutCheckProvider.overrideWithValue(() async => dialout),
          metricsProvider.overrideWithValue(_FakeMetrics()),
          gnomeAppearanceSourceProvider.overrideWithValue(_FixedAppearance()),
          gifStoreProvider.overrideWithValue(store ?? _FakeGifStore(gifRoot)),
          gifApplyProvider.overrideWithValue(apply ?? _FakeGifApply()),
          if (picker != null) gifPickerProvider.overrideWithValue(picker),
          if (weather != null) weatherClientProvider.overrideWithValue(weather),
          settingsStoreProvider.overrideWithValue(settings ?? settingsStore),
          autostartProvider.overrideWithValue(launch ?? autostart),
          hostPowerProvider.overrideWithValue(power ?? hostPower),
          appUpdateClientProvider
              .overrideWithValue(update ?? _FakeUpdateClient()),
        ],
        child: const MinitelaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  testWidgets('detecta e conecta ao abrir o app', (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    expect(find.text('Minitela'), findsOneWidget);
    expect(find.text('Conectada'), findsOneWidget);
    expect(link.opened, isTrue);
    expect(link.port, '/dev/ttyACM0');
    expect(link.page, pageSystemDetail);
    expect(find.byKey(const Key('tab-sistema')), findsOneWidget);
    expect(find.byKey(const Key('tab-gifs')), findsOneWidget);
    expect(find.byType(PagePreview), findsOneWidget);
    expect(find.text('CPU'), findsWidgets);
    expect(find.text('Envio automático'), findsNothing);
    expect(
      find.text('CPU, memória e GPU são enviados a cada 2 segundos.'),
      findsOneWidget,
    );

    final material = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(material.theme?.colorScheme.primary, const Color(0xFFE62D42));
    expect(material.theme?.brightness, Brightness.dark);
  });

  testWidgets('desconectado mostra skeleton e bloqueia as páginas',
      (tester) async {
    final link = _FailLink();
    await pumpApp(tester, link: link);

    expect(find.text('Desconectada'), findsOneWidget);
    expect(
      find.text('Conecte a minitela para escolher a página.'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Skeletonizer && widget.enabled,
      ),
      findsWidgets,
    );
    final chip =
        tester.widget<ChoiceChip>(find.byKey(const Key('tab-monitor')));
    expect(chip.onSelected, isNull);

    await tester.tap(find.byKey(const Key('tab-monitor')));
    await tester.pump();
    expect(link.page, -1);
  });

  testWidgets('cada aba troca a página e o preview mostra os valores',
      (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    expect(find.text('CPU'), findsWidgets);
    expect(find.text('12%'), findsWidgets);
    expect(find.text('40°C'), findsOneWidget);
    expect(find.text('RAM'), findsOneWidget);
    expect(find.text('1.0 / 7.8 GB'), findsOneWidget);
    expect(find.text('GPU'), findsOneWidget);
    expect(find.text('24%'), findsOneWidget);
    expect(find.text('68°C'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-notas')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(link.page, pageNotes);
    expect(find.text('Notas'), findsWidgets);

    await tester.tap(find.byKey(const Key('tab-monitor')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(link.page, pageMonitor);
    expect(find.text('80%'), findsWidgets);
    expect(find.text('casa'), findsWidgets);
    expect(find.text('Fone BT'), findsWidgets);

    await tester.tap(find.byKey(const Key('tab-clima')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(link.page, pageClimate);
    expect(find.text('Clima'), findsWidgets);
    expect(find.text('Umidade —'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-gifs')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(link.page, pageGif1);
    expect(find.byKey(const Key('gif-slot-0')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
  });

  testWidgets('troca a página pelo seletor superior', (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    await tester.tap(find.byKey(const Key('tab-monitor')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.page, pageMonitor);
    expect(find.text('Monitor'), findsWidgets);

    final context = tester.element(find.text('Minitela'));
    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .tick();
    await tester.pump();

    expect(link.page, pageMonitor);
    expect(link.texts[regBatteryPercent], '80%');
    expect(link.numbers[regBatteryIcon], batteryIconLevel(80));
    expect(link.texts[regWifiSsid], 'casa');
    expect(link.texts[regBluetoothName], 'Fone BT');
  });

  testWidgets('envia bateria, Wi-Fi e Bluetooth ao Monitor', (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    await tester.tap(find.byKey(const Key('tab-monitor')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('send-monitor')), findsNothing);
    expect(find.text('Enviar ao Monitor'), findsNothing);

    final context = tester.element(find.text('Minitela'));
    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .tick();
    await tester.pump();

    expect(link.texts[regBatteryPercent], '80%');
    expect(link.numbers[regBatteryIcon], batteryIconLevel(80));
    expect(link.texts[regWifiSsid], 'casa');
    expect(link.texts[regBluetoothName], 'Fone BT');
    expect(link.texts[regNetRxRate], '0 B/s');
    expect(link.texts[regNetTxRate], '0 B/s');
    expect(link.texts[regCpuLabel], 'CPU');
    expect(link.texts[regRamLabel], 'RAM');
    expect(link.texts[regGpuLabel], 'GPU');
    expect(link.texts[regCpuDetail], '12%');
    expect(link.texts[regRamDetail], '12%');
    expect(link.texts[regRamAmount], '1.0 / 7.8 GB');
    expect(link.numbers[regWifiStatus], 1);
    expect(link.numbers[regBluetoothStatus], 1);
    expect(link.page, pageMonitor);
  });

  testWidgets('escreve um texto na tela de Notas', (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    await tester.tap(find.byKey(const Key('tab-notas')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    await tester.enterText(
        find.byKey(const Key('screen-text-field')), 'Olá, minitela');
    await tester.pump();
    await tester.tap(find.byKey(const Key('write-screen-text')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.texts[regReminderContent], 'Olá, minitela');
    expect(link.page, pageNotes);
    expect(find.textContaining('Texto na minitela: Olá, minitela'),
        findsOneWidget);
    expect(find.text('Olá, minitela'), findsWidgets);
  });

  testWidgets('mostra o cartão de clima', (tester) async {
    await pumpApp(tester, link: _FakeLink());

    await tester.tap(find.byKey(const Key('tab-clima')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Clima'), findsWidgets);
    expect(find.byKey(const Key('weather-country')), findsOneWidget);
    expect(find.byKey(const Key('weather-state')), findsOneWidget);
    expect(find.byKey(const Key('weather-city')), findsOneWidget);
    expect(find.byKey(const Key('weather-fetch')), findsOneWidget);
    expect(find.byKey(const Key('weather-send')), findsNothing);
  });

  testWidgets('busca o clima com cidade, estado e país digitados',
      (tester) async {
    final weather = _FakeWeather();
    await pumpApp(
      tester,
      link: _FakeLink(),
      weather: weather,
    );

    await tester.tap(find.byKey(const Key('tab-clima')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(weather.calls, 0);
    expect(find.textContaining('26.4 °C'), findsNothing);

    await tester.enterText(find.byKey(const Key('weather-city')), 'Maricá');
    await tester.enterText(find.byKey(const Key('weather-state')), 'RJ');
    await tester.enterText(find.byKey(const Key('weather-country')), 'BR');
    await tester.pump();
    await tester.tap(find.byKey(const Key('weather-fetch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.textContaining('26.4 °C'), findsWidgets);
    expect(find.text('Maricá, BR'), findsOneWidget);
    expect(find.textContaining('Sensação 28.1 °C'), findsOneWidget);
    expect(find.textContaining('Umidade 74%'), findsWidgets);
    expect(find.textContaining('Mín 24.0 °C'), findsOneWidget);
    expect(find.textContaining('Máx 28.2 °C'), findsOneWidget);
    expect(find.textContaining('Nascer 05:12'), findsWidgets);
    expect(find.textContaining('Pôr 18:41'), findsWidgets);
    expect(weather.calls, 1);
    expect(settingsStore.settings.city, 'Maricá');
    expect(settingsStore.settings.state, 'RJ');
    expect(settingsStore.settings.country, 'BR');
  });

  testWidgets('consulta e envia o clima ao abrir se a cidade já estiver salva',
      (tester) async {
    final weather = _FakeWeather();
    final link = _FakeLink();
    settingsStore.settings = const AppSettings(
      apiKey: 'chave',
      apiPromptSeen: true,
      autostartPromptSeen: true,
      city: 'Maricá',
      state: 'RJ',
      country: 'BR',
    );
    await pumpApp(
      tester,
      link: link,
      weather: weather,
    );

    await tester.tap(find.byKey(const Key('tab-clima')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();

    expect(weather.calls, 1);
    expect(find.textContaining('26.4 °C'), findsWidgets);
    expect(link.texts[regWeatherCity], 'Maricá');
    expect(find.byKey(const Key('weather-send')), findsNothing);
  });

  testWidgets('sugere a inicialização automática no primeiro início',
      (tester) async {
    final emptyStore = _MemorySettingsStore();
    final launch = _FakeAutostart();
    await pumpApp(
      tester,
      link: _FakeLink(),
      settings: emptyStore,
      launch: launch,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('autostart-prompt-modal')), findsOneWidget);
    expect(find.text('Iniciar com o sistema'), findsOneWidget);
    expect(find.byKey(const Key('api-prompt-modal')), findsNothing);

    await tester.tap(find.byKey(const Key('autostart-prompt-enable')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('autostart-prompt-modal')), findsNothing);
    expect(launch.enabled, isTrue);
    expect(emptyStore.settings.autostartPromptSeen, isTrue);
    expect(find.byKey(const Key('api-prompt-modal')), findsOneWidget);
  });

  testWidgets('pede a chave da API no primeiro início', (tester) async {
    final emptyStore = _MemorySettingsStore(
      const AppSettings(autostartPromptSeen: true),
    );
    await pumpApp(tester, link: _FakeLink(), settings: emptyStore);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('api-prompt-modal')), findsOneWidget);
    expect(find.text('Cadastre a API OpenWeather'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('openweather-api-key')),
      'chave-nova',
    );
    await tester.tap(find.byKey(const Key('openweather-api-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('api-prompt-modal')), findsNothing);
    expect(emptyStore.settings.apiKey, 'chave-nova');
    expect(emptyStore.settings.apiPromptSeen, isTrue);
  });

  testWidgets('abre a configuração da API pelo menu', (tester) async {
    await pumpApp(tester, link: _FakeLink());

    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('settings-dialog')), findsOneWidget);
    final dialog = tester.widget<AlertDialog>(
      find.byKey(const Key('settings-dialog')),
    );
    expect(dialog.backgroundColor, isNotNull);
    expect(dialog.backgroundColor!.a, 1.0);
    expect(find.byKey(const Key('autostart-switch')), findsOneWidget);
    await tester.tap(find.byKey(const Key('autostart-switch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(autostart.enabled, isTrue);
    await tester.enterText(
      find.byKey(const Key('openweather-api-key')),
      'chave-atualizada',
    );
    await tester.tap(find.byKey(const Key('openweather-api-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('settings-dialog')), findsNothing);
    expect(settingsStore.settings.apiKey, 'chave-atualizada');
  });

  testWidgets('mostra a opção de update quando a release do GitHub é mais nova',
      (tester) async {
    await pumpApp(
      tester,
      link: _FakeLink(),
      update: _FakeUpdateClient(
        const AppRelease(
          version: '9.9.9',
          tag: 'v9.9.9',
          pageUrl:
              'https://github.com/itsrafaangelo/Minitela-Positivo-Vision-R15M/releases/tag/v9.9.9',
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.byKey(const Key('app-update')), findsOneWidget);
    expect(
        find.text('A versão 9.9.9 está disponível no GitHub.'), findsOneWidget);
  });

  testWidgets('envia cidade, temperatura e ícone para a tela de Clima',
      (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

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

    expect(link.numbers[regClimateWrap], 0);
    expect(link.texts[regWeatherCity], 'Maricá');
    expect(link.texts[regWeatherCityLine1], ' ');
    expect(link.texts[regWeatherTempNow], '30.5°');
    expect(link.texts[regWeatherTempMin], 'Mín 28.0°');
    expect(link.texts[regWeatherTempMax], 'Máx 31.4°');
    expect(
      link.numbers[regWeather1Type],
      climateIsNight(
        timezoneSeconds: -10800,
        sunrise: DateTime.utc(2025, 1, 1, 5, 12),
        sunset: DateTime.utc(2025, 1, 1, 18, 41),
      )
          ? 5
          : 2,
    );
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

    await ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier)
        .sendWeather(
          WeatherNow(
            place: 'São João da Boa Vista, BR',
            city: 'São João da Boa Vista',
            latitude: -21.9691,
            longitude: -46.7981,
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
    expect(link.numbers[regClimateWrap], 1);
    expect(link.texts[regWeatherCity], ' ');
    expect(link.texts[regWeatherCityLine1], 'São João da');
    expect(link.texts[regWeatherCityLine2], 'Boa Vista');
    expect(link.texts[regWeatherTempNow], ' ');
    expect(link.texts[regWeatherTempWrap], '30.5°');
    expect(link.texts[regWeatherHumidity], ' ');
    expect(link.texts[regWeatherHumidityWrap], 'Umidade 81%');
  });

  testWidgets('baixa o brilho com bateria em 20%', (tester) async {
    final link = _FakeLink();
    hostPower.snapshot = const HostPowerSnapshot(
      batteryPercent: 20,
      onBattery: true,
    );
    await pumpApp(tester, link: link);

    expect(link.brightness, 20);
    expect(
      find.byKey(const Key('power-save-label'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.text('Economia de energia: brilho em 20%.', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('desliga a minitela com a tampa fechada e religa ao abrir',
      (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);
    expect(link.brightness, 80);

    hostPower.snapshot = const HostPowerSnapshot(lidClosed: true);
    await _syncHostPower(tester);
    expect(link.brightness, 0);
    expect(
      find.text('Tampa fechada: tela desligada.', skipOffstage: false),
      findsOneWidget,
    );

    hostPower.snapshot = const HostPowerSnapshot();
    await _syncHostPower(tester);
    expect(link.brightness, 80);
    expect(
      find.byKey(const Key('power-save-label'), skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('entra em economia na inatividade e restaura o brilho',
      (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);
    expect(link.brightness, 80);

    hostPower.snapshot = const HostPowerSnapshot(idleDimmed: true);
    await _syncHostPower(tester);
    expect(link.brightness, 20);
    expect(
      find.text('Inatividade: economia de energia.', skipOffstage: false),
      findsOneWidget,
    );

    hostPower.snapshot = const HostPowerSnapshot();
    await _syncHostPower(tester);
    expect(link.brightness, 80);
    expect(
      find.byKey(const Key('power-save-label'), skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('atualiza o brilho enquanto o slider se move', (tester) async {
    final link = _FakeLink();
    await pumpApp(tester, link: link);

    expect(link.brightness, 80);
    final slider = find.byType(Slider);
    await tester.drag(slider, const Offset(-80, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(link.brightness, lessThan(80));
    expect(find.text('${link.brightness}'), findsWidgets);
  });

  testWidgets('escolhe um GIF e atualiza a pré-visualização', (tester) async {
    final store = _FakeGifStore(gifRoot);
    await store.ensureReady();
    final picked = File('${gifRoot.path}/novo.gif');
    File('assets/gifs/slot-2.gif').copySync(picked.path);
    await pumpApp(
      tester,
      link: _FakeLink(),
      store: store,
      picker: () async => picked.path,
    );

    final context = tester.element(find.text('Minitela'));
    final controller = ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier);
    await controller.showPage(pageGif1);
    await tester.pump();
    expect(find.byKey(const Key('gif-apply')), findsOneWidget);

    await controller.chooseGif(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(File(store.slotPath(0)).existsSync(), isTrue);
    expect(
      File(store.slotPath(0)).readAsBytesSync(),
      File('assets/gifs/slot-2.gif').readAsBytesSync(),
    );
    expect(find.textContaining('GIF 1 atualizado'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(
      find.byKey(ValueKey('${store.slotPath(0)}-1')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('gif-cycle')), findsOneWidget);
    final apply = tester.widget<FilledButton>(
      find.byKey(const Key('gif-apply')),
    );
    expect(apply.onPressed, isNotNull);
  });

  testWidgets('slot vazio aceita adicionar GIF ou imagem', (tester) async {
    final store = _FakeGifStore(gifRoot);
    await store.ensureReady();
    await store.clear(1);
    final picked = File('${gifRoot.path}/novo.gif');
    File('assets/gifs/slot-2.gif').copySync(picked.path);
    await pumpApp(
      tester,
      link: _FakeLink(),
      store: store,
      picker: () async => picked.path,
    );

    final context = tester.element(find.text('Minitela'));
    final controller = ProviderScope.containerOf(context)
        .read(minitelaControllerProvider.notifier);
    await controller.showPage(pageGif2);
    await tester.pump();

    expect(find.text('Adicionar'), findsOneWidget);
    await controller.chooseGif(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(store.isEmpty(1), isFalse);
    expect(find.text('Escolher arquivo'), findsOneWidget);
  });

  testWidgets('Aplicar na minitela fica disponível quando conectado',
      (tester) async {
    await pumpApp(tester, link: _FakeLink());
    await tester.tap(find.byKey(const Key('tab-gifs')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final connectedApply = tester.widget<FilledButton>(
      find.byKey(const Key('gif-apply')),
    );
    expect(connectedApply.onPressed, isNotNull);
  });

  testWidgets('desconectado não libera Aplicar na minitela', (tester) async {
    await pumpApp(tester, link: _FailLink());
    expect(find.byKey(const Key('gif-apply')), findsNothing);
    final gifs = tester.widget<ChoiceChip>(find.byKey(const Key('tab-gifs')));
    expect(gifs.onSelected, isNull);
  });

  testWidgets('não regrava o firmware quando a versão da minitela é a mesma',
      (tester) async {
    final apply = _FakeGifApply();
    final link = _FakeLink();
    await pumpApp(tester, link: link, apply: apply);

    expect(apply.flashes, 0);
    expect(find.text('Conectada'), findsOneWidget);
    expect(link.numbers[regFirmwareVersion], 1);
  });

  testWidgets('grava a flash quando o ACF da minitela está diferente',
      (tester) async {
    final apply = _FakeGifApply()..version = 2;
    final link = _FakeLink()..numbers[regFirmwareVersion] = 1;
    await pumpApp(tester, link: link, apply: apply);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 80));

    expect(apply.flashes, 1);
    expect(link.opened, isTrue);
    expect(find.text('Conectada'), findsOneWidget);
    expect(find.byKey(const Key('flash-modal')), findsNothing);
  });

  testWidgets('mostra modal e bloqueia as páginas durante a gravação',
      (tester) async {
    final apply = _FakeGifApply()
      ..version = 2
      ..holdFlash = true;
    final link = _FakeLink();
    await pumpApp(tester, link: link, apply: apply);
    await tester.pump();

    expect(find.byKey(const Key('flash-modal')), findsOneWidget);
    expect(find.text('Gravando a minitela'), findsOneWidget);
    expect(find.text('35%'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-monitor')), warnIfMissed: false);
    await tester.pump();
    expect(link.page, isNot(pageMonitor));

    apply.releaseFlash();
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byKey(const Key('flash-modal')), findsNothing);
    expect(find.text('Conectada'), findsOneWidget);
  });

  testWidgets('atividade rola só no próprio painel', (tester) async {
    await pumpApp(tester, link: _FakeLink());

    expect(find.byKey(const Key('sidebar-scroll')), findsOneWidget);
    expect(find.byKey(const Key('activity-log')), findsOneWidget);

    final sidebar = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('sidebar-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    final activity = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('activity-log')),
        matching: find.byType(Scrollable),
      ),
    );
    final sidebarBefore = sidebar.position.pixels;
    await tester.drag(
      find.byKey(const Key('activity-log')),
      const Offset(0, -80),
    );
    await tester.pump();
    expect(sidebar.position.pixels, sidebarBefore);
    expect(activity.position.pixels, greaterThanOrEqualTo(0));
  });

  testWidgets('mostra o nome da porta serial encontrada', (tester) async {
    final link = _FailLink();
    await pumpApp(tester, link: link);

    expect(find.textContaining('ttyACM0'), findsWidgets);
  });

  testWidgets('botão Desligar cabe numa linha', (tester) async {
    await pumpApp(tester, link: _FakeLink());
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('Desligar'),
    );
    expect(paragraph.size.height, lessThan(24));
    expect(find.text('Desligar'), findsOneWidget);
  });

  testWidgets('abre mesmo sem porta serial', (tester) async {
    await pumpApp(
      tester,
      link: _FakeLink(),
      ports: const [],
      dialout: false,
    );

    expect(find.text('Minitela'), findsOneWidget);
    expect(find.textContaining('dialout'), findsOneWidget);
    expect(find.text('Desconectada'), findsOneWidget);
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
  _FakeLink() {
    numbers[regFirmwareVersion] = 1;
  }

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
  Future<void> writeNumbers(
    List<RegisterValue> registers, {
    Duration? timeout,
    int? retries,
  }) async {
    for (final register in registers) {
      numbers[register.id] = register.value;
    }
    if (!registers.any((register) => register.id == regCurrentPage)) {
      page = 0;
    }
  }

  @override
  Future<void> writeText(
    int register,
    String text, {
    Duration? timeout,
    int? retries,
  }) async {
    texts[register] = text;
  }

  @override
  Future<int?> readNumber(int register) async => numbers[register];

  @override
  Future<String?> readText(int register, {int maxLength = 48}) async =>
      texts[register];
}

class _FailLink extends _FakeLink {
  @override
  Future<int> openAndHandshake(String port) async {
    throw Exception('sem resposta');
  }
}

class _FakeGifStore extends GifStore {
  _FakeGifStore(Directory root) : super(root: root);

  final _empty = <int>{};

  @override
  Future<void> ensureReady() async {
    gifDir.createSync(recursive: true);
    for (var i = 0; i < gifSlotCount; i++) {
      final file = File(slotPath(i));
      if (!file.existsSync()) {
        File('assets/gifs/slot-${i + 1}.gif').copySync(slotPath(i));
      }
    }
  }

  @override
  bool isEmpty(int index) => _empty.contains(index);

  @override
  List<bool> emptyFlags() => [
        for (var i = 0; i < gifSlotCount; i++) isEmpty(i),
      ];

  @override
  Future<void> importFile(int index, String source) async {
    gifDir.createSync(recursive: true);
    File(source).copySync(slotPath(index));
    _empty.remove(index);
  }

  @override
  Future<void> clear(int index) async {
    gifDir.createSync(recursive: true);
    File('assets/gifs/slot-1.gif').copySync(slotPath(index));
    _empty.add(index);
  }

  @override
  Future<GifCycleSettings> loadCycle() async => const GifCycleSettings();

  @override
  Future<void> saveCycle(GifCycleSettings settings) async {}
}

class _FakeGifApply implements GifApply {
  int calls = 0;
  int flashes = 0;
  int version = 1;
  bool current = true;
  bool holdFlash = false;
  Completer<void>? _flashHold;

  void releaseFlash() {
    _flashHold?.complete();
  }

  @override
  Future<List<int>> load() async => const [1, 2, 3];

  @override
  Future<int> firmwareVersion() async => version;

  @override
  Future<int> bumpFirmwareVersion() async {
    version += 1;
    return version;
  }

  @override
  Future<bool> matchesDevice({
    required String port,
    required List<int> data,
  }) async =>
      current;

  @override
  Future<List<int>> compile({
    void Function(int percent)? onProgress,
  }) async {
    calls += 1;
    onProgress?.call(40);
    return const [1, 2, 3];
  }

  @override
  Future<void> flash({
    required String port,
    required List<int> data,
    void Function(int percent)? onProgress,
  }) async {
    flashes += 1;
    onProgress?.call(holdFlash ? 35 : 100);
    if (holdFlash) {
      _flashHold = Completer<void>();
      await _flashHold!.future;
      onProgress?.call(100);
    }
  }
}

class _FakeAutostart extends Autostart {
  _FakeAutostart()
      : super(
          executable: '/opt/minitela/minitela',
          linux: true,
          windows: false,
        );

  bool enabled = false;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }
}

class _MemorySettingsStore extends SettingsStore {
  _MemorySettingsStore([this.settings = const AppSettings()])
      : super(file: File('memory-settings.json'));

  AppSettings settings;

  @override
  Future<AppSettings> load() async => settings;

  @override
  Future<void> save(AppSettings next) async {
    settings = next;
  }
}

class _FakeUpdateClient extends AppUpdateClient {
  _FakeUpdateClient([this.release]);

  final AppRelease? release;

  @override
  Future<AppRelease?> availableUpdate() async => release;
}

class _FakeWeather extends WeatherClient {
  _FakeWeather() : super(dio: Dio());

  int calls = 0;

  @override
  Future<WeatherNow> fetch({
    required String apiKey,
    required String city,
    String state = '',
    String country = '',
  }) async {
    calls += 1;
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

Future<void> _syncHostPower(WidgetTester tester) async {
  final container =
      ProviderScope.containerOf(tester.element(find.byType(HomePage)));
  await container.read(minitelaControllerProvider.notifier).syncHostPower();
  await tester.pump();
}

class _FakeHostPower extends HostPowerMonitor {
  HostPowerSnapshot snapshot = const HostPowerSnapshot();

  @override
  Future<HostPowerSnapshot> collect() async => snapshot;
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
