import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/screens/settings/diagnostics_rows.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/prompt_edit_dialog.dart';

/// The instructions for the model and the logs of the app.
class AdvancedSettingsSection extends StatefulWidget {
  /// Creates the rows of the page for advanced settings.
  const AdvancedSettingsSection({super.key});

  @override
  State<AdvancedSettingsSection> createState() =>
      _AdvancedSettingsSectionState();
}

class _AdvancedSettingsSectionState extends State<AdvancedSettingsSection> {
  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();

  /// The prompt of the user, empty while the app uses its own. Null until it
  /// is known.
  String? _customPrompt;
  String _defaultPrompt = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final (customPrompt, defaultPrompt) = await (
      _settingsService.getCustomPrompt(),
      _shortcutService.getDefaultPrompt(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _customPrompt = customPrompt;
      _defaultPrompt = defaultPrompt;
    });
  }

  Future<void> _edit() async {
    final currentPrompt = _customPrompt;
    if (currentPrompt == null) return;
    final prompt = await showAppDialog<String>(
      context: context,
      builder: (context) => PromptEditDialog(
        currentPrompt: currentPrompt,
        defaultPrompt: _defaultPrompt,
      ),
    );
    if (prompt != null) await _save(prompt);
  }

  Future<void> _save(String prompt) async {
    await _settingsService.setCustomPrompt(prompt);
    await _shortcutService.setCustomPrompt(prompt);
    if (!mounted) return;
    setState(() => _customPrompt = prompt);
    final l10n = AppLocalizations.of(context)!;
    showAppToast(
      context,
      prompt.isEmpty ? l10n.promptReset : l10n.promptSaved,
      kind: AppToastKind.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final account = _shortcutService.account;
    return AppSettingsRows(
      children: [
        if (account == null || account.mode == ProcessingMode.byok)
          AppSettingsRow(
            title: l10n.customPrompt,
            subtitle: switch (_customPrompt) {
              // An empty line keeps the room.
              null => '',
              '' => l10n.usingDefault,
              _ => l10n.customPromptActive,
            },
            trailing: OutlinedButton(
              onPressed: _edit,
              child: Text(l10n.editPrompt),
            ),
          )
        else
          AppParagraph(l10n.misnPromptOwnOnly),
        const DiagnosticsSettingsRows(),
      ],
    );
  }
}
