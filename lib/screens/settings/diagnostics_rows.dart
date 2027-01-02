import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_switch_row.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/keeps_focus_while_off.dart';

/// Turns the logs of the app on and off, shows their folder and deletes them.
class DiagnosticsSettingsRows extends StatefulWidget {
  /// Creates the rows about the logs.
  const DiagnosticsSettingsRows({super.key});

  @override
  State<DiagnosticsSettingsRows> createState() =>
      _DiagnosticsSettingsRowsState();
}

class _DiagnosticsSettingsRowsState extends State<DiagnosticsSettingsRows> {
  final _shortcutService = ShortcutService();
  late final AppLifecycleListener _lifecycle;

  /// Null until the setting is known.
  bool? _isEnabled;
  bool _isSaving = false;

  /// Whether there is something to delete.
  bool _hasLogs = false;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    // New logs come from the rewrites in other apps.
    _lifecycle = AppLifecycleListener(onResume: _load);
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final (isEnabled, hasLogs) = await (
      _shortcutService.getDiagnosticsEnabled(),
      _shortcutService.hasDiagnostics(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _isEnabled = isEnabled;
      _hasLogs = hasLogs;
    });
  }

  Future<void> _setEnabled(bool isEnabled) async {
    setState(() => _isSaving = true);
    final isSaved = await _shortcutService.setDiagnosticsEnabled(
      enabled: isEnabled,
    );
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (!isSaved) return;
      _isEnabled = isEnabled;
      _hasLogs = _hasLogs || isEnabled;
    });
    if (isEnabled) _tellAboutFolder(isThere: isSaved);
  }

  Future<void> _showFolder() async {
    final isShown = await _shortcutService.showDiagnosticsFolder();
    if (mounted) _tellAboutFolder(isThere: isShown);
  }

  void _tellAboutFolder({required bool isThere}) {
    const subject = DiagnosticsSettingsRows;
    if (isThere) return dismissAppToast(subject: subject);
    showAppToast(
      context,
      AppLocalizations.of(context)!.logsFolderCreateFailed,
      kind: AppToastKind.error,
      subject: subject,
    );
  }

  Future<void> _delete() async {
    if (_isDeleting) return;
    _isDeleting = true;
    final isDeleted = await _shortcutService.deleteDiagnostics();
    _isDeleting = false;
    if (!mounted) return;
    if (isDeleted) setState(() => _hasLogs = false);
    final l10n = AppLocalizations.of(context)!;
    showAppToast(
      context,
      isDeleted ? l10n.logsDeleted : l10n.logsDeleteFailed,
      kind: isDeleted ? AppToastKind.success : AppToastKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsRows(
      children: [
        SettingsSwitchRow(
          id: 'diagnosticLogs',
          name: l10n.diagnosticLogs,
          // The switch stays on for later rewrites with an own key.
          note: [
            l10n.diagnosticLogsDescription,
            if (_shortcutService.account?.hosted ?? false) l10n.misnDiagnostics,
          ].join('\n'),
          isOn: _isEnabled,
          onChanged: _isSaving ? null : _setEnabled,
        ),
        AppSettingsRow(
          title: l10n.diagnosticLogFiles,
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                key: const Key('diagnosticLogs-showInFinder'),
                onPressed: _showFolder,
                child: AppButtonLabel(
                  icon: AppIcons.folder,
                  text: l10n.showInFinder,
                ),
              ),
              KeepsFocusWhileOff(
                child: OutlinedButton(
                  key: const Key('diagnosticLogs-delete'),
                  style: _riskyStyleIn(context),
                  onPressed: _hasLogs ? _delete : null,
                  child: AppButtonLabel(
                    icon: AppIcons.trash,
                    text: l10n.deleteLogs,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The words of a button that deletes warn under the pointer.
  static ButtonStyle _riskyStyleIn(BuildContext context) {
    final bad = AppPalette.of(context).bad;
    final words = WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)
          ? bad
          : null,
    );
    return ButtonStyle(foregroundColor: words, iconColor: words);
  }
}
