import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

void main() {
  for (final (name, palette) in [
    ('light', AppPalette.light),
    ('dark', AppPalette.dark),
  ]) {
    group('$name palette', () {
      for (final (hue, colors) in [
        ('blue', palette.blue),
        ('orange', palette.orange),
        ('purple', palette.purple),
        ('green', palette.green),
        ('pink', palette.pink),
        ('red', palette.red),
        ('neutral', palette.neutral),
      ]) {
        test('$hue keeps text readable', () {
          expect(_contrast(colors.ink, colors.field), greaterThan(4.5));
          expect(_contrast(colors.ink, palette.page), greaterThan(4.5));
          expect(_contrast(colors.onSolid, colors.solid), greaterThan(4.5));
        });

        test('$hue keeps its line visible', () {
          expect(_contrast(colors.line, colors.field), greaterThan(2));
        });
      }

      test('keeps text readable outside the hues', () {
        for (final ground in [palette.page, palette.raised, palette.mute]) {
          expect(_contrast(palette.ink, ground), greaterThan(4.5));
          expect(_contrast(palette.dim, ground), greaterThan(4.5));
          expect(_contrast(palette.bad, ground), greaterThan(4.5));
        }
      });

      test('keeps its ink readable on the other grounds', () {
        for (final ground in [
          palette.muteStrong,
          palette.menu,
          palette.menuActive,
        ]) {
          expect(_contrast(palette.ink, ground), greaterThan(4.5));
        }
      });

      test('gives every style a hue of its own', () {
        final hues = CorrectionVariantKind.values.map(palette.ofTone).toSet();

        expect(hues, hasLength(CorrectionVariantKind.values.length));
      });
    });
  }

  testWidgets('follows the theme that is set', (tester) async {
    late AppPalette palette;
    Widget app(ThemeData theme) => Theme(
      data: theme,
      child: Builder(
        builder: (context) {
          palette = AppPalette.of(context);
          return const SizedBox();
        },
      ),
    );

    await tester.pumpWidget(app(ThemeData(brightness: Brightness.dark)));
    expect(palette.page, AppPalette.dark.page);

    final own = AppPalette.light.copyWith(page: Colors.yellow);
    await tester.pumpWidget(app(ThemeData(extensions: [own])));
    expect(palette.page, Colors.yellow);
  });

  test('turns into the other palette', () {
    final end = AppPalette.light.lerp(AppPalette.dark, 1);

    expect(end.page, AppPalette.dark.page);
    expect(end.blue, AppPalette.dark.blue);
    expect(end.ring, AppPalette.dark.ring);
  });
}

double _contrast(Color a, Color b) {
  final light = [a.computeLuminance(), b.computeLuminance()];
  return (light.reduce(math.max) + 0.05) / (light.reduce(math.min) + 0.05);
}
