import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

void main() {
  group('CorrectionVariantKind', () {
    test('parses known labels case-insensitively', () {
      expect(
        CorrectionVariantKind.tryParseLabel(' balanced '),
        CorrectionVariantKind.balanced,
      );
      expect(
        CorrectionVariantKind.tryParseLabel('CASUAL'),
        CorrectionVariantKind.casual,
      );
    });

    test('returns null for unknown labels', () {
      expect(CorrectionVariantKind.tryParseLabel('Custom'), isNull);
    });
  });
}
