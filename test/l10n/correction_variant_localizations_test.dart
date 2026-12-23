import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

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
}
