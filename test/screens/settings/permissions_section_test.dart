import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/screens/settings/permissions_section.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';
import '../../widgets/control_harness.dart';

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');

  const given = 'Accessibility Permitted · Needed to read and replace text';
  const missing = 'Accessibility Required · Needed to read and replace text';
  const stillMissing =
      'Accessibility is still missing. Shortcut rewrites will not work until '
      'permission is granted. Enable Make It Sound Natural in System '
      'Settings, then check again.';
  const howToOpen =
      'Please open System Settings > Privacy & Security > Accessibility';

  final row = find.byType(AppSettingsRow);
  final check = find.byKey(const Key('permissions-check'));
  final grant = find.byKey(const Key('permissions-grant'));

  late NativeSideStub native;
  late ValueNotifier<SettingsSectionId> section;

  /// What macOS says about the permission.
  late bool isTrusted;

  /// What opens System Settings.
  late Object? Function() launch;
  late List<String> launched;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    isTrusted = false;
    native = NativeSideStub();
    native.answers[MethodChannelMethods.checkAccessibilityPermissions] = () =>
        isTrusted;
    launch = () => true;
    launched = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(launcher, (call) async {
            final arguments = call.arguments as Map<Object?, Object?>;
            launched.add(arguments['url']! as String);
            return launch();
          });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
    addTearDown(dismissAppToast);
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Size window = const Size(1180, 720),
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
    bool reducesMotion = false,
  }) async {
    section = ValueNotifier(SettingsSectionId.permissions);
    addTearDown(section.dispose);
    await pumpControl(
      tester,
      SizedBox.expand(child: SettingsScreen(section: section)),
      window: window,
      menuFontSize: menuFontSize,
      locale: locale,
      reducesMotion: reducesMotion,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// Lets the app ask macOS once more by itself.
  Future<void> waitForAccess(WidgetTester tester) async {
    await tester.pump(SettingsStatus.accessInterval);
    await tester.pumpAndSettle();
  }

  Future<void> leaveAndComeBack(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  AppMarkPose pose(WidgetTester tester) =>
      tester.widget<AppStateSign>(find.byType(AppStateSign)).pose;

  /// What screen readers find in the row.
  String spoken(WidgetTester tester) {
    final words = StringBuffer();
    void read(SemanticsNode node) {
      words.writeln(node.label);
      node.visitChildren((child) {
        read(child);
        return true;
      });
    }

    read(tester.getSemantics(find.byType(PermissionsSettingsSection)));
    return words.toString();
  }

  testWidgets('says that the permission is given, without any button', (
    tester,
  ) async {
    isTrusted = true;
    await pumpPage(tester);

    expect(find.text(given), findsOneWidget);
    expect(pose(tester), AppMarkPose.success);
    expect(check, findsNothing);
    expect(grant, findsNothing);
  });

  testWidgets('says nothing about the state before macOS has answered', (
    tester,
  ) async {
    final answer = Completer<Object?>();
    native.answers[MethodChannelMethods.checkAccessibilityPermissions] = () =>
        answer.future;
    await pumpPage(tester);
    expect(find.text('Needed to read and replace text'), findsOneWidget);
    expect(find.byType(AppStateSign), findsNothing);
    expect(grant, findsNothing);
    final place = tester.getRect(row);

    answer.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(given), findsOneWidget);
    expect(tester.getRect(row), place);
  });

  testWidgets('notices by itself when the permission is given', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);
    expect(find.text(missing), findsOneWidget);
    expect(pose(tester), AppMarkPose.error);
    expect(spoken(tester), allOf(contains(missing), contains('Grant')));
    tester.takeAnnouncements();
    final place = tester.getRect(row);

    isTrusted = true;
    await tester.pump(SettingsStatus.accessInterval);
    await tester.pump(const Duration(milliseconds: 80));
    // The old words fade while the new ones appear.
    expect(find.text(missing), findsOneWidget);
    expect(find.text(given), findsOneWidget);
    expect(spoken(tester), isNot(contains(missing)));
    expect(tester.getRect(row), place);

    await tester.pumpAndSettle();
    expect(find.text(missing), findsNothing);
    expect(find.text(given), findsOneWidget);
    expect(pose(tester), AppMarkPose.success);
    expect(tester.getRect(row), place);
    expect(spoken(tester), isNot(contains('Grant')));
    expect(tester.takeAnnouncements().single.message, 'Accessibility\n$given');
    expect(grant.hitTestable(), findsNothing);
    expect(check.hitTestable(), findsNothing);
    semantics.dispose();
  });

  testWidgets('the sign and the buttons stand beside the usual words, also '
      'when a longer answer comes', (tester) async {
    await pumpPage(tester);
    final middle = tester
        .getRect(find.text('Accessibility'))
        .expandToInclude(tester.getRect(find.text(missing)))
        .center
        .dy;
    void expectInTheMiddle() {
      for (final part in [find.byType(AppStateSign), check, grant]) {
        expect(tester.getCenter(part).dy, middle);
      }
    }

    expectInTheMiddle();
    await tap(tester, check);
    expect(find.text(stillMissing), findsOneWidget);
    expectInTheMiddle();
  });

  testWidgets('the sign stands beside the words that are there, whatever their '
      'length', (tester) async {
    double middleOf(String words) => tester
        .getRect(find.text('Accessibility'))
        .expandToInclude(tester.getRect(find.text(words)))
        .center
        .dy;
    for (var size = 12.0; size <= 20; size++) {
      isTrusted = false;
      await pumpPage(tester, menuFontSize: size);
      final sign = find.byType(AppStateSign);
      expect(
        tester.getCenter(sign).dy,
        moreOrLessEquals(middleOf(missing)),
        reason: 'missing at $size',
      );

      isTrusted = true;
      await waitForAccess(tester);
      expect(
        tester.getCenter(sign).dy,
        moreOrLessEquals(middleOf(given)),
        reason: 'given at $size',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a check that finds nothing new says so and shakes', (
    tester,
  ) async {
    await pumpPage(tester);
    final place = tester.getRect(row);
    final words = tester.getTopLeft(find.text(missing));

    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.getTopLeft(find.text(stillMissing)).dx, lessThan(words.dx));
    await tester.pumpAndSettle();
    expect(find.text(stillMissing), findsOneWidget);
    expect(find.text(missing), findsNothing);
    expect(tester.getTopLeft(find.text(stillMissing)), words);
    expect(tester.getRect(row), place);

    // The second time only the movement is left to answer.
    await tester.tap(check);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.getTopLeft(find.text(stillMissing)).dx, lessThan(words.dx));
    await tester.pumpAndSettle();

    // What it finds by itself is no answer to anything.
    await tester.pump(SettingsStatus.accessInterval);
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.getTopLeft(find.text(stillMissing)), words);

    isTrusted = true;
    await tap(tester, check);
    expect(find.text(given), findsOneWidget);
    expect(find.text(stillMissing), findsNothing);
    expect(tester.getRect(row), place);
  });

  testWidgets('Grant opens System Settings and checks when the user is back', (
    tester,
  ) async {
    await pumpPage(tester);
    // Other reasons to leave the app do not count.
    await leaveAndComeBack(tester);
    expect(find.text(missing), findsOneWidget);

    await tap(tester, grant);
    expect(launched, [contains('Privacy_Accessibility')]);
    expect(find.text(missing), findsOneWidget);
    expect(appToastMessage.value, isNull);
    await leaveAndComeBack(tester);
    expect(find.text(stillMissing), findsOneWidget);

    await tap(tester, grant);
    isTrusted = true;
    await leaveAndComeBack(tester);
    expect(find.text(given), findsOneWidget);
  });

  testWidgets('Grant asks native for the helper with its words', (
    tester,
  ) async {
    await pumpPage(tester);
    await tap(tester, grant);

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      native.argumentsOf(MethodChannelMethods.showPermissionGuide),
      [
        {
          'permission': 'accessibility',
          'title': l10n.permissionGuideAccessibilityTitle,
          'drag': l10n.permissionGuideDrag,
          'turnOn': l10n.permissionGuideTurnOn,
          'oldEntryTitle': l10n.permissionGuideOldEntryTitle,
          'oldEntry': l10n.permissionGuideOldEntry,
          'stillMissing': l10n.permissionGuideStillMissing,
          'checkAgain': l10n.checkAgain,
          'close': l10n.close,
          'granted': l10n.onboardingAccessibilityGranted,
        },
      ],
    );
    expect(launched, hasLength(1));
  });

  testWidgets('Grant opens nothing when macOS has given the permission '
      'meanwhile', (tester) async {
    await pumpPage(tester);
    isTrusted = true;
    native.answers[MethodChannelMethods.showPermissionGuide] = () => true;
    await tap(tester, grant);

    expect(launched, isEmpty);
    expect(find.text(given), findsOneWidget);
    expect(appToastMessage.value, isNull);
  });

  for (final (what, answer) in <(String, Object? Function())>[
    ('says no', () => false),
    ('fails', () => throw PlatformException(code: 'LAUNCH')),
  ]) {
    testWidgets('says where to go when System Settings $what', (tester) async {
      launch = answer;
      await pumpPage(tester);
      await tap(tester, grant);
      expect(appToastMessage.value, howToOpen);
      expect(find.text(missing), findsOneWidget);
      await leaveAndComeBack(tester);
      expect(find.text(missing), findsOneWidget);

      isTrusted = true;
      await waitForAccess(tester);
      expect(find.text(given), findsOneWidget);
      expect(appToastMessage.value, isNull);
    });
  }

  testWidgets('a permission closes only messages about it', (tester) async {
    await pumpPage(tester);
    final page = tester.element(find.byType(PermissionsSettingsSection));
    showAppToast(page, 'No internet connection', kind: AppToastKind.error);
    await tester.pumpAndSettle();
    isTrusted = true;
    await waitForAccess(tester);
    expect(appToastMessage.value, 'No internet connection');

    isTrusted = false;
    await leaveAndComeBack(tester);
    expect(find.text(missing), findsOneWidget);
    showAppToast(
      page,
      'Could not rewrite: Accessibility permission is missing',
      kind: AppToastKind.error,
      subject: RewriteFailureReason.access,
    );
    await tester.pumpAndSettle();
    isTrusted = true;
    await waitForAccess(tester);
    expect(appToastMessage.value, isNull);
  });

  testWidgets('notices a permission that was taken away', (tester) async {
    isTrusted = true;
    await pumpPage(tester);
    isTrusted = false;
    await leaveAndComeBack(tester);

    expect(find.text(missing), findsOneWidget);
    expect(pose(tester), AppMarkPose.error);
    expect(grant.hitTestable(), findsOneWidget);
  });

  testWidgets('answers that come after the page is gone do no harm', (
    tester,
  ) async {
    await pumpPage(tester);
    final access = Completer<Object?>();
    native.answers[MethodChannelMethods.checkAccessibilityPermissions] = () =>
        access.future;
    final opened = Completer<Object?>();
    launch = () => opened.future;
    await tester.tap(check);
    await tester.tap(grant);
    await tester.pump();
    section.value = SettingsSectionId.about;
    await tester.pumpAndSettle();
    access.complete(false);
    opened.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(appToastMessage.value, isNull);

    await tester.pumpWidget(const SizedBox());
    await leaveAndComeBack(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('works with the keyboard, also when the buttons go away', (
    tester,
  ) async {
    await pumpPage(tester);
    bool hasFocus(Finder button) => Focus.of(
      tester.element(find.descendant(of: button, matching: find.byType(Text))),
    ).hasPrimaryFocus;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key, platform: 'macos');
      await tester.pumpAndSettle();
    }

    Future<void> tabTo(Finder button) async {
      for (var i = 0; i < 20 && !hasFocus(button); i++) {
        await press(LogicalKeyboardKey.tab);
      }
      expect(hasFocus(button), isTrue);
    }

    await tabTo(check);
    await press(LogicalKeyboardKey.enter);
    expect(find.text(stillMissing), findsOneWidget);
    expect(hasFocus(check), isTrue);
    await tabTo(grant);
    await press(LogicalKeyboardKey.space);
    expect(launched, hasLength(1));

    isTrusted = true;
    await waitForAccess(tester);
    expect(hasFocus(grant), isFalse);
    // One Enter too many does nothing, and Tab still finds its way.
    await press(LogicalKeyboardKey.enter);
    expect(launched, hasLength(1));
    expect(section.value, SettingsSectionId.permissions);
    for (var i = 0; i < 20; i++) {
      await press(LogicalKeyboardKey.tab);
      expect(hasFocus(grant) || hasFocus(check), isFalse);
      expect(FocusManager.instance.primaryFocus, isNot(isA<FocusScopeNode>()));
    }
  });

  testWidgets('is at its end at once with reduced motion', (tester) async {
    await pumpPage(tester, reducesMotion: true);
    final words = tester.getTopLeft(find.text(missing));
    await tester.tap(check);
    await tester.pump();
    await tester.pump();
    expect(tester.getTopLeft(find.text(stillMissing)), words);
    expect(find.text(missing), findsNothing);

    isTrusted = true;
    await tester.pump(SettingsStatus.accessInterval);
    await tester.pump();
    expect(find.text(given), findsOneWidget);
    expect(find.text(stillMissing), findsNothing);
    final buttons = tester.widget<FadeTransition>(
      find.ancestor(of: grant, matching: find.byType(FadeTransition)).first,
    );
    expect(buttons.opacity.value, 0);
  });

  testWidgets('can be shown without the settings around it', (tester) async {
    await pumpControl(tester, const PermissionsSettingsSection());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Needed to read and replace text'), findsOneWidget);
  });

  for (final (window, font) in const [
    (Size(1180, 720), 14.0),
    (Size(980, 600), 20.0),
    (Size(800, 600), 14.0),
    (Size(800, 600), 20.0),
  ]) {
    testWidgets('the row keeps its height at $window with $font in any '
        'language', (tester) async {
      for (final locale in AppLocalizations.supportedLocales) {
        isTrusted = false;
        await pumpPage(
          tester,
          window: window,
          menuFontSize: font,
          locale: locale,
        );
        final place = tester.getRect(row);
        await tester.ensureVisible(check);
        await tester.pumpAndSettle();
        await tap(tester, check);
        expect(tester.getSize(row), place.size, reason: '$locale');

        isTrusted = true;
        await waitForAccess(tester);
        expect(tester.getSize(row), place.size, reason: '$locale');
        expect(tester.takeException(), isNull, reason: '$locale');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
