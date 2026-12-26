import 'package:material_ui/material_ui.dart';

/// Identidade visual da minitela: papel quente, tinta e cobre.
class ScreenTheme {
  const ScreenTheme._();

  static const ink = Color(0xFF243044);
  static const muted = Color(0xFF6B5E52);
  static const line = Color(0xFFC4B09A);
  static const paper = Color(0xFFF6F1E8);
  static const header = Color(0xFFE7D3C0);
  static const accent = Color(0xFFB85C38);
  static const size = 240.0;

  static const titleStyle = TextStyle(
    color: ink,
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 20 / 19,
  );

  static const clockStyle = TextStyle(
    color: muted,
    fontSize: 15,
    height: 18 / 15,
  );

  static const labelStyle = TextStyle(
    color: muted,
    fontSize: 15,
    height: 18 / 15,
  );

  static const valueStyle = TextStyle(
    color: ink,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 26 / 22,
  );

  static const bodyStyle = TextStyle(
    color: ink,
    fontSize: 15,
    height: 22 / 15,
  );
}

String screenClockLabel(DateTime? time) {
  if (time == null) {
    return '--/-- --:--';
  }
  final day = time.day.toString().padLeft(2, '0');
  final month = time.month.toString().padLeft(2, '0');
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$day/$month $hour:$minute';
}
