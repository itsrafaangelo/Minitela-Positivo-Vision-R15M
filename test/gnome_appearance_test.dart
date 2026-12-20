import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/theme/adwaita_theme.dart';
import 'package:minitela/src/theme/gnome_appearance.dart';

void main() {
  test('interpreta a saída do gsettings', () {
    expect(parseGsettingsValue("'red'\n"), 'red');
    expect(parseGsettingsValue("'prefer-dark'"), 'prefer-dark');
    expect(isGnomeAppearanceChange("accent-color: 'blue'"), isTrue);
    expect(isGnomeAppearanceChange("gtk-theme: 'Adwaita'"), isFalse);
  });

  test('usa a cor de realce vermelha do GNOME', () {
    final appearance = GnomeAppearance.fromSettings(
      accentName: 'red',
      colorScheme: 'prefer-dark',
    );
    expect(appearance.accent, const Color(0xFFE62D42));
    expect(appearance.brightness, Brightness.dark);
  });

  test('cai no azul do Adwaita quando o realce é desconhecido', () {
    final appearance = GnomeAppearance.fromSettings(
      accentName: 'unknown',
      colorScheme: 'prefer-light',
    );
    expect(appearance.accentName, 'blue');
    expect(appearance.accent, const Color(0xFF3584E4));
    expect(appearance.brightness, Brightness.light);
  });

  test('o tema Adwaita usa o realce só na cor primária', () {
    final appearance = GnomeAppearance.fromSettings(
      accentName: 'red',
      colorScheme: 'prefer-dark',
    );
    final theme = adwaitaTheme(appearance);
    expect(theme.colorScheme.primary, const Color(0xFFE62D42));
    expect(theme.scaffoldBackgroundColor, AdwaitaColors.darkWindow);
    expect(theme.colorScheme.onSurface, AdwaitaColors.darkText);
  });

  test('aproxima a cor do Windows da paleta do GNOME', () {
    expect(nearestGnomeAccent(const Color(0xFFE81123)), 'red');
    expect(nearestGnomeAccent(const Color(0xFF0078D4)), 'blue');
  });
}
