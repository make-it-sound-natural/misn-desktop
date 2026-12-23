import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';

/// Asks before an own [profile] is deleted, and deletes it.
///
/// The dialog closes when the profile is gone. So whoever has asked from
/// another dialog can close that one in the same moment, or show it with the
/// shorter list. Returns null when the user keeps the profile.
Future<TargetProfileRemovalResult?> askToDeleteTargetProfile({
  required BuildContext context,
  required TargetProfileService service,
  required TargetProfile profile,
}) async {
  // Enter may come twice before the dialog has the keyboard.
  if (ModalRoute.of(context)?.isCurrent != true) return null;
  Future<TargetProfileRemovalResult>? removal;
  await showAppDialog<void>(
    context: context,
    hue: AppPalette.of(context).red,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AppDialogShell(
        title: l10n.deleteTargetProfileTitle,
        content: AppParagraph(
          l10n.deleteTargetProfileMessage(isolated(profile.name)),
          style: AppTextStyles.sayOf(context),
        ),
        actions: [
          OutlinedButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () async {
              await (removal ??= service.removeCustomProfile(profile.id));
              if (!context.mounted || !ModalRoute.of(context)!.isCurrent) {
                return;
              }
              Navigator.of(context).pop();
            },
            child: Text(l10n.deleteAction),
          ),
        ],
      );
    },
  );
  return removal;
}
