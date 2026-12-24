import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/saving_dialog.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';
import 'package:make_it_sound_natural/widgets/app_field_note.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

/// A model with its provider, as the user has typed it.
typedef ModelValues = ({ProviderListing provider, String slug});

/// Asks for a new model, or for another name of the model [oldSlug], and saves
/// it with [save].
///
/// For a new model the user chooses one of the [providers]. At first that is
/// [provider]. The provider of a saved model never changes.
///
/// The result is null when nothing has changed.
Future<ModelValues?> showProviderModelDialog(
  BuildContext context, {
  required ProviderListing? provider,
  required Future<void> Function(ModelValues values) save,
  List<ProviderListing> providers = const [],
  String? oldSlug,
}) => showAppDialog(
  context: context,
  builder: (_) => _ProviderModelDialog(
    provider: provider,
    save: save,
    providers: providers,
    oldSlug: oldSlug,
  ),
);

class _ProviderModelDialog extends StatefulWidget {
  const _ProviderModelDialog({
    required this.provider,
    required this.save,
    required this.providers,
    required this.oldSlug,
  });

  final ProviderListing? provider;
  final Future<void> Function(ModelValues values) save;
  final List<ProviderListing> providers;
  final String? oldSlug;

  @override
  State<_ProviderModelDialog> createState() => _ProviderModelDialogState();
}

class _ProviderModelDialogState extends State<_ProviderModelDialog> {
  late final _slug = DialogField(widget.oldSlug);
  late ProviderListing? _provider = widget.provider;

  @override
  void dispose() {
    _slug.dispose();
    super.dispose();
  }

  Future<ModelValues?> _save() async {
    final provider = _provider;
    if (provider == null) return null;
    final values = (provider: provider, slug: _slug.value);
    final l10n = AppLocalizations.of(context)!;
    try {
      await widget.save(values);
      return values;
    } on ModelCatalogValidationException catch (error) {
      _slug.problem = l10n.catalogProblemText(
        error.reason,
        fallback: error.message,
      );
      return null;
    }
  }

  void _choose(String id) => setState(() {
    _provider = widget.providers.firstWhere((provider) => provider.id == id);
    _slug.problem = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = _provider;
    final isNew = widget.oldSlug == null;
    return SavingDialog(
      title: isNew ? l10n.addModel : l10n.editModel,
      subtitleWidget: isNew || provider == null
          ? null
          : NameText(provider.name, style: AppTextStyles.dimOf(context)),
      saveLabel: isNew ? l10n.addModel : l10n.save,
      saveKey: const Key('apiProvider-saveModel'),
      canSave: provider != null,
      hasOtherChanges: provider?.id != widget.provider?.id,
      onSave: _save,
      fields: [_slug],
      contentBuilder: (submit) => [
        if (isNew)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppPopupSelect<String>(
                key: const Key('apiProvider-modelDialogProvider'),
                label: l10n.provider,
                value: provider?.id,
                placeholder: l10n.selectProviderHelper,
                options: [
                  for (final provider in widget.providers)
                    AppPopupOption(value: provider.id, label: provider.name),
                ],
                onChanged: _choose,
              ),
              const AppFieldNote(),
            ],
          ),
        AppFieldBox(
          key: const Key('apiProvider-modelDialogSlug'),
          label: l10n.modelSlug,
          controller: _slug.text,
          focusNode: _slug.focus,
          autofocus: true,
          // Only OpenRouter puts the vendor before the name. Everywhere else
          // such a name reaches the API as it is, and no model is found.
          note: l10n.modelSlugFormat(
            provider?.id == AppDefaults.openRouterProvider
                ? 'provider/model-id'
                : 'model-id',
          ),
          error: _slug.problem,
          errorKey: const Key('apiProvider-modelDialogError'),
          onChanged: (_) => setState(() => _slug.problem = null),
          onSubmitted: (_) => submit(),
        ),
      ],
    );
  }
}
