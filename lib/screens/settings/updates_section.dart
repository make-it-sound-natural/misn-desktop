import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_switch_row.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/keeps_focus_while_off.dart';

/// Looks for a new version of the app, now or by itself.
class UpdatesSettingsSection extends StatefulWidget {
  /// Creates the rows about updates.
  const UpdatesSettingsSection({super.key});

  @override
  State<UpdatesSettingsSection> createState() => _UpdatesSettingsSectionState();
}

class _UpdatesSettingsSectionState extends State<UpdatesSettingsSection> {
  /// How long the row says what a check has found.
  static const _outcomeTime = Duration(seconds: 3);

  /// How long a check may take. The updater gives up after a minute when its
  /// server is silent.
  static const _patience = Duration(seconds: 70);

  final _updateService = UpdateService();
  late final AppLifecycleListener _lifecycle;

  UpdateCheckState _state = UpdateCheckState.idle;
  Timer? _backToIdle;

  /// Counts the checks. The answer of a check that is not the last one any
  /// more is thrown away.
  int _checks = 0;

  /// Why the last check has failed, in the words of the updater. Empty when
  /// its server did not respond, or when it knows no reason.
  String _reason = '';

  DateTime? _lastCheck;

  /// Null until the settings are known.
  bool? _isAutomatic;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _readLastCheck);
    if (_updateService.cachedSettingsSnapshot case final settings?) {
      _apply(settings);
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _backToIdle?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await _updateService.loadSettingsSnapshot();
    if (!mounted) return;
    setState(() => _apply(settings));
    await _readLastCheck();
  }

  void _apply(UpdateSettingsSnapshot settings) {
    _isAutomatic = settings.automaticUpdateChecks;
    _rememberCheck(settings.lastUpdateCheck);
  }

  /// Reads the time of the last check anew. The settings are as old as the
  /// app, which may run for days and looks for updates by itself.
  Future<void> _readLastCheck() async {
    final lastCheck = await _updateService.getLastUpdateCheck();
    if (mounted) setState(() => _rememberCheck(lastCheck));
  }

  /// An older [time] than the known one changes nothing. It comes from the
  /// cached settings, or from an answer that is late.
  void _rememberCheck(DateTime? time) {
    final known = _lastCheck;
    if (time == null || (known != null && known.isAfter(time))) return;
    _lastCheck = time;
  }

  Future<void> _check() async {
    if (_state == UpdateCheckState.checking) return;
    final check = ++_checks;
    _show(UpdateCheckState.checking, _patience);
    final result = await _updateService.checkForUpdates();
    if (!mounted || check != _checks) return;
    if (result.outcome
        case UpdateCheckOutcome.upToDate || UpdateCheckOutcome.found) {
      _rememberCheck(DateTime.now());
    }
    switch (result.outcome) {
      case UpdateCheckOutcome.upToDate:
        _show(UpdateCheckState.upToDate, _outcomeTime);
      case UpdateCheckOutcome.failed:
        _reason = result.error?.trim() ?? '';
        _show(UpdateCheckState.error, _outcomeTime);
      case UpdateCheckOutcome.found || UpdateCheckOutcome.stopped:
        // The window of the updater has said everything.
        _backToIdle?.cancel();
        setState(() => _state = UpdateCheckState.idle);
        unawaited(_readLastCheck());
    }
  }

  /// Shows [state] for [time], then the row as usual.
  void _show(UpdateCheckState state, Duration time) {
    setState(() => _state = state);
    _backToIdle?.cancel();
    _backToIdle = Timer(
      time,
      () => setState(() => _state = UpdateCheckState.idle),
    );
  }

  void _setAutomatic(bool isAutomatic) {
    setState(() => _isAutomatic = isAutomatic);
    unawaited(_updateService.setAutomaticUpdateChecks(enabled: isAutomatic));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsRows(
      children: [
        AppSettingsRow(
          leading: AppStateSign(pose: _pose),
          title: _titleIn(l10n),
          subtitle: _noteIn(l10n),
          longestSubtitle: AppParagraph(l10n.updateServerUnreachable),
          isLive: true,
          trailing: KeepsFocusWhileOff(
            child: FilledButton(
              onPressed: _state == UpdateCheckState.checking ? null : _check,
              child: Text(l10n.checkButton),
            ),
          ),
        ),
        SettingsSwitchRow(
          id: 'automaticUpdateChecks',
          name: l10n.automaticChecks,
          note: l10n.automaticChecksSubtitle,
          isOn: _isAutomatic,
          onChanged: _setAutomatic,
        ),
      ],
    );
  }

  AppMarkPose get _pose => switch (_state) {
    UpdateCheckState.idle => AppMarkPose.rest,
    UpdateCheckState.checking => AppMarkPose.running,
    UpdateCheckState.upToDate => AppMarkPose.success,
    UpdateCheckState.error => AppMarkPose.error,
  };

  String _titleIn(AppLocalizations l10n) => switch (_state) {
    UpdateCheckState.idle => l10n.checkForUpdates,
    UpdateCheckState.checking => l10n.checkingUpdates,
    UpdateCheckState.upToDate => l10n.upToDate,
    UpdateCheckState.error => l10n.checkFailed,
  };

  String _noteIn(AppLocalizations l10n) {
    if (_state == UpdateCheckState.error) {
      return _reason.isEmpty ? l10n.updateServerUnreachable : _reason;
    }
    final lastCheck = _lastCheck;
    if (lastCheck == null) {
      // An empty line keeps the room until the settings are known.
      return _isAutomatic == null ? '' : l10n.lastCheckedNever;
    }
    final past = DateTime.now().difference(lastCheck);
    if (past.inMinutes < 1) return l10n.lastCheckedJustNow;
    if (past.inHours < 1) return l10n.lastCheckedMinutesAgo(past.inMinutes);
    if (past.inDays < 1) return l10n.lastCheckedHoursAgo(past.inHours);
    return l10n.lastCheckedDaysAgo(past.inDays);
  }
}
