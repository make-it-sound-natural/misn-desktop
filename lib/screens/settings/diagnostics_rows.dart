import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Settings rows for collecting and managing local diagnostics.
class DiagnosticsSettingsRows extends StatefulWidget {
  /// Creates the diagnostics settings rows.
  const DiagnosticsSettingsRows({super.key});

  @override
  State<DiagnosticsSettingsRows> createState() =>
      _DiagnosticsSettingsRowsState();
}

class _DiagnosticsSettingsRowsState extends State<DiagnosticsSettingsRows> {
  final _shortcutService = ShortcutService();

  bool? _enabled;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadEnabled());
  }

  Future<void> _loadEnabled() async {
    final enabled = await _shortcutService.getDiagnosticsEnabled();
    if (mounted) {
      setState(() => _enabled = enabled);
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    setState(() => _saving = true);
    final saved = await _shortcutService.setDiagnosticsEnabled(
      enabled: enabled,
    );
    if (!mounted) return;

    setState(() {
      _saving = false;
      if (saved) _enabled = enabled;
    });

    if (!saved && enabled) {
      showAppToast(
        context,
        AppLocalizations.of(context)!.logsFolderCreateFailed,
        kind: AppToastKind.warning,
      );
    }
  }

  Future<void> _showFolder() async {
    final shown = await _shortcutService.showDiagnosticsFolder();
    if (!mounted || shown) return;

    showAppToast(
      context,
      AppLocalizations.of(context)!.logsFolderCreateFailed,
      kind: AppToastKind.warning,
    );
  }

  Future<void> _deleteLogs() async {
    final deleted = await _shortcutService.deleteDiagnostics();
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    showAppToast(
      context,
      deleted ? l10n.logsDeleted : l10n.logsDeleteFailed,
      kind: deleted ? AppToastKind.success : AppToastKind.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = _enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSettingsRow(
          leading: const AppSettingsRowIcon(icon: Icons.bug_report_outlined),
          title: l10n.diagnosticLogs,
          subtitleWidget: Text(
            l10n.diagnosticLogsDescription,
            style: AppTextStyles.rowSubtitleOf(context),
          ),
          trailing: enabled == null
              ? const SizedBox(width: 52, height: AppSizes.compactRowHeight)
              : Semantics(
                  label: l10n.diagnosticLogs,
                  child: Switch(
                    key: const Key('diagnosticLogs-switch'),
                    value: enabled,
                    onChanged: _saving ? null : _setEnabled,
                  ),
                ),
        ),
        const AppSettingsDivider(),
        AppSettingsRow(
          leading: const AppSettingsRowIcon(icon: Icons.folder_open_rounded),
          title: l10n.diagnosticLogFiles,
          // The title slot bounds the layout to the space after the icon.
          titleWidget: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            overflowSpacing: AppSpacing.xs,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              Text(
                l10n.diagnosticLogFiles,
                style: AppTextStyles.rowTitleOf(context),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xxs,
                children: [
                  TextButton(
                    key: const Key('diagnosticLogs-showInFinder'),
                    onPressed: _showFolder,
                    child: Text(l10n.showInFinder),
                  ),
                  TextButton(
                    key: const Key('diagnosticLogs-delete'),
                    onPressed: _deleteLogs,
                    child: Text(l10n.deleteLogs),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
