import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/screenshot_context_localizations.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/permission_guide.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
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
  static final Logger _log = getLogger('ScreenshotContextRow');
  late final SettingsStatus? _status;
  late final StreamSubscription<ScreenshotContextMode> _turnedOn;

  /// The mode that is on, or null until the saved one is read.
  ScreenshotContextMode? _mode;

  /// The mode that waits for the permission.
  ScreenshotContextMode? _waitingMode;

  /// Whether the last choice is still being handled: the user or macOS has not
  /// answered yet. The permission helper does not keep the row busy.
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _status = SettingsStatusScope.maybeRead(context);
    _turnedOn = _shortcutService.screenshotContextTurnedOnStream.listen((_) {
      dismissAppToast(subject: ScreenshotContextSettingsRow);
      unawaited(_showSaved());
    });
    // Not a step of [_run]: a click while macOS is asked counts, and the choice
    // outdates that look.
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_turnedOn.cancel());
    super.dispose();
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
    await _showSaved();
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
      await _save(
        mode,
        ScreenRecordingPermissionStatus.granted,
        waitedBefore: _waitingMode,
        l10n: l10n,
      );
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
    final waitedBefore = _waitingMode;
    // macOS may restart the app when it gives the permission.
    await _shortcutService.setWaitingScreenshotContextMode(
      _settingsService,
      mode,
    );
    final status = await _shortcutService.checkScreenRecordingPermission(mode);
    await _save(mode, status, waitedBefore: waitedBefore, l10n: l10n);
    switch (status) {
      case ScreenRecordingPermissionStatus.granted:
        break;
      case ScreenRecordingPermissionStatus.manualGrantRequired:
        await _openGuide(l10n);
      case ScreenRecordingPermissionStatus.unsupported:
        if (mounted) {
          showAppToast(context, l10n.screenRecordingPermissionUnsupported);
        }
    }
  }

  Future<void> _openGuide(AppLocalizations l10n) async {
    final grant = await _shortcutService.grantScreenRecording(l10n);
    if (grant != PermissionGrant.notOpened || !mounted) return;
    showAppToast(
      context,
      l10n.openScreenRecordingSettings,
      kind: AppToastKind.error,
      subject: ScreenshotContextSettingsRow,
    );
  }

  /// Shows and stores what [status] makes of [mode]. When native fails, the
  /// row goes back to the mode of before, and to the one that [waitedBefore].
  Future<void> _save(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status, {
    required ScreenshotContextMode? waitedBefore,
    required AppLocalizations l10n,
  }) async {
    _show(mode, status);
    try {
      await _shortcutService.saveScreenshotContextMode(
        _settingsService,
        mode,
        status,
      );
      dismissAppToast(subject: ScreenshotContextSettingsRow);
    } on PlatformException catch (error) {
      _log.warning('Could not save the screenshot context', error);
      // A mode without its permission goes on waiting.
      if (!status.isPending) {
        await _shortcutService.setWaitingScreenshotContextMode(
          _settingsService,
          waitedBefore,
        );
      }
      await _showSaved();
      if (mounted) {
        showAppToast(
          context,
          l10n.screenshotContextSaveFailed,
          kind: AppToastKind.error,
          subject: ScreenshotContextSettingsRow,
        );
      }
    }
    unawaited(_status?.refresh());
  }

  /// Shows what is saved.
  Future<void> _showSaved() async {
    final waitingMode = await _settingsService
        .getPendingScreenshotContextMode();
    final savedMode = await _settingsService.getScreenshotContextMode();
    if (!mounted) return;
    setState(() {
      _mode = savedMode;
      _waitingMode = waitingMode;
    });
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final waitingMode = _waitingMode;
    return AppSettingsRow(
      title: l10n.screenshotContext,
      subtitle: l10n.screenshotContextHelper,
      isWide: true,
      trailing: Column(
        // The saved mode is chosen from the start, so the note does not unfold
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
                AppSegment(
                  value: mode,
                  label: l10n.screenshotContextLabel(mode),
                ),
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
                        l10n.screenshotContextLabel(waitingMode),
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
