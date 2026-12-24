/// Supported rewrite variant identities.
enum CorrectionVariantKind {
  /// Balanced style variant.
  balanced('Balanced'),

  /// Casual style variant.
  casual('Casual'),

  /// Formal style variant.
  formal('Formal'),

  /// Concise style variant.
  concise('Concise');

  const CorrectionVariantKind(this.wireValue);

  /// Stable generated/persisted value used by the Dart and Swift parsers.
  final String wireValue;

  /// Parses a persisted or generated variant value.
  static CorrectionVariantKind? tryParseLabel(String label) {
    final normalizedLabel = label.trim().toLowerCase();
    for (final kind in values) {
      if (kind.wireValue.toLowerCase() == normalizedLabel) {
        return kind;
      }
    }
    return null;
  }
}

/// A text in one of the styles.
class CorrectionVariant {
  /// Creates the [text] in the style [kind].
  const CorrectionVariant({required this.kind, required this.text});

  /// The style.
  final CorrectionVariantKind kind;

  /// The corrected text content.
  final String text;
}
