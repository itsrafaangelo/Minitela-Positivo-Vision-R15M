import 'dart:async';

import 'serial/linux_serial.dart';

class AppException implements Exception {
  AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

String explain(Object error) {
  if (error is AppException || error is SerialException) {
    return error.toString();
  }
  if (error is TimeoutException) {
    return 'A tela não respondeu. Confira se a porta escolhida é a da Minitela.';
  }
  return 'Algo falhou: $error';
}

String batteryLabel(String status) {
  switch (status) {
    case 'Charging':
      return 'Carregando';
    case 'Discharging':
      return 'Em uso';
    case 'Full':
      return 'Cheia';
    case 'Not charging':
      return 'Na tomada';
    case '':
      return 'Sem leitura';
    default:
      return status;
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatUptime(Duration uptime) {
  final hours = uptime.inHours;
  final minutes = uptime.inMinutes.remainder(60);
  return '${hours}h ${minutes}min';
}
