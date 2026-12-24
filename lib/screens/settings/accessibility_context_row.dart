import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/screens/settings/saved_choice.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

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
  /// Whether the question about nearby text is open.
  bool _isAsking = false;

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

  Future<void> _choose(
    AccessibilityContextMode mode,
    ValueChanged<AccessibilityContextMode> onChosen,
  ) async {
    if (_isAsking) return;
    // Nearby text can hold other people's messages, so it needs an explicit
    // opt-in. Field text is what the user is already editing.
    if (mode == AccessibilityContextMode.fieldAndNearby) {
      _isAsking = true;
      final isConfirmed = await _confirmNearbyEnable();
      _isAsking = false;
      if (!isConfirmed) return;
    }
    onChosen(mode);
  }

  Future<void> _save(AccessibilityContextMode mode) async {
    await ShortcutService().setAccessibilityContextMode(mode);
    await SettingsService().setAccessibilityContextMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SavedChoice<AccessibilityContextMode>(
      name: 'App context',
      read: SettingsService().getAccessibilityContextMode,
      save: _save,
      failure: l10n.accessibilityContextSaveFailed,
      takesEarlyChoice: true,
      builder: (context, saved, onChosen) => AppSettingsRow(
        title: l10n.accessibilityContext,
        subtitle: l10n.accessibilityContextHelper,
        isWide: true,
        trailing: KeyedSubtree(
          // The saved mode is chosen from the start, nothing slides while the
          // page opens.
          key: ValueKey(saved != null),
          child: AppSegmentedControl<AccessibilityContextMode>(
            key: const Key('accessibilityContextModeField'),
            semanticLabel: l10n.accessibilityContext,
            isExpanded: true,
            segments: [
              for (final mode in AccessibilityContextMode.values)
                AppSegment(
                  value: mode,
                  label: switch (mode) {
                    AccessibilityContextMode.off =>
                      l10n.accessibilityContextOff,
                    AccessibilityContextMode.field =>
                      l10n.accessibilityContextField,
                    AccessibilityContextMode.fieldAndNearby =>
                      l10n.accessibilityContextFieldAndNearby,
                  },
                ),
            ],
            selected: saved,
            onChanged: onChosen == null
                ? null
                : (mode) => unawaited(_choose(mode, onChosen)),
          ),
        ),
      ),
    );
  }
}
