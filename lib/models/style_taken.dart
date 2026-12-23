import 'package:flutter/foundation.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

/// Another style that the user has taken outside of our window, in the bubble
/// beside the pointer or with its global shortcut.
@immutable
class StyleTaken {
  /// Creates the report.
  const StyleTaken({required this.kind, required this.isReplaced});

  /// The style.
  final CorrectionVariantKind kind;

  /// Whether its text stands in the other app now. Otherwise that app did not
  /// let us change anything, and the text is only on the clipboard.
  final bool isReplaced;
}
