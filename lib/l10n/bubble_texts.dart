import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

/// The words of the bubble that macOS draws beside the pointer.
extension BubbleTexts on AppLocalizations {
  /// All words of the bubble, by the names that `BubbleTexts.swift` reads.
  Map<String, String> get bubbleTexts => {
    for (final kind in CorrectionVariantKind.values)
      kind.wireValue: correctionVariantLabel(kind),
    'contextReplaced': statusContextReplaced,
    'contextAppended': statusContextAppended,
    'copied': bubbleNotReplaced,
    'rewriting': bubbleRewriting,
    'copying': bubbleCopying,
    'done': bubbleDone,
    'windowChanged': bubbleWindowChanged,
    'setup': bubbleSetup,
    'language': bubbleLanguage,
    'misnSignIn': misnSignIn,
    'misnQuota': misnQuota,
    'misnInput': misnInput,
    'misnLength': misnLength,
    'misnRate': misnRate,
    'misnModel': misnModel,
    'misnUnavailable': misnUnavailable,
    'misnTerms': misnTerms,
    'misnGuest': misnGuest,
    'misnKeychain': misnSessionError,
    'auth': bubbleAuth,
    'offline': bubbleOffline,
    'notEditable': notEditableGeneric,
    'error': bubbleError,
  };
}
