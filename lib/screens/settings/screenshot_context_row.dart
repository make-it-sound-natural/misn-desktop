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
///
/// It shows the mode that native works with, so it never shows Off while a
/// screenshot may be taken. Off counts at any moment.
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

  /// The saved mode, or null until it is read.
  ScreenshotContextMode? _savedMode;

  /// The mode the row shows: the one native works with. The saved one stands in
  /// until native has been told one.
  ScreenshotContextMode? get _mode => _savedMode == null
      ? null
      : _shortcutService.nativeScreenshotContextMode.value ?? _savedMode;

  /// The mode that waits for the permission.
  ScreenshotContextMode? _waitingMode;

  /// The step that keeps the row busy, while the user or macOS has not
  /// answered yet. The permission helper does not keep it busy.
  Object? _step;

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

  /// Runs [step] unless another one is still running. With [takesOver] it runs
  /// anyway, and the other one is left to end by itself.
  Future<void> _run(
    Future<void> Function() step, {
    bool takesOver = false,
  }) async {
    if (_step != null && !takesOver) return;
    final own = _step = Object();
    try {
      await step();
    } finally {
      if (_step == own) _step = null;
    }
  }

  Future<void> _load() async {
    await _showSaved();
    // macOS answers later, and the permission may have come or gone since the
    // mode was saved.
    final checked = await _shortcutService.restoreScreenshotContextMode(
      _settingsService,
    );
    // A choice may have been saved while this look waited for its turn.
    if (checked == null) return _showSaved();
    _show(checked.mode, checked.status);
    unawaited(_status?.refresh());
  }

  void _change(ScreenshotContextMode mode) => unawaited(
    _run(
      () => _choose(mode),
      takesOver: mode == ScreenshotContextMode.off,
    ),
  );

  Future<void> _choose(ScreenshotContextMode mode) async {
    final l10n = AppLocalizations.of(context)!;
    if (mode == ScreenshotContextMode.off) return _turnOff(l10n);
    // From one mode to another the user has agreed already.
    final isOff =
        (_mode ?? ScreenshotContextMode.off) == ScreenshotContextMode.off;
    if (isOff && !await _confirmEnable(l10n)) return;
    await _turnOn(mode, l10n);
  }

  /// Shows and saves Off. When native fails, it goes back to what is saved.
  Future<void> _turnOff(AppLocalizations l10n) async {
    _show(ScreenshotContextMode.off, ScreenRecordingPermissionStatus.granted);
    try {
      await _shortcutService.saveScreenshotContextMode(
        _settingsService,
        ScreenshotContextMode.off,
        ScreenRecordingPermissionStatus.granted,
      );
      dismissAppToast(subject: ScreenshotContextSettingsRow);
      // A look that was in line before may have read what was saved until now.
      await _showSaved();
    } on PlatformException catch (error) {
      _log.warning('Could not save the screenshot context', error);
      await _showSaveFailed(l10n);
    }
    unawaited(_status?.refresh());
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
    final turnedOn = await _shortcutService.turnOnScreenshotContext(
      _settingsService,
      mode,
      waitedBefore: _waitingMode,
    );
    // A newer choice, made on this page when it was opened again, has it all.
    if (turnedOn == null) return;
    final (:status, :failure, :isOutdated) = turnedOn;
    if (failure == null) {
      dismissAppToast(subject: ScreenshotContextSettingsRow);
      _show(mode, status);
    } else {
      await _showSaveFailed(l10n, isOutdated: isOutdated);
    }
    unawaited(_status?.refresh());
    if (isOutdated()) return;
    switch (status) {
      case ScreenRecordingPermissionStatus.granted:
        break;
      case ScreenRecordingPermissionStatus.manualGrantRequired:
        await _openGuide(l10n, isOutdated);
      case ScreenRecordingPermissionStatus.unsupported:
        if (mounted) {
          showAppToast(context, l10n.screenRecordingPermissionUnsupported);
        }
    }
  }

  Future<void> _openGuide(
    AppLocalizations l10n,
    bool Function() isOutdated,
  ) async {
    final grant = await _shortcutService.grantScreenRecording(
      l10n,
      isDropped: isOutdated,
    );
    if (grant != PermissionGrant.notOpened || !mounted) return;
    showAppToast(
      context,
      l10n.openScreenRecordingSettings,
      kind: AppToastKind.error,
      subject: ScreenshotContextSettingsRow,
    );
  }

  /// Goes back to what is saved and says that native did not take the choice.
  Future<void> _showSaveFailed(
    AppLocalizations l10n, {
    bool Function()? isOutdated,
  }) async {
    await _showSaved();
    if (!mounted || (isOutdated?.call() ?? false)) return;
    showAppToast(
      context,
      l10n.screenshotContextSaveFailed,
      kind: AppToastKind.error,
      subject: ScreenshotContextSettingsRow,
    );
  }

  /// Shows what is saved.
  Future<void> _showSaved() async {
    final waitingMode = await _settingsService
        .getPendingScreenshotContextMode();
    final savedMode = await _settingsService.getScreenshotContextMode();
    if (!mounted) return;
    setState(() {
      _savedMode = savedMode;
      _waitingMode = waitingMode;
    });
  }

  void _show(
    ScreenshotContextMode mode,
    ScreenRecordingPermissionStatus status,
  ) {
    if (!mounted) return;
    setState(() {
      _savedMode = status == ScreenRecordingPermissionStatus.granted
          ? mode
          : ScreenshotContextMode.off;
      _waitingMode = status.isPending ? mode : null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _shortcutService.nativeScreenshotContextMode,
    builder: _buildRow,
  );

  Widget _buildRow(BuildContext context, Widget? child) {
    final l10n = AppLocalizations.of(context)!;
    final mode = _mode;
    final isOff = mode == ScreenshotContextMode.off;
    // A mode waits only while the setting is off.
    final waitingMode = isOff ? _waitingMode : null;
    return AppSettingsRow(
      title: l10n.screenshotContext,
      subtitle: l10n.screenshotContextHelper,
      isWide: true,
      trailing: Column(
        // The saved mode is chosen from the start, so the note does not unfold
        // while the page opens.
        key: ValueKey(mode != null),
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
            selected: mode,
            onChanged: _change,
            // Off may be shown while a mode waits, or is on its way to being
            // turned on, also from this page before it was opened again. A
            // click on it takes that back.
            onChosenAgain: isOff
                ? () => _change(ScreenshotContextMode.off)
                : null,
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
