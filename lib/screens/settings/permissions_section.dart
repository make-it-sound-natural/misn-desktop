import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_shake.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';

/// How long the words and the buttons take to come and go.
const Duration _fade = Duration(milliseconds: 160);

/// The page of the permissions: whether macOS lets the app read and replace
/// text, and how to change that.
///
/// It notices by itself when the permission is given. Then the words and the
/// buttons fade, and the row stays as high as it was.
class PermissionsSettingsSection extends StatefulWidget {
  /// Creates the page.
  const PermissionsSettingsSection({super.key});

  @override
  State<PermissionsSettingsSection> createState() =>
      _PermissionsSettingsSectionState();
}

class _PermissionsSettingsSectionState
    extends State<PermissionsSettingsSection> {
  static final Uri _systemSettings = Uri.parse(
    'x-apple.systempreferences:com.apple.preference.security'
    '?Privacy_Accessibility',
  );

  late final SettingsStatus? _status = SettingsStatusScope.maybeRead(context);
  late final AppLifecycleListener _lifecycle;

  /// Null as long as macOS has not answered.
  late bool? _hasAccess = _status?.hasAccess;

  /// Whether the permission has been missing since the page was opened.
  late bool _wasMissing = _hasAccess == false;

  /// How often it was still missing when the user asked again.
  int _misses = 0;

  /// Whether the user has gone to System Settings to give the permission.
  bool _isAway = false;

  @override
  void initState() {
    super.initState();
    _status?.addListener(_follow);
    _lifecycle = AppLifecycleListener(onResume: _comeBack);
    // It may have been taken away since the settings were opened.
    unawaited(_status?.checkAccess());
  }

  @override
  void dispose() {
    _status?.removeListener(_follow);
    _lifecycle.dispose();
    super.dispose();
  }

  void _follow() {
    final hasAccess = _status?.hasAccess;
    if (hasAccess == _hasAccess) return;
    setState(() {
      _hasAccess = hasAccess;
      _misses = 0;
      if (hasAccess == false) _wasMissing = true;
    });
    if (hasAccess ?? false) _closeOldMessage();
  }

  /// What a message says about the missing permission is no longer true.
  void _closeOldMessage() {
    final message = appToastMessage.value;
    if (message == null) return;
    final l10n = AppLocalizations.of(context)!;
    if (message.contains(l10n.rewriteFailureAccess) ||
        message == l10n.openAccessibilitySettings) {
      dismissAppToast();
    }
  }

  void _comeBack() {
    final wasAway = _isAway;
    _isAway = false;
    unawaited(wasAway ? _checkAgain() : _status?.checkAccess());
  }

  Future<void> _checkAgain() async {
    final hasAccess = await _status?.checkAccess() ?? false;
    if (mounted && !hasAccess) setState(() => _misses++);
  }

  Future<void> _openSystemSettings() async {
    _isAway = false;
    try {
      _isAway = await launchUrl(_systemSettings);
    } on PlatformException catch (error) {
      getLogger('Permissions').warning('System Settings did not open', error);
    }
    if (_isAway || !mounted) return;
    showAppToast(
      context,
      AppLocalizations.of(context)!.openAccessibilitySettings,
      kind: AppToastKind.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final why = l10n.accessibilityNeededDescription;
    final given = _Words(l10n.accessibilityPermitted, why);
    final missing = _Words(l10n.accessibilityRequired, why);
    final stillMissing = _Words(null, l10n.onboardingAccessibilityStillMissing);
    final hasAccess = _hasAccess;
    final words = switch (hasAccess) {
      null => _Words(null, why),
      true => given,
      false => _misses == 0 ? missing : stillMissing,
    };
    return AppSettingsRow(
      title: l10n.onboardingAccessibilityTitle,
      // Screen readers say it when it changes.
      subtitle: words.text,
      isLive: true,
      leading: hasAccess == null
          // As large as the sign.
          ? const SizedBox.square(dimension: 48)
          : AppStateSign(
              pose: hasAccess ? AppMarkPose.success : AppMarkPose.error,
              hue: hasAccess ? null : AppPalette.of(context).pink,
            ),
      subtitleWidget: _wasMissing
          ? AppShake(
              misses: _misses,
              child: _FadingWords(
                shown: words,
                all: [given, missing, stillMissing],
              ),
            )
          : words,
      trailing: _wasMissing
          ? _Buttons(
              isShown: hasAccess == false,
              onCheck: _checkAgain,
              onGrant: _openSystemSettings,
            )
          : null,
    );
  }
}

/// Why the permission is needed, behind a word about its state in bold.
class _Words extends StatelessWidget {
  const _Words(this.state, this.why);

  final String? state;
  final String why;

  String get text => [?state, why].join(' · ');

  @override
  Widget build(BuildContext context) {
    final state = this.state;
    if (state == null) return AppParagraph(why);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: state,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          TextSpan(text: ' · $why'),
        ],
      ),
    );
  }
}

/// One of several texts, in a place that is as high as the longest of them.
class _FadingWords extends StatelessWidget {
  const _FadingWords({required this.shown, required this.all});

  final _Words shown;
  final List<_Words> all;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Shows none of them, it only takes their room.
        IndexedStack(index: null, children: all),
        AnimatedSwitcher(
          duration: AppMotion.of(context, _fade),
          switchInCurve: Curves.ease,
          switchOutCurve: Curves.ease.flipped,
          layoutBuilder: (shown, leaving) => Stack(
            children: [
              for (final words in leaving) ExcludeSemantics(child: words),
              ?shown,
            ],
          ),
          child: KeyedSubtree(
            key: ValueKey((shown.state, shown.why)),
            child: shown,
          ),
        ),
      ],
    );
  }
}

/// The buttons that help while the permission is missing. They keep their room
/// when they are gone.
class _Buttons extends StatefulWidget {
  const _Buttons({
    required this.isShown,
    required this.onCheck,
    required this.onGrant,
  });

  final bool isShown;
  final VoidCallback onCheck;
  final VoidCallback onGrant;

  @override
  State<_Buttons> createState() => _ButtonsState();
}

class _ButtonsState extends State<_Buttons> {
  final FocusNode _focus = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void didUpdateWidget(_Buttons oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Or the focus would go back to the last control in the list of sections.
    // One more Enter on "Check again" would open that section.
    if (!widget.isShown && _focus.hasFocus) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isShown = widget.isShown;
    return Focus(
      focusNode: _focus,
      descendantsAreFocusable: isShown,
      includeSemantics: false,
      child: ExcludeSemantics(
        excluding: !isShown,
        child: IgnorePointer(
          ignoring: !isShown,
          child: AnimatedOpacity(
            opacity: isShown ? 1 : 0,
            duration: AppMotion.of(context, _fade),
            curve: Curves.ease,
            child: AppHueScope(
              hue: AppPalette.of(context).pink,
              ground: AppGround.section,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    key: const Key('permissions-check'),
                    onPressed: widget.onCheck,
                    child: Text(l10n.checkAgain),
                  ),
                  FilledButton(
                    key: const Key('permissions-grant'),
                    onPressed: widget.onGrant,
                    child: Text(l10n.grant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
