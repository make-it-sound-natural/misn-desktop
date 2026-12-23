import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

/// Settings row for the App context mode: text read from the active app
/// through Accessibility and sent with shortcut rewrites.
class AccessibilityContextSettingsRow extends StatefulWidget {
  /// Creates the App context row.
  const AccessibilityContextSettingsRow({super.key});

  @override
  State<AccessibilityContextSettingsRow> createState() =>
      _AccessibilityContextSettingsRowState();
}

class _AccessibilityContextSettingsRowState
    extends State<AccessibilityContextSettingsRow> {
  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();

  /// Null until the saved mode is read.
  AccessibilityContextMode? _mode;

  /// Whether the question about nearby text is open.
  bool _isAsking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMode());
  }

  Future<void> _loadMode() async {
    final mode = await _settingsService.getAccessibilityContextMode();
    // A choice that was quicker than this is newer.
    if (!mounted || _mode != null) return;
    setState(() => _mode = mode);
  }

  Future<bool> _confirmNearbyEnable() {
    final l10n = AppLocalizations.of(context)!;
    return showAppConsentDialog(
      context: context,
      title: l10n.accessibilityContextNearbyEnableTitle,
      message: l10n.accessibilityContextEnableMessage,
      confirmLabel: l10n.accessibilityContextEnableConfirm,
      cancelLabel: l10n.cancel,
    );
  }

  Future<void> _changeMode(AccessibilityContextMode mode) async {
    if (_isAsking) return;
    // Nearby text can hold other people's messages, so it needs an explicit
    // opt-in. Field text is what the user is already editing.
    if (mode == AccessibilityContextMode.fieldAndNearby) {
      _isAsking = true;
      final isConfirmed = await _confirmNearbyEnable();
      _isAsking = false;
      if (!isConfirmed) return;
    }
    if (mounted) setState(() => _mode = mode);
    await _settingsService.setAccessibilityContextMode(mode);
    await _shortcutService.setAccessibilityContextMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsRow(
      title: l10n.accessibilityContext,
      subtitle: l10n.accessibilityContextHelper,
      isWide: true,
      trailing: KeyedSubtree(
        // The saved mode is chosen from the start, nothing slides while the
        // page opens.
        key: ValueKey(_mode != null),
        child: AppSegmentedControl<AccessibilityContextMode>(
          key: const Key('accessibilityContextModeField'),
          semanticLabel: l10n.accessibilityContext,
          isExpanded: true,
          segments: [
            for (final mode in AccessibilityContextMode.values)
              AppSegment(
                value: mode,
                label: switch (mode) {
                  AccessibilityContextMode.off => l10n.accessibilityContextOff,
                  AccessibilityContextMode.field =>
                    l10n.accessibilityContextField,
                  AccessibilityContextMode.fieldAndNearby =>
                    l10n.accessibilityContextFieldAndNearby,
                },
              ),
          ],
          selected: _mode,
          onChanged: (mode) => unawaited(_changeMode(mode)),
        ),
      ),
    );
  }
}
