import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/main.dart';
import 'package:make_it_sound_natural/models/guided_permission.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_screen.dart';
import 'package:make_it_sound_natural/screens/settings/permissions_section.dart';
import 'package:make_it_sound_natural/screens/settings/writing_section.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/services/permission_trip.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/native_side_stub.dart';

const _bothGiven = 'All permissions are granted.';
const _recordingGiven = 'Screen Recording is granted.';
const _accessGiven = 'Accessibility is granted.';

const _completed = <String, Object>{
  OnboardingService.completedKey: true,
  'api_provider': 'openrouter',
  'openai_model': 'acme/writer',
  'target_profile_selection_confirmed': true,
  'target_profile_selected_id': 'americanEnglish',
};

Map<String, Object> _onboardingAt(OnboardingStep step) => {
  OnboardingService.completedKey: false,
  'onboarding_required_setup_completed': true,
  'onboarding_last_step': step.value,
  'target_profile_selection_confirmed': true,
  'target_profile_selected_id': 'americanEnglish',
};

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  late NativeSideStub native;
  var hasAccessibility = false;
  var hasRecording = false;
  var opensSettings = true;

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    hasAccessibility = false;
    hasRecording = false;
    opensSettings = true;
    native = NativeSideStub();
    native.answers.addAll({
      MethodChannelMethods.checkAccessibilityPermissions: () =>
          hasAccessibility,
      MethodChannelMethods.checkScreenRecordingPermission: () => {
        'status': hasRecording ? 'granted' : 'manualGrantRequired',
      },
      MethodChannelMethods.showPermissionGuide: () => false,
    });
    messenger().setMockMethodCallHandler(launcher, (_) async => opensSettings);
    addTearDown(() => messenger().setMockMethodCallHandler(launcher, null));
  });

  /// Where the app is for macOS: in front, or behind System Settings.
  Future<void> turn(WidgetTester tester, AppLifecycleState state) async {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pumpAndSettle();
  }

  Future<void> leave(WidgetTester tester) =>
      turn(tester, AppLifecycleState.inactive);

  Future<void> comeBack(WidgetTester tester) =>
      turn(tester, AppLifecycleState.resumed);

  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1180, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MyApp(key: UniqueKey()));
    await tester.pumpAndSettle();
  }

  /// Quits the app and starts it again, as macOS does it.
  Future<void> restart(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await comeBack(tester);
    await start(tester);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Settings → Writing, a screenshot mode, and on to System Settings.
  Future<void> goForScreenRecording(WidgetTester tester) async {
    await tapKey(tester, 'home-openSettings');
    await tapKey(tester, 'settingsNav-writing');
    await tapText(tester, 'Full Screen');
    await tapText(tester, 'Enable');
    await leave(tester);
  }

  /// Settings → Permissions, Grant, and on to System Settings.
  Future<void> goForAccessibility(WidgetTester tester) async {
    await tapKey(tester, 'home-openSettings');
    await tapKey(tester, 'settingsNav-permissions');
    await tapKey(tester, 'permissions-grant');
    await leave(tester);
  }

  /// The Rewrite page is in front, as after any ordinary start.
  void expectRewritePage() {
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(appToastMessage.value, isNull);
  }

  for (final other in [false, true]) {
    testWidgets('a restart for Screen Recording opens Writing and says '
        '${other ? 'all are' : 'it is'} granted', (tester) async {
      SharedPreferences.setMockInitialValues(_completed);
      hasAccessibility = other;
      await start(tester);
      await goForScreenRecording(tester);

      hasRecording = true;
      await restart(tester);

      expect(find.byType(WritingSettingsSection), findsOneWidget);
      expect(appToastMessage.value, other ? _bothGiven : _recordingGiven);

      await tapKey(tester, 'settingsNav-rewrite');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('a restart for Accessibility opens Permissions and says '
        '${other ? 'all are' : 'it is'} granted', (tester) async {
      SharedPreferences.setMockInitialValues(_completed);
      hasRecording = other;
      await start(tester);
      await goForAccessibility(tester);

      hasAccessibility = true;
      await restart(tester);

      expect(find.byType(PermissionsSettingsSection), findsOneWidget);
      expect(appToastMessage.value, other ? _bothGiven : _accessGiven);

      await tapKey(tester, 'settingsNav-rewrite');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
    });
  }

  testWidgets('without the permission the app opens in the same place and says '
      'nothing, also when the other one is there', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    hasAccessibility = true;
    await start(tester);
    await goForScreenRecording(tester);

    await restart(tester);

    expect(find.byType(WritingSettingsSection), findsOneWidget);
    expect(
      find.textContaining('will turn on after Screen Recording'),
      findsOneWidget,
    );
    expect(appToastMessage.value, isNull);
  });

  testWidgets('the first picture is the page to return to', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await PermissionTrip.begin(GuidedPermission.accessibility);
    tester.view
      ..physicalSize = const Size(1180, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.resetFirstFrameSent();

    await tester.pumpWidget(const MyApp());
    // The gate holds the first frame back, and then the main page does.
    final home = find.byType(HomeScreen, skipOffstage: false);
    while (home.evaluate().isEmpty || !tester.binding.sendFramesToEngine) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    // The first frame that is sent.
    await tester.pump();

    expect(find.byType(PermissionsSettingsSection), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('an ordinary start opens the Rewrite page', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    hasAccessibility = true;
    hasRecording = true;

    await start(tester);

    expectRewritePage();
  });

  testWidgets('only the first start after the trip returns', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await start(tester);
    await goForAccessibility(tester);
    hasAccessibility = true;
    await restart(tester);

    await restart(tester);

    expectRewritePage();
  });

  testWidgets('coming back to the app ends the trip', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await start(tester);
    await goForAccessibility(tester);

    await comeBack(tester);
    hasAccessibility = true;
    await restart(tester);

    expectRewritePage();
  });

  testWidgets('closing the helper ends the trip', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await start(tester);
    await goForScreenRecording(tester);

    await native.send(MethodChannelMethods.onPermissionGuideDismissed);
    hasRecording = true;
    await restart(tester);

    expectRewritePage();
  });

  testWidgets('a start after Off opens the Rewrite page', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await start(tester);
    await goForScreenRecording(tester);
    await comeBack(tester);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('screenshotContextModeField')),
        matching: find.text('Off'),
      ),
    );
    await tester.pumpAndSettle();
    hasRecording = true;
    await restart(tester);

    expectRewritePage();
  });

  testWidgets('a start much later opens the Rewrite page', (tester) async {
    final then = DateTime.now().subtract(PermissionTrip.limit);
    SharedPreferences.setMockInitialValues({
      ..._completed,
      PermissionTrip.key: [
        GuidedPermission.accessibility.name,
        '${then.millisecondsSinceEpoch}',
      ],
    });
    hasAccessibility = true;

    await start(tester);

    expectRewritePage();
  });

  testWidgets('no trip begins when System Settings does not open', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_completed);
    opensSettings = false;
    await start(tester);

    await goForAccessibility(tester);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(PermissionTrip.key), isFalse);
  });

  testWidgets('the message waits until the app is in front', (tester) async {
    SharedPreferences.setMockInitialValues(_completed);
    await PermissionTrip.begin(GuidedPermission.accessibility);
    hasAccessibility = true;
    await leave(tester);

    await start(tester);
    expect(appToastMessage.value, isNull);

    await comeBack(tester);
    expect(appToastMessage.value, _accessGiven);
  });

  testWidgets('a restart from onboarding comes back to the screenshot step', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(
      _onboardingAt(OnboardingStep.screenshotContext),
    );
    hasAccessibility = true;
    await start(tester);
    await tapText(tester, 'Full Screen');
    await tapKey(tester, 'onboarding-continue');
    await leave(tester);

    hasRecording = true;
    await restart(tester);

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Screenshot context is enabled.'), findsOneWidget);
    expect(appToastMessage.value, _bothGiven);

    // The setup goes on to the Rewrite page, not to the settings.
    await tapKey(tester, 'onboarding-continue');
    await tapKey(tester, 'onboarding-complete');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
  });

  testWidgets('a restart from the Accessibility step confirms it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(
      _onboardingAt(OnboardingStep.accessibility),
    );
    await start(tester);
    await tapKey(tester, 'onboarding-accessibility-grant');
    await leave(tester);

    // The next step comes by itself, so the message is noted as it comes.
    final said = <String>[];
    void note() {
      final message = appToastMessage.value;
      if (message != null) said.add(message);
    }

    appToastMessage.addListener(note);
    addTearDown(() => appToastMessage.removeListener(note));
    hasAccessibility = true;
    await restart(tester);

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(said, [_accessGiven]);
  });
}
