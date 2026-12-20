const regCurrentPage = 2;
const regDate = 4;
const regTime = 5;
const regBrightness = 7;

/// Página 1: monitor detalhado de CPU, RAM e GPU.
const pageWhatsApp = 1;
const pageSystemDetail = 1;

/// Página de fábrica que desenha o texto do registrador 1090 (Notas).
const pageNotes = 2;

/// Página de fábrica do Monitor: bateria, Wi-Fi e Bluetooth.
const pageMonitor = 3;

/// Página de fábrica do Clima.
const pageClimate = 4;

/// Páginas de GIF ou imagem.
const pageGif1 = 5;
const pageGif2 = 6;
const pageGif3 = 7;

/// Páginas vazias do projeto de fábrica.
const pageEmpty1 = 8;
const pageEmpty2 = 9;
const pageEmpty3 = 10;

/// Páginas do registrador 2, na ordem do projeto AHMI de fábrica.
const screenPages = <({int id, String label})>[
  (id: pageSystemDetail, label: 'Sistema'),
  (id: pageNotes, label: 'Notas'),
  (id: pageMonitor, label: 'Monitor'),
  (id: pageClimate, label: 'Clima'),
  (id: pageGif1, label: 'GIF 1'),
  (id: pageGif2, label: 'GIF 2'),
  (id: pageGif3, label: 'GIF 3'),
  (id: pageEmpty1, label: 'Vazia'),
  (id: pageEmpty2, label: 'Vazia'),
  (id: pageEmpty3, label: 'Vazia'),
];

const regWeatherCity = 2027;
const regWeatherTempNow = 2030;
const regWeatherTempMin = 2031;
const regWeatherTempMax = 2032;
const regWeather1Type = 1110;
const regWeatherSunrise = 1114;
const regWeather2Type = 1115;
const regWeatherHumidity = 1119;
const regWeather3Type = 1120;
const regWeatherSunset = 1121;
const regWeatherFeelsLike = 1124;

const regCpuUsage = 1080;
const regRamUsage = 1081;

/// Texto da porcentagem no Monitor, no formato `71%`.
const regBatteryPercent = 1082;
const regWifiSsid = 1083;
const regWifiQuality = 1084;
const regBluetoothName = 1085;
const regBluetoothStatus = 1086;
const regWifiStatus = 1087;
const regReminderContent = 1090;
const regReminderTime = 1091;
const regMediaName = 1100;
const regRxKilobytes = 1101;
const regTxKilobytes = 1102;
const regNetRxRate = 1122;
const regNetTxRate = 1123;
const regGpuUsage = 1125;
const regCpuTemp = 1126;
const regGpuTemp = 1127;
const regNotificationTitle = 1140;
const regNotificationBody = 1141;
const regCpuDetail = 1140;
const regRamDetail = 1141;
const regBatteryIcon = 1150;

int bcdByte(int value) => ((value ~/ 10) << 4) | (value % 10);

/// Data no formato que a tela lê byte a byte: 0xYYYYMMDD em BCD.
int encodeDate(DateTime time) {
  final year = time.year;
  return (bcdByte(year ~/ 100) << 24) |
      (bcdByte(year % 100) << 16) |
      (bcdByte(time.month) << 8) |
      bcdByte(time.day);
}

/// Hora no formato 0x00HHMMSS em BCD.
int encodeTime(DateTime time) {
  return (bcdByte(time.hour) << 16) |
      (bcdByte(time.minute) << 8) |
      bcdByte(time.second);
}

/// 0 sem sinal, 1 fraco, 2 médio, 3 forte.
int wifiQualityLevel(int percent) {
  if (percent <= 30) return 0;
  if (percent <= 50) return 1;
  if (percent < 70) return 2;
  return 3;
}

/// Ícone da bateria: 0 vazia, 1 baixa, 2 média, 3 75%, 4 cheia, 5 carregando.
int batteryIconLevel(int percent, {String status = ''}) {
  if (status.toLowerCase() == 'charging') {
    return 5;
  }
  if (percent < 20) return 0;
  if (percent < 40) return 1;
  if (percent < 60) return 2;
  if (percent < 80) return 3;
  return 4;
}

