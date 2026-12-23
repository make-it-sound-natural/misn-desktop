import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/screen_recording_permission_guide.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Settings row for the screenshot that is sent with shortcut rewrites.
///
/// Every mode but Off needs the Screen Recording permission. Until macOS gives
/// it, the mode waits: the setting stays off, and a note helps to go on.
class ScreenshotContextSettingsRow extends StatefulWidget {
  /// Creates the screenshot context row.
  const ScreenshotContextSettingsRow({super.key});

  @override
  State<ScreenshotContextSettingsRow> createState() =>
      _ScreenshotContextSettingsRowState();
}

class _ScreenshotContextSettingsRowState
    extends State<ScreenshotContextSettingsRow> {
  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();
  late final SettingsStatus? _status;

  /// The mode that is on, or null until the saved one is read.
  ScreenshotContextMode? _mode;

  /// The mode that waits for the permission.
  ScreenshotContextMode? _waitingMode;

  /// Whether the last choice is still being handled: the user or macOS has not
  /// answered yet.
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _status = SettingsStatusScope.maybeRead(context);
    unawaited(_run(_load));
  }

  /// Runs [step] unless another one is still running.
  Future<void> _run(Future<void> Function() step) async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      await step();
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _load() async {
    final waitingMode = await _settingsService
        .getPendingScreenshotContextMode();
    final savedMode = await _settingsService.getScreenshotContextMode();
    if (mounted) {
      setState(() {
        _mode = savedMode;
        _waitingMode = waitingMode;
      });
    }
    // macOS answers later, and the permission may have come or gone since the
    // mode was saved.
    final checked = await _shortcutService.restoreScreenshotContextMode(
      _settingsService,
    );
    if (checked == null) return;
    _show(checked.mode, checked.status);
    unawaited(_status?.refresh());
  }

  void _change(ScreenshotContextMode mode) =>
      unawaited(_run(() => _choose(mode)));

  Future<void> _choose(ScreenshotContextMode mode) async {
    final l10n = AppLocalizations.of(context)!;
    if (mode == ScreenshotContextMode.off) {
      await _save(mode, ScreenRecordingPermissionStatus.granted);
      return;
    }
    // From one mode to another the user has agreed already.
    final isOff =
        (_mode ?? ScreenshotContextMode.off) == ScreenshotContextMode.off;
    if (isOff && !await _confirmEnable(l10n)) return;
    await _turnOn(mode, l10n);
  }

  Future<bool> _confirmEnable(AppLocalizations l10n) => showAppConsentDialog(
    context: context,
    title: l10n.screenshotContextEnableTitle,
    message: l10n.screenshotContextEnableMessage,
    confirmLabel: l10n.screenshotContextEnableConfirm,
    cancelLabel: l10n.cancel,
  );

  /// Turns [mode] on, or lets it wait for the permission.
  Future<void> _turnOn(
    ScreenshotContextMode mode,
    AppLocalizations l10n,
  ) async {
    // macOS may restart the app when it gives the permission.
    await _settingsService.setPendingScreenshotContextMode(mode);
    var status = await _shortcutService.requestScreenRecordingPermission(mode);
    if (status == ScreenRecordingPermissionStatus.manualGrantRequired) {
      // This can take a while, and the page stands beside the guide.
      _show(mode, status);
      unawaited(_status?.refresh());
      if (await _shortcutService.showScreenRecordingPermissionGuide(l10n)) {
        status = ScreenRecordingPermissionStatus.granted;
      }
    }
    await _save(mode, status);
    if (status == ScreenRecordingPermissionStatus.unsupported && mounted) {
      showAppToast(context, l10n.screenRecordingPermissionUnsupported);
    }
  }

  /// Shows and stores what [status] makes of [mode].
  Future<void> _save(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) async {
    _show(mode, status);
    await _shortcutService.saveScreenshotContextMode(
      _settingsService,
      mode,
      status,
    );
    unawaited(_status?.refresh());
  }

  void _show(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) {
    if (!mounted) return;
    setState(() {
      _mode = status == ScreenRecordingPermissionStatus.granted
          ? mode
          : ScreenshotContextMode.off;
      _waitingMode = status.isPending ? mode : null;
    });
  }

  static String _labelOf(ScreenshotContextMode mode, AppLocalizations l10n) =>
      switch (mode) {
        ScreenshotContextMode.off => l10n.screenshotContextOff,
        ScreenshotContextMode.fieldArea => l10n.screenshotContextFieldArea,
        ScreenshotContextMode.activeApplication =>
          l10n.screenshotContextApplication,
        ScreenshotContextMode.fullScreen => l10n.screenshotContextFullScreen,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final waitingMode = _waitingMode;
    return AppSettingsRow(
      title: l10n.screenshotContext,
      subtitle: l10n.screenshotContextHelper,
      isWide: true,
      trailing: Column(
        // The saved mode is chosen from the start, nothing slides or unfolds
        // while the page opens.
        key: ValueKey(_mode != null),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSegmentedControl<ScreenshotContextMode>(
            key: const Key('screenshotContextModeField'),
            semanticLabel: l10n.screenshotContext,
            isExpanded: true,
            segments: [
              for (final mode in ScreenshotContextMode.values)
                AppSegment(value: mode, label: _labelOf(mode, l10n)),
            ],
            selected: _mode,
            onChanged: _change,
            // Off is chosen while a mode waits. A click on it takes the wait
            // back.
            onChosenAgain: waitingMode == null
                ? null
                : () => _change(ScreenshotContextMode.off),
          ),
          AppFold(
            child: waitingMode == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppNote(
                      hue: AppPalette.of(context).pink,
                      message: l10n.screenshotContextPendingPermission(
                        _labelOf(waitingMode, l10n),
                      ),
                      actions: [
                        FilledButton(
                          onPressed: () => unawaited(
                            _run(() => _turnOn(waitingMode, l10n)),
                          ),
                          child: Text(l10n.onboardingScreenshotOpenSettings),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
