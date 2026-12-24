import 'package:intl/intl.dart' show NumberFormat;
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';

/// Speaks about providers and models in the language of the app.
extension ModelCatalogLocalizations on AppLocalizations {
  /// How long a model takes on average.
  String averageTimeText(double seconds) =>
      latencyAvg(NumberFormat('0.0', localeName).format(seconds));

  /// Why a provider or a model cannot be saved.
  ///
  /// The services say it in English, in [fallback]. It is shown only for a
  /// [reason] that no user can meet.
  String catalogProblemText(
    CatalogValidationReason reason, {
    required String fallback,
  }) {
    return switch (reason) {
      CatalogValidationReason.modelSlugRequired => modelSlugRequired,
      CatalogValidationReason.modelSlugDuplicate => modelSlugDuplicate,
      CatalogValidationReason.providerNameRequired => providerNameRequired,
      CatalogValidationReason.providerNameInvalid => providerNameInvalid,
      CatalogValidationReason.providerUrlRequired => providerUrlRequired,
      CatalogValidationReason.providerUrlInvalid => providerUrlInvalid,
      CatalogValidationReason.notMutable => fallback,
    };
  }
}
