import 'dart:io';

import 'package:flutter/material.dart';

import 'gnome_appearance.dart';

/// Cores nomeadas do Adwaita no libadwaita 1.10.
class AdwaitaColors {
  const AdwaitaColors._();

  static const lightWindow = Color(0xFFFAFAFB);
  static const lightView = Color(0xFFFFFFFF);
  static const lightHeader = Color(0xFFFFFFFF);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightSidebar = Color(0xFFEBEBED);
  static const lightText = Color(0xFF000006);
  static const lightMuted = Color(0x99000006);

  static const darkWindow = Color(0xFF222226);
  static const darkView = Color(0xFF1D1D20);
  static const darkHeader = Color(0xFF2E2E32);
  static const darkCard = Color(0x14FFFFFF);
  static const darkSidebar = Color(0xFF2E2E32);
  static const darkText = Color(0xFFFFFFFF);
  static const darkMuted = Color(0xB3FFFFFF);

  static const destructive = Color(0xFFE01B24);
  static const success = Color(0xFF2EC27E);
  static const warning = Color(0xFFE5A50A);
}

ThemeData adwaitaTheme(GnomeAppearance appearance) {
  final dark = appearance.isDark;
  final accent = appearance.accent;
  final window = dark ? AdwaitaColors.darkWindow : AdwaitaColors.lightWindow;
  final view = dark ? AdwaitaColors.darkView : AdwaitaColors.lightView;
  final header = dark ? AdwaitaColors.darkHeader : AdwaitaColors.lightHeader;
  final card = dark ? AdwaitaColors.darkCard : AdwaitaColors.lightCard;
  final text = dark ? AdwaitaColors.darkText : AdwaitaColors.lightText;
  final muted = dark ? AdwaitaColors.darkMuted : AdwaitaColors.lightMuted;
  final outline = dark ? const Color(0x38FFFFFF) : const Color(0x33000006);
  final scheme = ColorScheme(
    brightness: appearance.brightness,
    primary: accent,
    onPrimary: Colors.white,
    secondary: accent,
    onSecondary: Colors.white,
    error: AdwaitaColors.destructive,
    onError: Colors.white,
    surface: window,
    onSurface: text,
    onSurfaceVariant: muted,
    outline: outline,
    outlineVariant: outline,
    surfaceContainerHighest:
        dark ? AdwaitaColors.darkHeader : AdwaitaColors.lightSidebar,
    surfaceContainerHigh: card,
    surfaceContainer: view,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: appearance.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: window,
    canvasColor: window,
    cardColor: dark ? const Color(0xFF2A2A2E) : AdwaitaColors.lightCard,
    dividerColor: outline,
    fontFamily: _fontFamily(),
    splashFactory: InkRipple.splashFactory,
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: header,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardTheme(
      color: dark ? const Color(0xFF2A2A2E) : AdwaitaColors.lightCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: accent.withOpacity(0.38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accent),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: text),
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: accent,
      thumbColor: accent,
      inactiveTrackColor: outline,
      overlayColor: accent.withOpacity(0.16),
      valueIndicatorColor: accent,
      valueIndicatorTextStyle: const TextStyle(color: Colors.white),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return dark ? const Color(0xFFDEDDDA) : const Color(0xFFFFFFFF);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return accent;
        }
        return dark ? const Color(0xFF4A4A4E) : const Color(0xFFC0BFBC);
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: accent,
      backgroundColor: dark ? const Color(0xFF2E2E32) : const Color(0xFFE6E6E8),
      disabledColor: outline,
      labelStyle: TextStyle(color: text, fontWeight: FontWeight.w600),
      secondaryLabelStyle:
          const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      side: BorderSide(color: outline),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      checkmarkColor: Colors.white,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: view,
      labelStyle: TextStyle(color: muted),
      hintStyle: TextStyle(color: muted),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: accent, width: 2),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          dark ? const Color(0xFF36363A) : AdwaitaColors.lightCard,
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xFF36363A) : AdwaitaColors.lightCard,
    ),
  );
}

String _fontFamily() {
  if (Platform.isWindows) {
    return 'Segoe UI';
  }
  return 'Adwaita Sans';
}

Color adwaitaWindowColor(GnomeAppearance appearance) {
  return appearance.isDark
      ? AdwaitaColors.darkWindow
      : AdwaitaColors.lightWindow;
}

Color adwaitaCardColor(GnomeAppearance appearance) {
  return appearance.isDark ? const Color(0xFF2A2A2E) : AdwaitaColors.lightCard;
}
