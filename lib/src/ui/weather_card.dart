import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sizer/sizer.dart';

import '../config/settings_store.dart';
import '../state/minitela_controller.dart';
import '../weather/weather_client.dart';

final weatherClientProvider = Provider<WeatherClient>((ref) => WeatherClient());

final settingsStoreProvider = Provider<SettingsStore>((ref) => SettingsStore());

class WeatherCard extends HookConsumerWidget {
  const WeatherCard({
    super.key,
    required this.cardBuilder,
    this.enabled = true,
  });

  final Widget Function({
    required String title,
    required Widget child,
  }) cardBuilder;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final controller = ref.read(minitelaControllerProvider.notifier);
    final weatherClient = ref.read(weatherClientProvider);
    final store = ref.read(settingsStoreProvider);
    final city = useTextEditingController();
    final state = useTextEditingController();
    final country = useTextEditingController();
    final loading = useState(false);
    final weather = useState<WeatherNow?>(null);
    final error = useState<String?>(null);
    final updatedAt = useState<DateTime?>(null);
    final searched = useRef(false);
    final active = useRef(true);
    final timer = useRef<Timer?>(null);

    Future<void> search() async {
      if (!active.value) {
        return;
      }
      loading.value = true;
      error.value = null;
      try {
        final settings = await store.load();
        await store.save(
          settings.copyWith(
            city: city.text.trim(),
            state: state.text.trim(),
            country: country.text.trim(),
          ),
        );
        final reading = await weatherClient.fetch(
          apiKey: settings.apiKey,
          city: city.text,
          state: state.text,
          country: country.text,
        );
        if (!active.value) {
          return;
        }
        weather.value = reading;
        updatedAt.value = DateTime.now();
        searched.value = true;
        timer.value ??= Timer.periodic(weatherRefreshInterval, (_) {
          if (active.value && searched.value) {
            search();
          }
        });
        await controller.sendWeather(reading, showPage: false);
      } catch (caught) {
        if (!active.value) {
          return;
        }
        weather.value = null;
        error.value = caught.toString();
      } finally {
        if (active.value) {
          loading.value = false;
        }
      }
    }

    useEffect(() {
      active.value = true;
      store.load().then((settings) {
        if (!active.value) {
          return;
        }
        city.text = settings.city;
        state.text = settings.state;
        country.text = settings.country;
        if (settings.hasApiKey && settings.city.trim().isNotEmpty) {
          search();
        }
      });
      return () {
        active.value = false;
        timer.value?.cancel();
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
            'Digite o país, o estado e a cidade. A consulta começa quando você clica em Buscar clima. Se a cidade já estiver salva, a página consulta e envia o clima ao abrir, e repete o envio a cada 1 hora.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
          SizedBox(height: 1.h),
          TextField(
            key: const Key('weather-city'),
            controller: city,
            enabled: enabled,
            decoration: const InputDecoration(labelText: 'Cidade'),
          ),
          SizedBox(height: 1.h),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('weather-state'),
                  controller: state,
                  enabled: enabled,
                  decoration: const InputDecoration(labelText: 'Estado'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('weather-country'),
                  controller: country,
                  enabled: enabled,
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
                onPressed: !enabled || loading.value ? null : search,
                icon: const Icon(Icons.cloud_outlined),
                label: const Text('Buscar clima'),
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
