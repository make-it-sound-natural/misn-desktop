import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/rewrite_failure_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/screens/home/home_header.dart';
import 'package:make_it_sound_natural/screens/home/home_news.dart';
import 'package:make_it_sound_natural/screens/home/home_settings.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_controller.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_keys.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_workspace.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';
import 'package:make_it_sound_natural/screens/hosted_access_screen.dart';
import 'package:make_it_sound_natural/screens/permission_confirmation.dart';
import 'package:make_it_sound_natural/screens/settings/default_variant_row.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/double_click_guard.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_still.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/passing_part.dart';
import 'package:make_it_sound_natural/widgets/target_profile_picker_dialog.dart';

/// The main screen: a text goes in, and the same text in four styles comes
/// out.
class HomeScreen extends StatefulWidget {
  /// Creates the home screen widget.
  const HomeScreen({super.key, this.back});

  /// What a start after the way to System Settings has found. The app then
  /// comes up with the settings where the user has left, over this page.
  final PermissionReturn? back;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const Duration _pageFade = Duration(milliseconds: 140);

  final _settingsService = SettingsService();
  final _shortcutService = ShortcutService();
  final _targetProfileService = TargetProfileService();
  final _source = TextEditingController();
  final _contextText = TextEditingController();
  late final _settings = HomeSettings(_settingsService);
  late final _rewrite = RewriteController(
    settings: _settings,
    source: _source,
    onNews: _onNews,
  );

  /// Settings open where the user has left them.
  final ValueNotifier<SettingsSectionId> _section = ValueNotifier(
    SettingsSectionId.aiProvider,
  );
  bool _isActive = true;

  /// Why MISN has refused the last text, for the page that tells it.
  final ValueNotifier<RewriteFailureReason> _refusal = ValueNotifier(
    RewriteFailureReason.misnSignIn,
  );
  bool _isAccessOpen = false;

  /// Whether the dialog with the target languages waits for an answer.
  bool _isAskingForLanguage = false;

  /// What the user has to know, but has not seen, because another app was in
  /// front.
  HomeNews? _unread;

  /// Whether the window waits until the page is as the user has left it.
  ///
  /// It does not wait for long: macOS may ask the user something before it
  /// gives the API key away.
  bool _isAwaited = true;
  late final Timer _longestWait;

