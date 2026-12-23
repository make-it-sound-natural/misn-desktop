import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';

void main() {
  group('AppTheme', () {
    test('maps appearance theme mode to Material ThemeMode', () {
      expect(
        AppearanceThemeMode.system.materialThemeMode,
        ThemeMode.system,
      );
      expect(AppearanceThemeMode.light.materialThemeMode, ThemeMode.light);
      expect(AppearanceThemeMode.dark.materialThemeMode, ThemeMode.dark);
    });

    test('text follows the chosen menu font size', () {
      final usual = AppTheme.light(menuFontSize: 14).textTheme;
      final light = AppTheme.light(menuFontSize: 18);
      final dark = AppTheme.dark(menuFontSize: 18);

      expect(usual.bodyMedium?.fontSize, 13.5);
      expect(light.textTheme.bodyMedium?.fontSize, 13.5 * 18 / 14);
      expect(dark.textTheme.bodyMedium?.fontSize, 13.5 * 18 / 14);
      expect(dark.brightness, Brightness.dark);
    });

    test('small text never gets smaller than 11 px', () {
      final theme = AppTheme.light(menuFontSize: 12);

      expect(theme.textTheme.bodySmall?.fontSize, 11);
    });

    test('a line is a whole number of points high', () {
      for (
        var menuFontSize = AppDefaults.menuFontSizeMin;
        menuFontSize <= AppDefaults.menuFontSizeMax;
        menuFontSize += AppDefaults.menuFontSizeStep
      ) {
        final roles = AppTheme.light(menuFontSize: menuFontSize).textTheme;
        for (final style in [
          roles.headlineMedium,
          roles.headlineSmall,
          roles.titleLarge,
          roles.titleMedium,
          roles.bodyLarge,
          roles.bodyMedium,
          roles.bodySmall,
          roles.labelLarge,
        ]) {
          final height = style!.fontSize! * style.height!;
          expect(
            height,
            closeTo(height.roundToDouble(), 0.001),
            reason: '${style.fontSize} with a menu font of $menuFontSize',
          );
        }
      }
    });

    test('every text role uses the bundled font', () {
      final theme = AppTheme.light(menuFontSize: 14);
      final roles = theme.textTheme;

      for (final style in [
        roles.headlineMedium,
        roles.headlineSmall,
        roles.titleLarge,
        roles.titleMedium,
        roles.bodyLarge,
        roles.bodyMedium,
        roles.bodySmall,
        roles.labelLarge,
        theme.filledButtonTheme.style?.textStyle?.resolve({}),
        theme.outlinedButtonTheme.style?.textStyle?.resolve({}),
        theme.textButtonTheme.style?.textStyle?.resolve({}),
        theme.tooltipTheme.textStyle,
      ]) {
        expect(style?.fontFamily, AppFonts.family);
        expect(style?.letterSpacing, 0);
      }
    });
  });

  test('dialogs open behind a veil in the colour of the place', () {
    for (final (theme, palette, veil) in [
      (AppTheme.light(menuFontSize: 14), AppPalette.light, 0xD6E2F3E3),
      (AppTheme.dark(menuFontSize: 14), AppPalette.dark, 0xCC0E1B11),
    ]) {
      final green = AppButtonStyles(
        palette: palette,
        hue: palette.green,
        scale: 1,
      );

      expect(
        AppTheme.withButtons(theme, green).dialogTheme.barrierColor,
        isSameColorAs(Color(veil)),
      );
    }
  });

  for (final (name, theme, palette) in [
    ('light', AppTheme.light(menuFontSize: 14), AppPalette.light),
    ('dark', AppTheme.dark(menuFontSize: 14), AppPalette.dark),
  ]) {
    group('$name theme', () {
      test('takes its colours from the palette, not from a seed', () {
        final scheme = theme.colorScheme;

        expect(theme.extension<AppPalette>(), palette);
        expect(theme.scaffoldBackgroundColor, palette.page);
        expect(theme.dividerColor, palette.line);
        expect(scheme.surface, palette.page);
        expect(scheme.onSurface, palette.ink);
        expect(scheme.onSurfaceVariant, palette.dim);
        expect(scheme.surfaceTint, Colors.transparent);
      });

      test('keeps tooltips readable', () {
        final box = theme.tooltipTheme.decoration! as BoxDecoration;
        final words = theme.tooltipTheme.textStyle!.color!;

        expect(_contrastRatio(words, box.color!), greaterThanOrEqualTo(4.5));
      });

      for (final ground in AppGround.values) {
        test('buttons stay readable on ${ground.name}', () {
          for (final hue in [
            // A tint is always the field of a colour.
            if (ground != AppGround.tint && ground != AppGround.deep)
              palette.neutral,
            palette.blue,
            palette.orange,
            palette.purple,
            palette.green,
            palette.pink,
            palette.red,
          ]) {
            final below = switch (ground) {
              AppGround.page || AppGround.section => palette.page,
              AppGround.raised => palette.raised,
              AppGround.tint => hue.field,
              AppGround.deep => Color.lerp(hue.field, hue.solid, 0.15)!,
            };
            final styles = AppButtonStyles(
              palette: palette,
              hue: hue,
              scale: 1,
              ground: ground,
            );
            for (final (kind, fill, words) in styles.debugPairs) {
              // Nothing is deleted on a card with a text.
              if (ground == AppGround.deep && kind.startsWith('risky')) {
                continue;
              }
              // The fill under the pointer shows only while the pointer is
              // on the button, so it may be a little closer to the words.
              final isPassing = kind.endsWith('under the pointer');
              expect(
                _contrastRatio(words, Color.alphaBlend(fill, below)),
                greaterThanOrEqualTo(isPassing ? 4 : 4.5),
                reason: '$kind on ${ground.name}, solid ${hue.solid}',
              );
            }
          }
        });
      }
    });
  }
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final light = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final dark = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (light + 0.05) / (dark + 0.05);
}
