import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// The parts of the app that AppKit draws have the colours in Swift files of
/// their own. Nothing but these tests would notice that they differ.
void main() {
  /// All colours in [text], in the order in which they are written.
  List<Color> coloursIn(String text) => [
    for (final match in RegExp('0x([0-9A-F]{6})').allMatches(text))
      Color(0xFF000000 | int.parse(match[1]!, radix: 16)),
  ];

  /// The light or the dark one of the palettes in a Swift file.
  String paletteIn(String file, String name) {
    final source = File('macos/Runner/$file.swift').readAsStringSync();
    final start = source.indexOf('static let $name = $file(');
    expect(start, isNot(-1), reason: '$file has no palette "$name"');
    return source.substring(start, source.indexOf('\n    )\n', start));
  }

  /// What stands behind the name of an argument, up to the end of its line.
  String argument(String palette, String name) =>
      RegExp('^ +$name: (.*)', multiLine: true).firstMatch(palette)![1]!;

  for (final (name, palette) in [
    ('light', AppPalette.light),
    ('dark', AppPalette.dark),
  ]) {
    test('the bubble has the $name colours of the app', () {
      final bubble = paletteIn('BubblePalette', name);

      expect(coloursIn(argument(bubble, 'ground')), [palette.raised]);
      expect(coloursIn(argument(bubble, 'ink')), [palette.ink]);
      expect(coloursIn(argument(bubble, 'dim')), [palette.dim]);
      expect(coloursIn(argument(bubble, 'stopped')), [palette.grey]);
      expect(coloursIn(argument(bubble, 'ring')), palette.ring);
      for (final tone in CorrectionVariantKind.values) {
        final hue = palette.ofTone(tone);
        expect(
          coloursIn(argument(bubble, r'\.' + tone.name)),
          [hue.ink, hue.solid, hue.onSolid, hue.line],
          reason: tone.name,
        );
      }
    });

    test('the windows have the $name colours of the app', () {
      final window = paletteIn('WindowPalette', name);
      final soft = palette.isDark ? palette.muteStrong : palette.mute;

      expect(coloursIn(argument(window, 'page')), [palette.page]);
      expect(coloursIn(argument(window, 'raised')), [palette.raised]);
      expect(coloursIn(argument(window, 'ink')), [palette.ink]);
      expect(coloursIn(argument(window, 'dim')), [palette.dim]);
      expect(coloursIn(argument(window, 'line')), [palette.line]);
      expect(coloursIn(argument(window, 'bad')), [palette.bad]);
      expect(coloursIn(argument(window, 'solid')), [palette.ink, palette.page]);
      expect(coloursIn(argument(window, 'soft')), [soft, palette.ink]);
    });
  }
}