  /// Whether the page has not been seen yet, so that nothing in it may move.
  bool _isNew = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
      ..addObserver(this)
      ..deferFirstFrame();
    _longestWait = Timer(const Duration(milliseconds: 500), _comeUp);
    unawaited(_loadContext());
    unawaited(_settings.refresh().whenComplete(_comeUp));
    _rewrite.start();
    _shortcutService.account?.addListener(_accountChanged);
    _route = _shortcutService.account?.mode;
    _isSignedIn = _shortcutService.account?.signedIn ?? false;
    if (_route == null || _route == ProcessingMode.byok) {
      unawaited(_askForTargetProfile());
    }
    final back = widget.back;
    if (back == null) return;
    _section.value = switch (back.permission) {
      GuidedPermission.accessibility => SettingsSectionId.permissions,
      GuidedPermission.screenRecording => SettingsSectionId.writing,
    };
    // Before the first frame is shown, so that this page is not seen first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openSettings(null, back);
    });
  }

  Future<void> _comeUp() async {
    if (!_isAwaited) return;
    _stopWaiting();
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) setState(() => _isNew = false);
  }

  void _stopWaiting() {
    _isAwaited = false;
    _longestWait.cancel();
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_isAwaited) _stopWaiting();
    _shortcutService.account?.removeListener(_accountChanged);
    _rewrite.dispose();
    _settings.dispose();
    _source.dispose();
    _contextText.dispose();
    _section.dispose();
    _refusal.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isActive = state == AppLifecycleState.resumed;
    if (!_isActive) return;
    unawaited(_loadContext());
    final unread = _unread;
    _unread = null;
    if (unread != null) _onNews(unread);
  }

  ProcessingMode? _route;
  bool _isSignedIn = false;

  void _accountChanged() {
    final account = _shortcutService.account;
    if (!mounted || account == null) return;
    final previous = _route;
    setState(() => _route = account.mode);
    final hasSession = !_isSignedIn && account.signedIn;
    _isSignedIn = account.signedIn;
    if (hasSession && account.signingIn) {
      unawaited(_shortcutService.bringToForeground());
      // With an own key the editor has nothing to do with the account.
      if (account.hosted) {
        _returnToEditor();
        _onNews(const SignedIn());
      }
    }
    if (previous != _route && _route == ProcessingMode.byok) {
      unawaited(_loadContext());
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        unawaited(_askForTargetProfile());
      }
    }
  }

  /// Only direct providers use the locally selected target.
  Future<void> _askForTargetProfile() async {
    if (_isAskingForLanguage) return;
    final service = _targetProfileService;
    if (!await service.isSelectionRequired()) return;
    final current = await service.getSelectedProfile();
    await Future<void>.delayed(Duration.zero);
    if (!mounted ||
        _isAskingForLanguage ||
        (_route != null && _route != ProcessingMode.byok)) {
      return;
    }
    _isAskingForLanguage = true;
    final selected = await showAppDialog<TargetProfile>(
      // It must come, also when the settings lie over this page by now.
      context: Navigator.of(context).context,
      hue: AppPalette.of(context).green,
      barrierDismissible: false,
      builder: (context) => TargetProfilePickerDialog(
        service: service,
        currentProfile: current,
        forceSelection: true,
      ),
    );
    _isAskingForLanguage = false;
    if (selected == null || !mounted) return;
    dismissAppToast(subject: RewriteFailureReason.language);
    final profile = await service.selectProfile(selected.id);
    await _shortcutService.setTargetProfile(profile, selectionRequired: false);
  }

  Future<void> _loadContext() async {
    if (_shortcutService.account?.hosted ?? false) return;
    final text = await _settingsService.getContext();
    if (mounted && text != _contextText.text) _contextText.text = text;
  }

  Future<void> _saveContext() async {
    await _settingsService.setContext(_contextText.text);
    await _shortcutService.setContext(_contextText.text);
  }

  void _clearContext() {
    _contextText.clear();
    unawaited(_saveContext());
    showAppToast(context, AppLocalizations.of(context)!.contextCleared);
  }

  Future<void> _saveDefaultVariant(CorrectionVariantKind variant) async {
    final isSaved = await _settings.setDefaultVariant(variant);
    if (!mounted) return;
    if (isSaved) {
      dismissAppToast(subject: DefaultVariantSettingsRow.settingName);
      return;
    }
    showAppToast(
      context,
      AppLocalizations.of(context)!.defaultVariantSaveFailed,
      kind: AppToastKind.error,
      subject: DefaultVariantSettingsRow.settingName,
    );
  }

  /// Tells the user what has happened.
  ///
  /// While another app is in front, a failure is told at once, because it stays
  /// on screen. What explains the results waits until the user comes back, and
  /// the rest is of no use any more by then.
  void _onNews(HomeNews news) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    switch (news) {
      case RunStarted():
        _unread = null;
        dismissAppToast();
      case ResultNotPasted() || ScreenshotSkipped() || SignedIn()
          when !_isActive:
        _unread = news;
      case RunFailed(:final failure):
        _tellFailure(failure);
      case SetupNeeded():
        _openSettings(SettingsSectionId.aiProvider);
      case SettingsRequested():
        unawaited(_shortcutService.bringToForeground());
        _openSettings();
      case ContextTaken(:final isAppended):
        unawaited(_loadContext());
        _say(
          isAppended ? l10n.statusContextAppended : l10n.statusContextReplaced,
        );
      case RunCancelled():
        _say(l10n.processingCancelled);
      case ResultNotPasted():
        _say(l10n.windowChanged);
      case SignedIn():
        _say(l10n.misnSignedIn);
      case ScreenshotSkipped(:final reason):
        _say(l10n.screenshotSkippedText(reason), kind: AppToastKind.warning);
      case TextNotEditable():
        _say(l10n.notEditableGeneric);
      case VariantCopied():
        _say(l10n.copiedToClipboard);
      case VariantApplied(:final variant, :final isReplaced):
        final label = l10n.correctionVariantLabel(variant.kind);
        showAppToast(
          context,
          isReplaced
              ? l10n.appliedCopiedToClipboard(label)
              : l10n.copiedToClipboard,
          tone: variant.kind,
        );
    }
  }

  void _say(String message, {AppToastKind kind = AppToastKind.neutral}) {
    if (_isActive) showAppToast(context, message, kind: kind);
  }

  void _tellFailure(RewriteFailure failure) {
    const leadsToAccess = {
      RewriteFailureReason.misnTerms,
      RewriteFailureReason.misnQuota,
      RewriteFailureReason.misnSignIn,
      RewriteFailureReason.misnGuest,
    };
    if (leadsToAccess.contains(failure.reason)) {
      _openAccess(failure.reason);
    } else {
      _tellInToast(failure);
    }
  }

  void _tellInToast(RewriteFailure failure) {
    final l10n = AppLocalizations.of(context)!;
    // A provider speaks English also to users of an Arabic app.
    final words = isolatedIn(
      Directionality.of(context),
      l10n.rewriteFailureText(failure),
    );
    showAppToast(
      context,
      l10n.errorLabel(words),
      kind: AppToastKind.error,
      subject: failure.reason,
      action: switch (failure.reason) {
        RewriteFailureReason.misnKeychain => AppToastAction(
          label: l10n.misnManage,
          onPressed: _openAccount,
        ),
        RewriteFailureReason.auth => AppToastAction(
          label: l10n.checkApiKey,
          onPressed: _checkKey,
        ),
        // The dialog with the languages may be open already.
        RewriteFailureReason.language when !_isAskingForLanguage =>
          AppToastAction(
            label: l10n.chooseTargetLanguage,
            onPressed: _chooseLanguage,
          ),
        _ => null,
      },
    );
  }

  void _checkKey() {
    dismissAppToast();
    _openSettings(SettingsSectionId.aiProvider);
  }

  void _openAccount() {
    dismissAppToast();
    _openSettings(SettingsSectionId.account);
  }

  void _chooseLanguage() {
    dismissAppToast();
    _openSettings(SettingsSectionId.language);
  }

  /// Opens a [section] of the settings, or the one that was open last. When
  /// the settings are open already, they turn to it. A dialog has to be closed
  /// first. What a start has found [back] from System Settings comes up at
  /// once, without the fade.
  void _openSettings([SettingsSectionId? section, PermissionReturn? back]) {
    closeAppMenu(context);
    if (section != null) _section.value = section;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    unawaited(
      _push(
        PermissionConfirmation(
          back: back,
          child: SettingsScreen(section: _section),
        ),
        isAtOnce: back != null,
      ).then((_) {
        if (!mounted) return;
        unawaited(_settings.refresh());
        if (_route == ProcessingMode.byok) unawaited(_askForTargetProfile());
      }),
    );
  }

  /// Lays a [screen] over this page until it is closed. It fades in, or comes
  /// up [isAtOnce].
  Future<void> _push(Widget screen, {bool isAtOnce = false}) async {
    DoubleClickGuard.screenChanges();
    final page = AppPalette.of(context).page;
    await Navigator.push(
      context,
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, _) => ColoredBox(
          color: page,
          child: FadeTransition(opacity: animation, child: screen),
        ),
        transitionDuration: isAtOnce
            ? Duration.zero
            : AppMotion.of(context, _pageFade),
        reverseTransitionDuration: Duration.zero,
      ),
    );
    DoubleClickGuard.screenChanges();
  }

  /// Closes everything that lies over this page.
  void _returnToEditor() {
    closeAppMenu(context);
    final editor = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == editor);
  }

  /// Tells why MISN has refused a text. The page that is open turns to the new
  /// [reason].
  void _openAccess(RewriteFailureReason reason) {
    final account = _shortcutService.account;
    if (account == null) return;
    _refusal.value = reason;
    if (_isAccessOpen) return;
    _returnToEditor();
    _isAccessOpen = true;
    unawaited(
      _push(
        HostedAccessScreen(
          account: account,
          reason: _refusal,
          onUseOwnKey: () => unawaited(_useOwnKey(account)),
        ),
      ).whenComplete(() => _isAccessOpen = false),
    );
  }

  Future<void> _useOwnKey(HostedAccount account) async {
    await account.select(ProcessingMode.byok);
    if (!mounted || !_isAccessOpen) return;
    _returnToEditor();
    _openSettings(SettingsSectionId.aiProvider);
  }

  /// Whether nothing can be rewritten before the user has decided something.
  bool get _isSetupMissing => switch (_route) {
    ProcessingMode.undecided => true,
    ProcessingMode.misn => false,
    ProcessingMode.byok || null => _settings.showsSetupPrompt,
  };

  @override
  Widget build(BuildContext context) {
    // What changes while nobody sees the page is in its place when it comes.
    return AppStill(
      isStill: _isNew || !TickerMode.of(context),
      child: Scaffold(
        body: RewriteKeys(
          rewrite: _rewrite,
          child: Column(
            children: [
              ListenableBuilder(
                listenable: _settings,
                builder: (context, _) => HomeHeader(
                  defaultVariant: _settings.defaultVariant,
                  onDefaultVariantChanged: (variant) =>
                      unawaited(_saveDefaultVariant(variant)),
                  onOpenSettings: _openSettings,
                  account: _shortcutService.account,
                  onOpenAccount: () => _openSettings(SettingsSectionId.account),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    children: [
                      ListenableBuilder(
                        listenable: _settings,
                        builder: (context, _) => AppFold(
                          child: _isSetupMissing
                              ? PassingPart(
                                  child: SetupBar(
                                    account: _route == ProcessingMode.undecided
                                        ? _shortcutService.account
                                        : null,
                                    onConfigure: _checkKey,
                                    onDismiss: _settings.dismissSetup,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      Expanded(
                        child: RewriteWorkspace(
                          rewrite: _rewrite,
                          settings: _settings,
                          source: _source,
                          contextText: _contextText,
                          onContextChanged: () => unawaited(_saveContext()),
                          onClearContext: _clearContext,
                          onCheckKey: _checkKey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
