import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/saving_dialog.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';

/// What the user has typed about a provider. An empty key changes nothing.
typedef ProviderValues = ({String name, String baseUrl, String key});

/// Asks for a new provider, or for other values of the provider [old], and
/// saves them with [save].
///
/// The result is null when nothing has changed.
Future<ProviderValues?> showProviderDialog(
  BuildContext context, {
  required Future<void> Function(ProviderValues values) save,
  ProviderListing? old,
}) => showAppDialog(
  context: context,
  builder: (_) => _ProviderDialog(old: old, save: save),
);

class _ProviderDialog extends StatefulWidget {
  const _ProviderDialog({required this.old, required this.save});

  final ProviderListing? old;
  final Future<void> Function(ProviderValues values) save;

  @override
  State<_ProviderDialog> createState() => _ProviderDialogState();
}

class _ProviderDialogState extends State<_ProviderDialog> {
  late final _name = DialogField(widget.old?.name);
  late final _url = DialogField(widget.old?.entry.baseUrl);
  final _key = DialogField();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<ProviderValues?> _save() async {
    final values = (
      name: _name.value,
      baseUrl: _url.value,
      key: _key.value,
    );
    final l10n = AppLocalizations.of(context)!;
    // The service stops at the first problem. The user sees both at once.
    _name.problem = values.name.isEmpty ? l10n.providerNameRequired : null;
    _url.problem = values.baseUrl.isEmpty
        ? l10n.providerUrlRequired
        : _isAddress(values.baseUrl)
        ? null
        : l10n.providerUrlInvalid;
    if (_name.problem != null || _url.problem != null) return null;
    try {
      await widget.save(values);
      return values;
    } on ProviderCatalogValidationException catch (error) {
      const aboutUrl = {
        CatalogValidationReason.providerUrlRequired,
        CatalogValidationReason.providerUrlInvalid,
      };
      (aboutUrl.contains(error.reason) ? _url : _name).problem = l10n
          .catalogProblemText(error.reason, fallback: error.message);
    } on PlatformException {
      _key.problem = l10n.keychainUnavailable;
    }
    return null;
  }

  static bool _isAddress(String text) {
    final address = Uri.tryParse(text);
    return address != null &&
        address.isScheme('https') &&
        address.host.isNotEmpty &&
        !address.hasQuery &&
        !address.hasFragment;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final old = widget.old;
    final isLocked = old?.keyStatus == ApiKeyStatus.locked;
    const errorKey = Key('apiProvider-providerDialogError');
    return SavingDialog(
      title: old == null ? l10n.addProvider : l10n.editProvider,
      subtitle: l10n.addProviderDialogSubtitle,
      saveLabel: old == null ? l10n.addProvider : l10n.save,
      saveKey: const Key('apiProvider-saveProvider'),
      onSave: _save,
      fields: [_name, _url, _key],
      contentBuilder: (submit) => [
        AppFieldBox(
          key: const Key('apiProvider-providerNameField'),
          label: l10n.providerName,
          controller: _name.text,
          focusNode: _name.focus,
          autofocus: true,
          error: _name.problem,
          errorKey: errorKey,
          onChanged: (_) => setState(() => _name.problem = null),
          onSubmitted: (_) => submit(),
        ),
        AppFieldBox(
          key: const Key('apiProvider-providerBaseUrlField'),
          label: l10n.providerBaseUrl,
          controller: _url.text,
          focusNode: _url.focus,
          hint: 'https://api.example.com/v1',
          error: _url.problem,
          errorKey: errorKey,
          onChanged: (_) => setState(() => _url.problem = null),
          onSubmitted: (_) => submit(),
        ),
        AppFieldBox(
          key: const Key('apiProvider-providerKeyField'),
          label: l10n.apiKey,
          controller: _key.text,
          focusNode: _key.focus,
          obscureText: true,
          enabled: !isLocked,
          alert: isLocked ? l10n.keychainUnavailable : null,
          note: old?.keyStatus == ApiKeyStatus.saved
              ? l10n.apiKeyKeepHint
              : l10n.apiKeyLaterHint,
          error: _key.problem,
          errorKey: errorKey,
          onChanged: (_) => setState(() => _key.problem = null),
          onSubmitted: (_) => submit(),
        ),
      ],
    );
  }
}
