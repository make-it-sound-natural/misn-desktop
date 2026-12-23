import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

/// Localized labels for built-in correction variants.
extension CorrectionVariantLocalizations on AppLocalizations {
  /// Returns the localized display label for a known variant kind.
  String correctionVariantLabel(CorrectionVariantKind kind) {
    return switch (kind) {
      CorrectionVariantKind.balanced => balanced,
      CorrectionVariantKind.casual => casual,
      CorrectionVariantKind.formal => formal,
      CorrectionVariantKind.concise => concise,
    };
  }

  /// Returns a short line that says what a known variant kind is good for.
  String correctionVariantHint(CorrectionVariantKind kind) {
    return switch (kind) {
      CorrectionVariantKind.balanced => balancedHint,
      CorrectionVariantKind.casual => casualHint,
      CorrectionVariantKind.formal => formalHint,
      CorrectionVariantKind.concise => conciseHint,
    };
  }

  /// Returns a localized label when possible, otherwise the variant fallback.
  String correctionVariantDisplayLabel(CorrectionVariant variant) {
    final kind = variant.kind;
    if (kind == null) return variant.label;
    return correctionVariantLabel(kind);
  }
}
