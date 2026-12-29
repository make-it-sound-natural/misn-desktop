import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Says once which permissions are there, on the page that a start has opened
/// after the way to System Settings.
///
/// It says nothing when the one that the user went for is still missing. It
/// waits until the app is in front, where the message can be seen and heard.
class PermissionConfirmation extends StatefulWidget {
  /// Confirms what [back] has found over [child].
  const PermissionConfirmation({
    required this.back,
    required this.child,
    super.key,
  });

  /// What the start has found, or null for an ordinary one.
  final PermissionReturn? back;

  /// The page.
  final Widget child;

  @override
  State<PermissionConfirmation> createState() => _PermissionConfirmationState();
}

class _PermissionConfirmationState extends State<PermissionConfirmation> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    final back = widget.back;
    if (back == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        _say(back);
      } else {
        _lifecycle = AppLifecycleListener(onResume: () => _say(back));
      }
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  void _say(PermissionReturn back) {
    _lifecycle?.dispose();
    _lifecycle = null;
    final (:permission, :hasAccessibility, :hasScreenRecording) = back;
    final isGiven = switch (permission) {
      GuidedPermission.accessibility => hasAccessibility,
      GuidedPermission.screenRecording => hasScreenRecording,
    };
    if (!isGiven) return;
    final l10n = AppLocalizations.of(context)!;
    showAppToast(
      context,
      switch ((hasAccessibility, hasScreenRecording)) {
        (true, true) => l10n.allPermissionsGranted,
        (true, false) => l10n.onboardingAccessibilityGranted,
        _ => l10n.screenRecordingGranted,
      },
      kind: AppToastKind.success,
      subject: PermissionConfirmation,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
