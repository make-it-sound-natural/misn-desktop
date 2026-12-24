import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';

const _appName = 'Make It Sound Natural';
const _repository = 'https://github.com/make-it-sound-natural/misn-desktop';

/// Which app this is, and links to the pages about it.
class AboutSettingsSection extends StatefulWidget {
  /// Creates the rows about the app.
  const AboutSettingsSection({super.key});

  @override
  State<AboutSettingsSection> createState() => _AboutSettingsSectionState();
}

class _AboutSettingsSectionState extends State<AboutSettingsSection> {
  /// The second press of a double click comes within this time.
  static const _doubleClick = Duration(milliseconds: 500);

  final _updateService = UpdateService();

  /// Null until it is known.
  AppVersion? _app;

  Uri? _justOpened;
  Timer? _forgetOpened;

  @override
  void initState() {
    super.initState();
    _app = _updateService.cachedSettingsSnapshot?.appVersion;
    if (_app == null) unawaited(_load());
  }

  @override
  void dispose() {
    _forgetOpened?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await _updateService.loadSettingsSnapshot();
    if (mounted) setState(() => _app = settings.appVersion);
  }

  String _channelIn(AppLocalizations l10n) => switch (_app?.releaseChannel) {
    AppReleaseChannel.stable => l10n.releaseChannelStable,
    AppReleaseChannel.beta => l10n.releaseChannelBeta,
    AppReleaseChannel.nightly => l10n.releaseChannelNightly,
    AppReleaseChannel.unknown || null => l10n.releaseChannelUnknown,
  };

  /// What the people who make the app need to know about it. They read
  /// English, so the names of the values are English in every language.
  String _diagnosticsIn(AppLocalizations l10n) => [
    _appName,
    'Version: ${_app?.version ?? AppVersion.unknown}',
    'Build: ${_app?.build ?? AppVersion.unknown}',
    'Channel: ${_channelIn(l10n)}',
  ].join('\n');

  void _copyDiagnostics() {
    final l10n = AppLocalizations.of(context)!;
    unawaited(Clipboard.setData(ClipboardData(text: _diagnosticsIn(l10n))));
    showAppToast(context, l10n.copiedToClipboard);
  }

  void _reportIssue() {
    final body = _diagnosticsIn(AppLocalizations.of(context)!);
    final page = Uri.parse('$_repository/issues/new');
    unawaited(_open(page.replace(queryParameters: {'body': body})));
  }

  Future<void> _open(Uri page) async {
    if (page == _justOpened) return;
    _justOpened = page;
    _forgetOpened?.cancel();
    _forgetOpened = Timer(_doubleClick, () => _justOpened = null);
    final isOpen = await _launch(page);
    if (!mounted) return;
    const subject = AboutSettingsSection;
    if (isOpen) return dismissAppToast(subject: subject);
    showAppToast(
      context,
      AppLocalizations.of(context)!.aboutLinkOpenFailed,
      kind: AppToastKind.error,
      subject: subject,
    );
  }

  static Future<bool> _launch(Uri page) async {
    try {
      return await launchUrl(page);
    } on PlatformException catch (e) {
      getLogger('AboutSettingsSection').warning('Could not open a page', e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final app = _app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSettingsRows(
          children: [
            AppSettingsRow(
              leading: const AppStateSign(
                key: Key('about-appIcon'),
                pose: AppMarkPose.rest,
              ),
              title: _appName,
              subtitle: switch (app?.version) {
                // An empty line keeps the room until the version is known.
                null => '',
                AppVersion.unknown => null,
                final version => l10n.versionLabel(version),
              },
              trailing: OutlinedButton(
                key: const Key('copyAppDiagnostics-button'),
                onPressed: _copyDiagnostics,
                child: AppButtonLabel(
                  icon: AppIcons.copy,
                  text: l10n.copyAppDiagnostics,
                ),
              ),
            ),
            _Fact(
              key: const Key('about-build'),
              name: l10n.aboutBuildLabel,
              value: switch (app?.build) {
                null => '',
                AppVersion.unknown => l10n.releaseChannelUnknown,
                final build => build,
              },
            ),
            _Fact(
              key: const Key('about-channel'),
              name: l10n.aboutChannelLabel,
              value: app == null ? '' : _channelIn(l10n),
            ),
          ],
        ),
        AppSettingsGroup(title: l10n.aboutLinks),
        AppSettingsRows(
          children: [
            _Link(
              key: const Key('about-whatsNew'),
              name: l10n.aboutWhatsNew,
              note: l10n.aboutWhatsNewSubtitle,
              onOpen: () => _open(Uri.parse('$_repository/releases')),
            ),
            _Link(
              key: const Key('about-reportIssue'),
              name: l10n.aboutReportIssue,
              note: l10n.aboutReportIssueSubtitle,
              onOpen: _reportIssue,
            ),
            _Link(
              key: const Key('about-privacyPolicy'),
              name: l10n.aboutPrivacyPolicy,
              onOpen: () => _open(
                Uri.parse('$_repository/blob/master/PRIVACY_POLICY.md'),
              ),
            ),
            _Link(
              key: const Key('about-license'),
              name: l10n.aboutLicense,
              onOpen: () =>
                  _open(Uri.parse('$_repository/blob/master/LICENSE')),
            ),
          ],
        ),
      ],
    );
  }
}

/// A value that nobody can change. Screen readers say it with its name.
class _Fact extends StatelessWidget {
  const _Fact({required this.name, required this.value, super.key});

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: AppSettingsRow(
      title: name,
      trailing: Text(value, style: AppTextStyles.bodyOf(context)),
    ),
  );
}

/// Opens a page in the browser.
class _Link extends StatelessWidget {
  const _Link({
    required this.name,
    required this.onOpen,
    this.note,
    super.key,
  });

  final String name;
  final String? note;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => AppSettingsRow(
    title: name,
    subtitle: note,
    trailing: const AppIcon(AppIcons.external),
    onTap: onOpen,
  );
}
