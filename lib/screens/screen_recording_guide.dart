import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/permission_guide.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Asks for Screen Recording with the helper, and says where to go when System
/// Settings does not open. [subject] is what that message is about. Once
/// [isDropped] answers true, System Settings does not open any more.
Future<void> openScreenRecordingGuide(
  BuildContext context, {
  required Object subject,
  bool Function()? isDropped,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final grant = await ShortcutService().grantScreenRecording(
    l10n,
    isDropped: isDropped,
  );
  if (grant != PermissionGrant.notOpened || !context.mounted) return;
  showAppToast(
    context,
    l10n.openScreenRecordingSettings,
    kind: AppToastKind.error,
    subject: subject,
  );
}
