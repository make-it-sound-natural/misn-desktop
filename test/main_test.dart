import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/main.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/onboarding_service.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/native_side_stub.dart';

void main() {
  late NativeSideStub native;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      OnboardingService.completedKey: true,
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
    });
    native = NativeSideStub();
  });

  BuildContext page(WidgetTester tester) =>
      tester.element(find.byType(HomeScreen));

  testWidgets('everything knows when macOS asks for less motion', (
    tester,
  ) async {
    native.answers[MethodChannelMethods.getReduceMotion] = () => true;

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(MediaQuery.disableAnimationsOf(page(tester)), isTrue);

    await native.send(MethodChannelMethods.onReduceMotionChanged, false);
    await tester.pumpAndSettle();
    expect(MediaQuery.disableAnimationsOf(page(tester)), isFalse);
  });

  testWidgets('no button takes its time for somebody who wants less motion', (
    tester,
  ) async {
    native.answers[MethodChannelMethods.getReduceMotion] = () => true;
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final grounds = tester.widgetList<Material>(
      find.descendant(
        of: find.bySubtype<ButtonStyleButton>(),
        matching: find.byType(Material),
      ),
    );
    expect(grounds.length, greaterThanOrEqualTo(4));
    expect(
      {for (final ground in grounds) ground.animationDuration},
      {Duration.zero},
    );
  });

  testWidgets('a held key presses a button once on every screen', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final screens = find.byType(Navigator).first;
    expect(
      find.ancestor(of: screens, matching: find.byType(AppSinglePress)),
      findsOneWidget,
    );
  });

  testWidgets('the first frame has the chosen theme', (tester) async {
    final appearance = AppearanceController();
    addTearDown(appearance.dispose);
    await appearance.setThemeMode(AppearanceThemeMode.dark);

    await tester.pumpWidget(MyApp(appearance: appearance));

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    await tester.pumpAndSettle();
  });
}
