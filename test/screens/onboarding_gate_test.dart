import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_gate.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/held_writes.dart';
import '../services/native_side_stub.dart';
import '../services/url_launcher_stub.dart';

/// Knows nothing and keeps nothing.
class _BrokenService extends OnboardingService {
  _BrokenService({this.canRead = false});

  final bool canRead;

  Never _fail() => throw PlatformException(code: 'broken');

  @override
  Future<bool> shouldShowOnboarding() async => true;

  @override
  Future<OnboardingSetupState> loadState() async =>
      canRead ? const OnboardingSetupState.initial() : _fail();

  @override
  Future<void> saveState(OnboardingSetupState state) async => _fail();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(MethodChannelMethods.channelName);
  late UrlLauncherStub launcher;
  var opensSettings = true;

  /// The helper has seen that macOS gives the permission now.
  Future<void> sendGranted() =>
      sendFromNative(MethodChannelMethods.onScreenRecordingGranted);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
    });
    opensSettings = true;
    launcher = UrlLauncherStub()..answer = () => opensSettings;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkAccessibilityPermissions:
              return false;
            case MethodChannelMethods.showPermissionGuide:
              return true;
            case MethodChannelMethods.getDefaultPrompt:
              return 'Default prompt';
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpGate(
    WidgetTester tester, {
    OnboardingService? service,
  }) async {
    // The Ahem test font is much wider than the system font. Use a tall
    // window so the App context step keeps its buttons on screen.
    tester.view
      ..physicalSize = const Size(1180, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: OnboardingGate(service: service),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// What the Accessibility step says about the permission.
  String accessStatus(WidgetTester tester) => tester
      .widget<AppLiveRegion>(
        find.byKey(const Key('onboarding-accessibility-status')),
      )
      .message!;

  Future<void> chooseScreenshotModeAndContinue(
    WidgetTester tester,
    String mode,
  ) async {
    await tester.tap(find.text(mode));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();
  }

  void setScreenshotOnboardingState({
    Map<String, Object> extraValues = const {},
  }) {
    SharedPreferences.setMockInitialValues({
      ...extraValues,
      OnboardingService.completedKey: false,
      'onboarding_required_setup_completed': true,
      'onboarding_screenshot_context_skipped': false,
      'onboarding_accessibility_skipped': false,
      'onboarding_last_step': OnboardingStep.screenshotContext.value,
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
    });
  }

  testWidgets('shows onboarding on clean install', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await pumpGate(tester);

    expect(find.byKey(const Key('onboarding-screen')), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('shows home when onboarding is completed', (tester) async {
    SharedPreferences.setMockInitialValues({
      OnboardingService.completedKey: true,
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
    });

    await pumpGate(tester);

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('onboarding-screen')), findsNothing);
  });

  testWidgets('completion button stores state and opens home', (tester) async {
    await pumpGate(tester);

    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-accessibility-grant')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-skip-optional')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-complete')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(OnboardingService.completedKey), isTrue);
    expect(prefs.containsKey('api_provider'), isFalse);
    expect(prefs.containsKey('openai_model'), isFalse);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      find.text('Provider setup required for corrections'),
      findsOneWidget,
    );
  });

  for (final isGranted in [false, true]) {
    testWidgets(
      'Grant ${isGranted ? 'opens nothing when the permission is '
                'there' : 'asks for the helper and opens System Settings'}',
      (
        tester,
      ) async {
        final asked = <Object?>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == MethodChannelMethods.showPermissionGuide) {
                asked.add(call.arguments);
                return isGranted;
              }
              return null;
            });

        await pumpGate(tester);
        await tester.tap(find.byKey(const Key('onboarding-continue')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('onboarding-accessibility-grant')),
        );
        // Not to rest: after a grant the next step comes by itself.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          asked.single,
          containsPair(
            'drag',
            lookupAppLocalizations(const Locale('en')).permissionGuideDrag,
          ),
        );
        expect(launcher.launched, isGranted ? isEmpty : [accessibilityList]);
        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(
          accessStatus(tester),
          isGranted
              ? l10n.onboardingAccessibilityGranted
              : l10n.onboardingAccessibilityStillMissing,
        );
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets('Off Screenshot context completes without native permission', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final nativeMethods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          nativeMethods.add(call.method);
          return null;
        });

    await pumpGate(tester);
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    expect(
      nativeMethods,
      isNot(contains(MethodChannelMethods.showPermissionGuide)),
    );
  });

  testWidgets('nearby text opt-in saves App context and syncs native', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final nativeCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          nativeCalls.add(call);
          return null;
        });

    await pumpGate(tester);
    await tester.tap(find.byKey(const Key('onboarding-nearby-text-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('accessibility_context_mode'),
      AccessibilityContextMode.fieldAndNearby.value,
    );
    final syncCalls = nativeCalls.where(
      (call) => call.method == MethodChannelMethods.setAccessibilityContextMode,
    );
    expect(syncCalls.map((call) => call.arguments), [
      AccessibilityContextMode.fieldAndNearby.value,
    ]);
    // Nearby text alone never asks for Screen Recording.
    expect(
      nativeCalls.map((call) => call.method),
      isNot(contains(MethodChannelMethods.showPermissionGuide)),
    );
    expect(find.byKey(const Key('onboarding-complete')), findsOneWidget);
  });

  testWidgets('an opt-in that native does not take is not saved', (
    tester,
  ) async {
    addTearDown(dismissAppToast);
    setScreenshotOnboardingState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == MethodChannelMethods.setAccessibilityContextMode) {
            throw PlatformException(code: 'broken');
          }
          return null;
        });

    await pumpGate(tester);
    await tester.tap(find.byKey(const Key('onboarding-nearby-text-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    expect(appToastMessage.value, startsWith('Could not save App context.'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accessibility_context_mode'), isNull);
  });

  testWidgets('Continue without the opt-in keeps the migrated App context', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final nativeMethods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          nativeMethods.add(call.method);
          return null;
        });

    await pumpGate(tester);
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accessibility_context_mode'), isNull);
    expect(
      nativeMethods,
      isNot(contains(MethodChannelMethods.setAccessibilityContextMode)),
    );
  });

  testWidgets(
    'Application Screenshot context requests permission and saves grant',
    (
      tester,
    ) async {
      setScreenshotOnboardingState();
      final requestArgs = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method ==
                MethodChannelMethods.checkScreenRecordingPermission) {
              requestArgs.add(call.arguments);
              return {'status': 'granted'};
            }
            return null;
          });

      await pumpGate(tester);
      await chooseScreenshotModeAndContinue(tester, 'Application');

      final prefs = await SharedPreferences.getInstance();
      expect(requestArgs, [ScreenshotContextMode.activeApplication.value]);
      expect(
        prefs.getString('screenshot_context_mode'),
        ScreenshotContextMode.activeApplication.value,
      );
      expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    },
  );

  testWidgets('a granted mode is saved also when native does not take it', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => switch (call.method) {
            MethodChannelMethods.checkScreenRecordingPermission => {
              'status': 'granted',
            },
            MethodChannelMethods.setScreenshotContextMode =>
              throw PlatformException(code: 'failed'),
            _ => null,
          },
        );

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');

    // The next start tells native.
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
    expect(find.byKey(const Key('onboarding-complete')), findsOneWidget);
  });

  testWidgets('non-granted Screenshot context is saved pending, not active', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkScreenRecordingPermission) {
            return {'status': 'manualGrantRequired'};
          }
          return null;
        });

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      isNot(ScreenshotContextMode.fullScreen.value),
    );
    expect(
      prefs.getString('pending_screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
  });

  testWidgets('Skip clears a screenshot mode pending Screen Recording', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final closed = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == MethodChannelMethods.closePermissionGuide) {
            closed.add(call.arguments);
          }
          if (call.method ==
              MethodChannelMethods.checkScreenRecordingPermission) {
            return {'status': 'manualGrantRequired'};
          }
          return null;
        });

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');
    await tester.tap(find.byKey(const Key('onboarding-skip-optional')));
    await tester.pumpAndSettle();

    expect(closed, [
      {'permission': 'screenRecording'},
    ]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.off.value,
    );
  });

  testWidgets('a resumed step restores the pending mode and its status', (
    tester,
  ) async {
    setScreenshotOnboardingState(
      extraValues: {
        'pending_screenshot_context_mode':
            ScreenshotContextMode.fullScreen.value,
      },
    );
    final methods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          methods.add(call.method);
          if (call.method ==
              MethodChannelMethods.checkScreenRecordingPermission) {
            return {'status': 'manualGrantRequired'};
          }
          return null;
        });

    await pumpGate(tester);

    final control = tester.widget<AppSegmentedControl<ScreenshotContextMode>>(
      find.byKey(const Key('onboarding-screenshot-mode-control')),
    );
    expect(control.selected, ScreenshotContextMode.fullScreen);
    expect(
      find.textContaining('Screen Recording is not granted yet'),
      findsOneWidget,
    );
    // Resuming only checks; it never shows the helper.
    expect(
      methods,
      isNot(contains(MethodChannelMethods.showPermissionGuide)),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('pending_screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
  });

  testWidgets('Check again turns the pending mode on once granted', (
    tester,
  ) async {
    setScreenshotOnboardingState(
      extraValues: {
        'pending_screenshot_context_mode':
            ScreenshotContextMode.activeApplication.value,
      },
    );
    var granted = false;
    final syncedModes = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': granted ? 'granted' : 'manualGrantRequired'};
            case MethodChannelMethods.setScreenshotContextMode:
              syncedModes.add(call.arguments);
          }
          return null;
        });

    await pumpGate(tester);
    granted = true;
    await tester.tap(
      find.byKey(const Key('onboarding-screenshot-check-again')),
    );
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.activeApplication.value,
    );
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    expect(syncedModes.last, ScreenshotContextMode.activeApplication.value);
    expect(find.text('Screenshot context is enabled.'), findsOneWidget);
  });

  testWidgets('Continue and Open Screen Recording settings show the helper', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': 'manualGrantRequired'};
            case MethodChannelMethods.showPermissionGuide:
              return false;
          }
          return null;
        });
    Iterable<Object?> guides() => calls
        .where(
          (call) => call.method == MethodChannelMethods.showPermissionGuide,
        )
        .map((call) => call.arguments);

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');
    expect(guides(), [containsPair('permission', 'screenRecording')]);

    await tester.tap(
      find.byKey(const Key('onboarding-screenshot-open-settings')),
    );
    await tester.pumpAndSettle();

    expect(guides(), hasLength(2));
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('pending_screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
  });

  testWidgets('a pane that does not open is named in a message', (
    tester,
  ) async {
    addTearDown(dismissAppToast);
    setScreenshotOnboardingState();
    opensSettings = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': 'manualGrantRequired'};
            case MethodChannelMethods.showPermissionGuide:
              return false;
          }
          return null;
        });

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');

    expect(
      appToastMessage.value,
      lookupAppLocalizations(const Locale('en')).openScreenRecordingSettings,
    );

    // The user gives it by hand, and the message goes.
    await sendGranted();
    await tester.pumpAndSettle();
    expect(appToastMessage.value, isNotNull, reason: 'still missing');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkScreenRecordingPermission) {
            return {'status': 'granted'};
          }
          return null;
        });
    await sendGranted();
    await tester.pumpAndSettle();
    expect(find.text('Screenshot context is enabled.'), findsOneWidget);
    expect(appToastMessage.value, isNull);
  });

  testWidgets('a grant while System Settings opens reaches the page', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    var granted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': granted ? 'granted' : 'manualGrantRequired'};
            case MethodChannelMethods.showPermissionGuide:
              return false;
          }
          return null;
        });
    launcher.answer = () {
      granted = true;
      return true;
    };
    await pumpGate(tester);

    await chooseScreenshotModeAndContinue(tester, 'Full Screen');

    expect(find.byKey(const Key('onboarding-complete')), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('screenshot_context_mode'), 'fullScreen');
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
  });

  for (final (name, arrive) in [
    ('the helper', sendGranted),
    (
      'a return to the app',
      () async {
        TestWidgetsFlutterBinding.instance
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      },
    ),
  ]) {
    testWidgets('a waiting mode turns on from $name', (tester) async {
      setScreenshotOnboardingState();
      var granted = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.checkScreenRecordingPermission:
                return {
                  'status': granted ? 'granted' : 'manualGrantRequired',
                };
              case MethodChannelMethods.showPermissionGuide:
                return false;
            }
            return null;
          });
      await pumpGate(tester);
      await chooseScreenshotModeAndContinue(tester, 'Full Screen');

      granted = true;
      await arrive();
      await tester.pumpAndSettle();

      expect(find.text('Screenshot context is enabled.'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('screenshot_context_mode'),
        ScreenshotContextMode.fullScreen.value,
      );
      expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    });
  }

  for (final (name, isLooking) in [
    ('before a grant', false),
    ('while macOS is asked about a grant', true),
  ]) {
    testWidgets('Off takes back a waiting mode $name', (tester) async {
      setScreenshotOnboardingState();
      var granted = false;
      Completer<Object?>? look;
      final syncs = <Object?>[];
      final closed = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.checkScreenRecordingPermission:
                if (look != null) return look.future;
                return {
                  'status': granted ? 'granted' : 'manualGrantRequired',
                };
              case MethodChannelMethods.showPermissionGuide:
                return false;
              case MethodChannelMethods.closePermissionGuide:
                closed.add(call.arguments);
              case MethodChannelMethods.setScreenshotContextMode:
                syncs.add(call.arguments);
            }
            return null;
          });
      await pumpGate(tester);
      await chooseScreenshotModeAndContinue(tester, 'Full Screen');
      Future<void>? seen;
      if (isLooking) {
        look = Completer<Object?>();
        seen = sendGranted();
        await tester.pump();
      }

      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      granted = true;
      look?.complete({'status': 'granted'});
      await (seen ?? sendGranted());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Screenshot context is off.'),
        findsOneWidget,
      );
      expect(syncs.last, 'off');
      expect(syncs, isNot(contains('fullScreen')));
      expect(closed, contains(containsPair('permission', 'screenRecording')));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('screenshot_context_mode'), 'off');
      expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    });
  }

  /// The screenshot step with a Full Screen that waits, its helper open. Adds
  /// to [syncs] what native is told about the mode.
  Future<void> pumpWaitingStep(
    WidgetTester tester, {
    required List<Object?> syncs,
    required bool Function() isGranted,
    Map<String, Object> extraValues = const {},
  }) async {
    setScreenshotOnboardingState(
      extraValues: {
        ...extraValues,
        'pending_screenshot_context_mode': 'fullScreen',
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {
                'status': isGranted() ? 'granted' : 'manualGrantRequired',
              };
            case MethodChannelMethods.showPermissionGuide:
              return false;
            case MethodChannelMethods.setScreenshotContextMode:
              syncs.add(call.arguments);
          }
          return null;
        });
    await pumpGate(tester);
    await tester.tap(
      find.byKey(const Key('onboarding-screenshot-open-settings')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('another choice stops the mode that waits', (tester) async {
    final syncs = <Object?>[];
    var granted = false;
    await pumpWaitingStep(tester, syncs: syncs, isGranted: () => granted);

    await tester.tap(find.text('Around Field'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);

    granted = true;
    await sendGranted();
    await tester.pumpAndSettle();

    expect(syncs, everyElement('off'));
    expect(prefs.getString('screenshot_context_mode'), 'off');
  });

  testWidgets('Off after a grant reaches native before it is saved', (
    tester,
  ) async {
    final syncs = <Object?>[];
    var granted = false;
    await pumpWaitingStep(tester, syncs: syncs, isGranted: () => granted);
    granted = true;
    await sendGranted();
    await tester.pumpAndSettle();
    expect(syncs.last, 'fullScreen');
    final writes = HeldWrites.install(
      from: (key) => key.endsWith('pending_screenshot_context_mode'),
    );
    final told = syncs.length;

    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();

    expect(writes.isHolding, isTrue);
    expect(find.textContaining('Screenshot context is off.'), findsOneWidget);
    expect(syncs.skip(told), ['off']);
    writes.release();
    await tester.pumpAndSettle();
    expect(syncs.skip(told), everyElement('off'));
  });

  for (final step in [
    'saving the waiting mode',
    'the permission check',
    'saving the active mode',
    'clearing the waiting mode',
    'the native call',
  ]) {
    testWidgets('never shows Off while native has a mode: at $step', (
      tester,
    ) async {
      setScreenshotOnboardingState();
      final answer = Completer<Object?>();
      final told = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.checkScreenRecordingPermission:
                if (step == 'the permission check') await answer.future;
                return {'status': 'granted'};
              case MethodChannelMethods.setScreenshotContextMode:
                told.add(call.arguments);
                if (step == 'the native call' && call.arguments != 'off') {
                  await answer.future;
                }
            }
            return null;
          });
      await pumpGate(tester);
      var waitingWrites = 0;
      final writes = switch (step) {
        'saving the waiting mode' => HeldWrites.install(
          from: (key) => key.endsWith('pending_screenshot_context_mode'),
        ),
        'saving the active mode' => HeldWrites.install(
          from: (key) => key == 'flutter.screenshot_context_mode',
        ),
        'clearing the waiting mode' => HeldWrites.install(
          from: (key) =>
              key.endsWith('pending_screenshot_context_mode') &&
              ++waitingWrites == 2,
        ),
        _ => null,
      };
      await chooseScreenshotModeAndContinue(tester, 'Full Screen');

      await tester.tap(find.text('Off'));
      await tester.tap(find.byKey(const Key('onboarding-skip-optional')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppSegmentedControl<ScreenshotContextMode>>(
              find.byType(AppSegmentedControl<ScreenshotContextMode>),
            )
            .selected,
        ScreenshotContextMode.fullScreen,
      );

      writes?.release();
      if (!answer.isCompleted) answer.complete();
      await tester.pumpAndSettle();
      expect(told.last, 'fullScreen');
    });
  }

  testWidgets('Skip reaches native first, while a grant is being saved', (
    tester,
  ) async {
    final syncs = <Object?>[];
    var granted = false;
    await pumpWaitingStep(
      tester,
      syncs: syncs,
      isGranted: () => granted,
      // Skip saves this too, before the screenshot.
      extraValues: {'accessibility_context_mode': 'fieldAndNearby'},
    );
    final writes = HeldWrites.install(
      from: (key) => key.endsWith('pending_screenshot_context_mode'),
    );
    granted = true;
    final seen = sendGranted();
    await tester.pump();
    expect(writes.isHolding, isTrue);
    final told = syncs.length;

    await tester.tap(find.byKey(const Key('onboarding-skip-optional')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Screenshot context is off.'), findsOneWidget);
    expect(syncs.skip(told), ['off']);
    writes.release();
    await seen;
    await tester.pumpAndSettle();
    expect(syncs.skip(told), everyElement('off'));
  });

  testWidgets('a waiting mode turns on on a return to the app after setup', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    var granted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': granted ? 'granted' : 'manualGrantRequired'};
            case MethodChannelMethods.showPermissionGuide:
              return false;
            case MethodChannelMethods.getDefaultPrompt:
              return 'Default prompt';
          }
          return null;
        });
    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');
    for (final key in ['onboarding-continue', 'onboarding-complete']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    expect(find.byType(HomeScreen), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    granted = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
  });

  testWidgets('an Accessibility list that does not open is named in a '
      'message', (tester) async {
    addTearDown(dismissAppToast);
    opensSettings = false;
    var isTrusted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkAccessibilityPermissions) {
            return isTrusted;
          }
          return false;
        });
    await pumpGate(tester);
    for (final key in [
      'onboarding-continue',
      'onboarding-accessibility-grant',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    expect(
      appToastMessage.value,
      lookupAppLocalizations(const Locale('en')).openAccessibilitySettings,
    );

    // The message goes once the permission is there.
    isTrusted = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(appToastMessage.value, isNull);
    await tester.pumpAndSettle();
  });

  testWidgets('the helper that sees Accessibility leads the step on', (
    tester,
  ) async {
    var isTrusted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkAccessibilityPermissions) {
            return isTrusted;
          }
          return false;
        });
    await pumpGate(tester);
    for (final key in [
      'onboarding-continue',
      'onboarding-accessibility-grant',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    // The app stays behind System Settings.
    isTrusted = true;
    await sendFromNative(MethodChannelMethods.onAccessibilityGranted);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      accessStatus(tester),
      lookupAppLocalizations(const Locale('en')).onboardingAccessibilityGranted,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('onboarding-screenshot-mode-control')),
      findsOneWidget,
    );
  });

  testWidgets('the warning about Skip goes once the permission is there', (
    tester,
  ) async {
    addTearDown(dismissAppToast);
    opensSettings = false;
    var isTrusted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkAccessibilityPermissions) {
            return isTrusted;
          }
          return false;
        });
    final warning = find.text(
      lookupAppLocalizations(const Locale('en')).onboardingAccessibilitySkipped,
    );
    await pumpGate(tester);
    for (final key in [
      'onboarding-continue',
      'onboarding-accessibility-grant',
      'onboarding-accessibility-skip',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    expect(warning, findsOneWidget);
    expect(appToastMessage.value, isNull, reason: 'it is of the step before');

    isTrusted = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(warning, findsNothing);
  });

  testWidgets('Skip for Accessibility closes its helper', (tester) async {
    final closed = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == MethodChannelMethods.closePermissionGuide) {
            closed.add(call.arguments);
          }
          return null;
        });
    await pumpGate(tester);
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('onboarding-accessibility-skip')));
    await tester.pumpAndSettle();

    expect(closed, [
      {'permission': 'accessibility'},
    ]);
  });

  testWidgets('Off and Continue turn off a mode granted by Check again', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final syncedModes = <Object?>[];
    var granted = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              return {'status': granted ? 'granted' : 'manualGrantRequired'};
            case MethodChannelMethods.setScreenshotContextMode:
              syncedModes.add(call.arguments);
          }
          return null;
        });

    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');
    granted = true;
    await tester.tap(
      find.byKey(const Key('onboarding-screenshot-check-again')),
    );
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );

    await chooseScreenshotModeAndContinue(tester, 'Off');

    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.off.value,
    );
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    expect(syncedModes.last, ScreenshotContextMode.off.value);
    expect(find.byKey(const Key('onboarding-complete')), findsOneWidget);
  });

  testWidgets('a resumed mode on unsupported macOS is dropped', (
    tester,
  ) async {
    setScreenshotOnboardingState(
      extraValues: {
        'pending_screenshot_context_mode':
            ScreenshotContextMode.fullScreen.value,
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method ==
              MethodChannelMethods.checkScreenRecordingPermission) {
            return {'status': 'unsupported'};
          }
          return null;
        });

    await pumpGate(tester);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pending_screenshot_context_mode'), isNull);
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.off.value,
    );
    expect(
      find.text('Screenshot context requires macOS 14 or later.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('onboarding-screenshot-check-again')),
      findsNothing,
    );
  });

  testWidgets('the window waits for the first real page', (tester) async {
    setScreenshotOnboardingState(
      extraValues: {
        'pending_screenshot_context_mode':
            ScreenshotContextMode.fullScreen.value,
      },
    );
    final answer = Completer<Map<String, String>>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async =>
              call.method == MethodChannelMethods.checkScreenRecordingPermission
              ? answer.future
              : null,
        );
    tester.binding.resetFirstFrameSent();

    await pumpGate(tester);

    expect(tester.binding.sendFramesToEngine, isFalse);
    expect(find.byKey(const Key('onboarding-screen')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    answer.complete({'status': 'manualGrantRequired'});
    await tester.pumpAndSettle();

    expect(tester.binding.sendFramesToEngine, isTrue);
    expect(find.byKey(const Key('onboarding-screen')), findsOneWidget);
  });

  testWidgets('starts at the first step when the progress cannot be read', (
    tester,
  ) async {
    await pumpGate(tester, service: _BrokenService());

    expect(find.byKey(const Key('onboarding-continue')), findsOneWidget);
    expect(find.text('AI Provider'), findsOneWidget);
  });

  testWidgets('goes on when the progress cannot be stored', (tester) async {
    await pumpGate(tester, service: _BrokenService(canRead: true));

    for (final button in [
      'continue',
      'accessibility-skip',
      'skip-optional',
      'complete',
    ]) {
      await tester.tap(find.byKey(Key('onboarding-$button')));
      await tester.pumpAndSettle();
    }

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('Continue goes on without Screen Recording, the mode waits', (
    tester,
  ) async {
    setScreenshotOnboardingState();
    final requests = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case MethodChannelMethods.checkScreenRecordingPermission:
              requests.add(call.method);
              return {'status': 'manualGrantRequired'};
          }
          return null;
        });
    await pumpGate(tester);
    await chooseScreenshotModeAndContinue(tester, 'Full Screen');
    expect(find.byKey(const Key('onboarding-complete')), findsNothing);

    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('onboarding-complete')), findsOneWidget);
    // Before and after the helper, and once more on the second Continue.
    expect(
      requests,
      List.filled(3, MethodChannelMethods.checkScreenRecordingPermission),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('screenshot_context_mode'),
      ScreenshotContextMode.off.value,
    );
    expect(
      prefs.getString('pending_screenshot_context_mode'),
      ScreenshotContextMode.fullScreen.value,
    );
  });
}
