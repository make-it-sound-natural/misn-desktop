import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';

/// Says that [provider] has refused its key, and why.
class RefusedKeyNote extends StatelessWidget {
  /// Creates the note.
  const RefusedKeyNote({
    required this.provider,
    required this.reason,
    required this.onChangeKey,
    super.key,
  });

  /// Whoever has refused its key.
  final ProviderListing provider;

  /// What the provider says about it.
  final String reason;

  /// Asks for another key.
  final VoidCallback onChangeKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The words of the provider go into the middle of a sentence.
    final words = reason.replaceFirst(RegExp(r'\.$'), '');
    return AppNote(
      hue: AppPalette.of(context).red,
      sign: AppMarkPose.error,
      title: l10n.providerRejectedKey(provider.name),
      message: l10n.authFailureNote(words, provider.name),
      actions: [
        FilledButton(
          onPressed: provider.keyStatus == ApiKeyStatus.locked
              ? null
              : onChangeKey,
          child: Text(l10n.changeApiKeyAction),
        ),
      ],
    );
  }
}

/// Says what is [missing] before anything can be rewritten, and helps to add
/// it.
class MissingSetupNote extends StatelessWidget {
  /// Creates the note. The [provider] is the one of the selected model.
  const MissingSetupNote({
    required this.missing,
    required this.provider,
    required this.onAddModel,
    required this.onSetKey,
    super.key,
  });

  /// What is missing.
  final MissingSetup missing;

  /// The provider of the selected model, if there is one.
  final ProviderListing? provider;

  /// Asks for a model.
  final VoidCallback onAddModel;

  /// Asks for the key of a provider.
  final ValueChanged<ProviderListing> onSetKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = this.provider;
    final name = provider?.name ?? '';
    final (title, message) = switch (missing) {
      MissingSetup.models => (l10n.noModelsYet, l10n.noModelsYetDescription),
      MissingSetup.visibleModels => (
        l10n.allModelsHidden,
        l10n.allModelsHiddenDescription,
      ),
      MissingSetup.key => (name, l10n.apiKeyRequired),
      MissingSetup.keychain => (
        l10n.keychainUnavailable,
        l10n.keychainUnavailableDescription(name),
      ),
    };
    return AppNote(
      hue: AppPalette.of(context).pink,
      title: title,
      message: message,
      actions: [
        if (missing == MissingSetup.models)
          FilledButton(
            onPressed: onAddModel,
            child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addModel),
          ),
        if (missing == MissingSetup.key && provider != null)
          FilledButton(
            onPressed: () => onSetKey(provider),
            child: Text(l10n.setApiKeyAction),
          ),
      ],
    );
  }
}
