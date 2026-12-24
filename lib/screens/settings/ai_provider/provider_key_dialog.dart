import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/saving_dialog.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';

/// Asks for the API key of [provider] and saves it with [save].
///
/// The result is the saved key, empty when the user has removed it. It is null
/// when nothing has changed.
Future<String?> showProviderKeyDialog(
  BuildContext context, {
  required ProviderListing provider,
  required Future<void> Function(String key) save,
}) => showAppDialog(
  context: context,
  builder: (_) => _ProviderKeyDialog(provider: provider, save: save),
);

class _ProviderKeyDialog extends StatefulWidget {
  const _ProviderKeyDialog({required this.provider, required this.save});

  final ProviderListing provider;
  final Future<void> Function(String key) save;

  @override
  State<_ProviderKeyDialog> createState() => _ProviderKeyDialogState();
}

class _ProviderKeyDialogState extends State<_ProviderKeyDialog> {
  /// It starts empty: a saved key is never shown again.
  final _key = DialogField();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<String?> _save() async {
    final key = _key.value;
    final l10n = AppLocalizations.of(context)!;
    try {
      await widget.save(key);
      return key;
    } on PlatformException {
      _key.problem = l10n.keychainUnavailable;
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasKey = widget.provider.keyStatus == ApiKeyStatus.saved;
    return SavingDialog(
      title: hasKey ? l10n.changeApiKeyAction : l10n.setApiKeyAction,
      subtitle: l10n.providerKeyDialogSubtitle(widget.provider.name),
      saveLabel: l10n.save,
      saveKey: const Key('apiProvider-saveKey'),
      onSave: _save,
      fields: [_key],
      contentBuilder: (submit) => [
        AppFieldBox(
          key: const Key('apiProvider-keyDialogField'),
          label: l10n.apiKey,
          controller: _key.text,
          focusNode: _key.focus,
          autofocus: true,
          obscureText: true,
          note: hasKey ? l10n.apiKeyRemoveHint : null,
          error: _key.problem,
          onChanged: (_) => setState(() => _key.problem = null),
          // An Enter that is still held from opening the dialog must not
          // remove the saved key. The button does.
          onSubmitted: (_) => _key.value.isEmpty ? null : submit(),
        ),
      ],
    );
  }
}
