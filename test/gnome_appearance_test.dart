import 'package:material_ui/material_ui.dart';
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
    expect(theme.scaffoldBackgroundColor, const Color(0xFF222226));
    expect(theme.colorScheme.onSurface, const Color(0xFFFFFFFF));
  });

  test('monta a paleta com as cores lidas do GTK', () {
    final appearance = GnomeAppearance.fromGtk({
      'dark': true,
      'accent': [230, 45, 66, 255],
      'window': [34, 34, 38, 255],
      'view': [29, 29, 32, 255],
      'header': [46, 46, 50, 255],
      'sidebar': [46, 46, 50, 255],
      'card': [255, 255, 255, 20],
      'dialog': [54, 54, 58, 255],
      'text': [255, 255, 255, 255],
    });
    expect(appearance.accent, const Color(0xFFE62D42));
    expect(appearance.palette.window, const Color(0xFF222226));
    expect(appearance.palette.card, const Color(0x14FFFFFF));
    expect(appearance.isDark, isTrue);
  });

  test('aproxima a cor do Windows da paleta do GNOME', () {
    expect(nearestGnomeAccent(const Color(0xFFE81123)), 'red');
    expect(nearestGnomeAccent(const Color(0xFF0078D4)), 'blue');
  });
}