/// Taxa de rede no formato `1.2 MB/s`, `240 KB/s` ou `0 B/s`.
String networkRateLabel(int bytesPerSecond) {
  final rate = bytesPerSecond < 0 ? 0 : bytesPerSecond;
  if (rate < 1024) {
    return '$rate B/s';
  }
  if (rate < 1024 * 1024) {
    return '${(rate / 1024).round()} KB/s';
  }
  return '${(rate / (1024 * 1024)).toStringAsFixed(1)} MB/s';
}

String usagePercentLabel(num? value) {
  if (value == null) {
    return '—';
  }
  return '${value.round().clamp(0, 100)}%';
}

String chipTempLabel(double? celsius) {
  if (celsius == null || celsius <= 0) {
    return '—';
  }
  return '${celsius.round()}°C';
}

/// Quadros do slide de clima: 0 sol, 1 entre nuvens, 2 nublado, 3 chuva,
/// 4 lua, 5 lua entre nuvens, 6 neve, 7 vento, 8 desconhecido.
int weatherIconType(
  String main, {
  int id = 0,
  bool night = false,
}) {
  int dayOrNight(int day, int nightFrame) => night ? nightFrame : day;

  if (main == 'Clear' || id == 800) {
    return dayOrNight(0, 4);
  }
  if (main == 'Clouds' || (id >= 801 && id <= 804)) {
    if (id == 801 || id == 802) {
      return dayOrNight(1, 5);
    }
    return dayOrNight(2, 5);
  }
  if (main == 'Mist' ||
      main == 'Smoke' ||
      main == 'Haze' ||
      main == 'Dust' ||
      main == 'Fog' ||
      main == 'Sand' ||
      main == 'Ash' ||
      (id >= 700 && id < 800)) {
    return 2;
  }
  if (main == 'Snow' || (id >= 600 && id < 700)) {
    return 6;
  }
  if (main == 'Squall' || main == 'Tornado' || id == 771 || id == 781) {
    return 7;
  }
  if (main == 'Thunderstorm' ||
      main == 'Drizzle' ||
      main == 'Rain' ||
      (id >= 200 && id < 600)) {
    return 3;
  }
  return 8;
}

/// Noite local da cidade, usando nascer e pôr já convertidos para o fuso.
bool climateIsNight({
  required int timezoneSeconds,
  DateTime? sunrise,
  DateTime? sunset,
  DateTime? nowUtc,
}) {
  if (sunrise == null || sunset == null) {
    return false;
  }
  final localNow = (nowUtc ?? DateTime.now().toUtc())
      .add(Duration(seconds: timezoneSeconds));
  final nowMin = localNow.hour * 60 + localNow.minute;
  final riseMin = sunrise.hour * 60 + sunrise.minute;
  final setMin = sunset.hour * 60 + sunset.minute;
  return nowMin < riseMin || nowMin >= setMin;
}

/// Temperatura com uma casa decimal, no formato `30.5°`.
String climateTempLabel(double celsius) => '${celsius.toStringAsFixed(1)}°';

/// Sensação térmica no campo de texto da tela de Clima.
String climateFeelsLikeLabel(double celsius) =>
    'Sensação ${climateTempLabel(celsius)}';

/// Umidade no campo de texto da tela de Clima.
String climateHumidityLabel(int humidity) =>
    'Umidade ${humidity.clamp(0, 100)}%';

/// Mínima no campo de texto da tela de Clima.
String climateMinLabel(double celsius) => 'Mín ${climateTempLabel(celsius)}';

/// Máxima no campo de texto da tela de Clima.
String climateMaxLabel(double celsius) => 'Máx ${climateTempLabel(celsius)}';

/// Horário `HH:mm` no fuso da cidade, ou `--:--` quando a API omite o valor.
String climateClockLabel(DateTime? time) {
  if (time == null) {
    return '--:--';
  }
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Nascer do sol no campo de texto da tela de Clima.
String climateSunriseLabel(DateTime? time) =>
    'Nascer ${climateClockLabel(time)}';

/// Pôr do sol no campo de texto da tela de Clima.
String climateSunsetLabel(DateTime? time) => 'Pôr ${climateClockLabel(time)}';
