import 'package:material_ui/material_ui.dart';

import '../../metrics/system_metrics.dart';
import '../../protocol/registers.dart';
import '../../weather/weather_client.dart';
import 'screen_frame.dart';
import 'screen_theme.dart';

const _weatherIcons = <String>[
  'assets/icons/png/clima/sol.png',
  'assets/icons/png/clima/entre-nuvens.png',
  'assets/icons/png/clima/nublado.png',
  'assets/icons/png/clima/chuva.png',
  'assets/icons/png/clima/lua.png',
  'assets/icons/png/clima/lua-entre-nuvens.png',
  'assets/icons/png/clima/neve.png',
  'assets/icons/png/clima/vento.png',
  'assets/icons/png/clima/desconhecido.png',
];

const _cityStyle = TextStyle(
  color: ScreenTheme.ink,
  fontSize: 22,
  fontWeight: FontWeight.w700,
  height: 26 / 22,
  fontFamily: 'Liberation Mono',
  letterSpacing: -1,
);

class ClimatePreview extends StatelessWidget {
  const ClimatePreview({
    super.key,
    required this.weather,
    required this.snapshot,
  });

  final WeatherNow? weather;
  final MachineSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final reading = weather;
    final icon = reading == null
        ? 8
        : weatherIconType(
            reading.weatherMain,
            id: reading.weatherId,
            night: climateIsNight(
              timezoneSeconds: reading.timezone,
              sunrise: reading.sunrise,
              sunset: reading.sunset,
            ),
          );
    final lines = climateCityLines(reading?.city ?? '');
    final wrapped = lines.length > 1;
    final tempShift = wrapped ? climateTempShift : 0;
    final shift = wrapped ? climateDetailShift : 0;
    final divider = (climateDividerTop + shift).toDouble();
    final humidityTop = climateHumidityTop(shift).toDouble();
    final feelsTop = climateFeelsTop(shift).toDouble();
    final minMaxTop = climateMinMaxTop(shift).toDouble();
    final sunriseTop = climateSunriseTop(shift).toDouble();
    final sunsetTop = climateSunsetTop(shift).toDouble();
    return ScreenFrame(
      title: 'Clima',
      clock: screenClockLabel(snapshot?.now),
      child: Stack(
        children: [
          ScreenIcon(
            asset: _weatherIcons[icon.clamp(0, 8)],
            left: 6,
            top: 36,
            width: 78,
            height: 64,
          ),
          ScreenText(
            text: lines.first,
            left: 92,
            top: 38,
            width: 136,
            height: 24,
            style: _cityStyle,
          ),
          if (lines.length > 1)
            ScreenText(
              text: lines[1],
              left: 92,
              top: 60,
              width: 136,
              height: 24,
              style: _cityStyle,
            ),
          ScreenText(
            text: reading == null ? '—' : climateTempLabel(reading.temperature),
            left: 92,
            top: (climateTempTop + tempShift).toDouble(),
            width: 136,
            height: 36,
            style: const TextStyle(
              color: ScreenTheme.accent,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              height: 36 / 30,
            ),
          ),
          ScreenRule(top: divider),
          ScreenText(
            text: reading == null
                ? 'Umidade —'
                : climateHumidityLabel(reading.humidity),
            left: 12,
            top: humidityTop,
            width: 216,
            height: climateDetailTextHeight.toDouble(),
            style: const TextStyle(
              color: ScreenTheme.ink,
              fontSize: 15,
              height: 1,
            ),
          ),
          ScreenText(
            text: reading == null
                ? 'Sensação —'
                : climateFeelsLikeLabel(reading.feelsLike),
            left: 12,
            top: feelsTop,
            width: 216,
            height: climateDetailTextHeight.toDouble(),
            style: const TextStyle(
              color: ScreenTheme.ink,
              fontSize: 15,
              height: 1,
            ),
          ),
          ScreenText(
            text: reading == null ? 'Mín —' : climateMinLabel(reading.tempMin),
            left: 12,
            top: minMaxTop,
            width: 108,
            height: climateDetailTextHeight.toDouble(),
            style: const TextStyle(
              color: ScreenTheme.ink,
              fontSize: 15,
              height: 1,
            ),
          ),
          ScreenText(
            text: reading == null ? 'Máx —' : climateMaxLabel(reading.tempMax),
            left: 120,
            top: minMaxTop,
            width: 108,
            height: climateDetailTextHeight.toDouble(),
            style: const TextStyle(
              color: ScreenTheme.ink,
              fontSize: 15,
              height: 1,
            ),
          ),
          ScreenIcon(
            asset: 'assets/icons/png/clima/nascer-do-sol.png',
            left: 12,
            top: sunriseTop,
            width: 20,
            height: 20,
          ),
          ScreenText(
            text: reading == null
                ? 'Nascer --:--'
                : climateSunriseLabel(reading.sunrise),
            left: 38,
            top: sunriseTop,
            width: 190,
            height: 20,
          ),
          ScreenIcon(
            asset: 'assets/icons/png/clima/por-do-sol.png',
            left: 12,
            top: sunsetTop,
            width: 20,
            height: 20,
          ),
          ScreenText(
            text: reading == null
                ? 'Pôr --:--'
                : climateSunsetLabel(reading.sunset),
            left: 38,
            top: sunsetTop,
            width: 190,
            height: 20,
          ),
        ],
      ),
    );
  }
}
