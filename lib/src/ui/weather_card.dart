import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sizer/sizer.dart';

import '../config/env.dart';
import '../state/minitela_controller.dart';
import '../weather/weather_client.dart';

final weatherClientProvider = Provider<WeatherClient>((ref) => WeatherClient());

final appEnvLoaderProvider = Provider<Future<AppEnv> Function()>(
  (ref) => () async => AppEnv.fromMap(await loadEnvFile()),
);

class WeatherCard extends HookConsumerWidget {
  const WeatherCard({super.key, required this.cardBuilder});

  final Widget Function({
    required String title,
    required Widget child,
  }) cardBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final view = ref.watch(minitelaControllerProvider);
    final controller = ref.read(minitelaControllerProvider.notifier);
    final weatherClient = ref.read(weatherClientProvider);
    final loadEnv = ref.read(appEnvLoaderProvider);
    final env = useState<AppEnv?>(null);
    final city = useTextEditingController();
    final state = useTextEditingController();
    final country = useTextEditingController();
    final loading = useState(false);
    final weather = useState<WeatherNow?>(null);
    final error = useState<String?>(null);
    final updatedAt = useState<DateTime?>(null);

    Future<void> sendToScreen(WeatherNow reading,
        {bool showPage = true}) async {
      if (!ref.read(minitelaControllerProvider).connected) {
        return;
      }
      await controller.sendWeather(reading, showPage: showPage);
    }

    Future<void> search() async {
      final current = env.value ?? await loadEnv();
      env.value = current;
      loading.value = true;
      error.value = null;
      try {
        final reading = await weatherClient.fetch(
          current,
          city: city.text,
          state: state.text,
          country: country.text,
        );
        weather.value = reading;
        updatedAt.value = DateTime.now();
        await sendToScreen(reading, showPage: false);
      } catch (caught) {
        weather.value = null;
        error.value = caught.toString();
      } finally {
        loading.value = false;
      }
    }

    useEffect(() {
      var cancelled = false;
      Timer? timer;
      loadEnv().then((loaded) async {
        if (cancelled) {
          return;
        }
        env.value = loaded;
        city.text = loaded.city;
        state.text = loaded.state;
        country.text = loaded.country;
        if (Platform.environment.containsKey('FLUTTER_TEST')) {
          return;
        }
        if (loaded.hasApiKey && loaded.city.trim().isNotEmpty) {
          await search();
        }
        timer = Timer.periodic(weatherRefreshInterval, (_) {
          if (!cancelled) {
            search();
          }
        });
      });
      return () {
        cancelled = true;
        timer?.cancel();
      };
    }, const []);

    final reading = weather.value;
    final stamp = updatedAt.value;
    return cardBuilder(
      title: 'Clima',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Digite o país, o estado e a cidade. A Current Weather API 2.5 consulta o tempo atual pelo nome, a cada 1 hora. Com a minitela conectada, a leitura vai para a tela de Clima.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.h),
          TextField(
            key: const Key('weather-city'),
            controller: city,
            decoration: const InputDecoration(labelText: 'Cidade'),
          ),
          SizedBox(height: 1.h),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('weather-state'),
                  controller: state,
                  decoration: const InputDecoration(labelText: 'Estado'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('weather-country'),
                  controller: country,
                  decoration: const InputDecoration(labelText: 'País'),
                ),
              ),
            ],
          ),
          SizedBox(height: 1.2.h),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('weather-fetch'),
                onPressed: loading.value ? null : search,
                icon: const Icon(Icons.cloud_outlined),
                label: const Text('Buscar clima'),
              ),
              FilledButton.tonalIcon(
                key: const Key('weather-send'),
                onPressed: reading == null ||
                        loading.value ||
                        view.busy ||
                        !view.connected
                    ? null
                    : () => sendToScreen(reading),
                icon: const Icon(Icons.monitor_outlined),
                label: const Text('Enviar à minitela'),
              ),
            ],
          ),
          if (loading.value) ...[
            SizedBox(height: 1.h),
            const LinearProgressIndicator(),
          ],
          if (error.value != null) ...[
            SizedBox(height: 1.h),
            Text(error.value!, style: TextStyle(color: colors.error)),
          ],
          if (reading != null) ...[
            SizedBox(height: 1.2.h),
            Text(
              reading.place,
              style: TextStyle(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${reading.temperature.toStringAsFixed(1)} °C · ${reading.description}',
              style: TextStyle(color: colors.primary, fontSize: 20),
            ),
            const SizedBox(height: 4),
            Text(
              'Sensação ${reading.feelsLike.toStringAsFixed(1)} °C · '
              'Umidade ${reading.humidity}% · '
              'Vento ${reading.windSpeed.toStringAsFixed(1)} m/s',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            Text(
              'Mín ${reading.tempMin.toStringAsFixed(1)} °C · '
              'Máx ${reading.tempMax.toStringAsFixed(1)} °C',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            Text(
              'Nascer ${_clock(reading.sunrise)} · '
              'Pôr ${_clock(reading.sunset)}',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            if (stamp != null)
              Text(
                'Atualizado às ${stamp.hour.toString().padLeft(2, '0')}:'
                '${stamp.minute.toString().padLeft(2, '0')}. '
                'Próxima consulta em 1 hora.',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}

String _clock(DateTime? time) {
  if (time == null) {
    return '--:--';
  }
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}
