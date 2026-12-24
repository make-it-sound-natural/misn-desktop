import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';

void main() {
  test('says what each style is good for', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    expect(
      {
        for (final kind in CorrectionVariantKind.values)
          kind: l10n.correctionVariantHint(kind),
      },
      {
        CorrectionVariantKind.balanced: 'Clear and natural',
        CorrectionVariantKind.casual: 'Like a chat message',
        CorrectionVariantKind.formal: 'For letters and documents',
        CorrectionVariantKind.concise: 'Straight to the point',
      },
    );
  });

  test('says it in a few words, so that they fit into a small card', () {
    // The other languages are not written with the font of the app.
    for (final language in ['de', 'en', 'es', 'fr', 'pt', 'ru']) {
      final l10n = lookupAppLocalizations(Locale(language));
      for (final hint in [
        for (final kind in CorrectionVariantKind.values)
          l10n.correctionVariantHint(kind),
        l10n.noTextInStyle,
      ]) {
        final words = TextPainter(
          text: TextSpan(
            text: hint,
            style: const TextStyle(fontFamily: AppFonts.family, fontSize: 100),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        expect(
          words.width,
          lessThanOrEqualTo(100 * RewriteLayout.longestHint),
          reason: '$language: $hint',
        );
        words.dispose();
      }
    }
  });
}
