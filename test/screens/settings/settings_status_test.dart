import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../home/home_test_support.dart';

void main() {
  testWidgets('asks for a missing permission only while the window is seen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(readyPreferences);
    final native = FakeNative();
    native.answers[MethodChannelMethods.checkAccessibilityPermissions] = false;
    final status = SettingsStatus();
    addTearDown(status.dispose);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    void turn(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    Future<int> questionsIn(Duration time) async {
      native.calls.clear();
      await tester.pump(time);
      return native.calls
          .where(
            (it) => it == MethodChannelMethods.checkAccessibilityPermissions,
          )
          .length;
    }

    turn([AppLifecycleState.resumed]);
    await status.refresh();
    expect(await questionsIn(const Duration(seconds: 6)), 3);

    // The red button hides the window, the settings stay open in it.
    turn([AppLifecycleState.inactive, AppLifecycleState.hidden]);
    await status.refresh();
    expect(await questionsIn(const Duration(minutes: 1)), 0);

    // Another app can be in front of a window that is seen.
    native.calls.clear();
    turn([AppLifecycleState.inactive]);
    expect(native.calls, [MethodChannelMethods.checkAccessibilityPermissions]);
    expect(await questionsIn(const Duration(seconds: 6)), 3);

    native.answers[MethodChannelMethods.checkAccessibilityPermissions] = true;
    await questionsIn(SettingsStatus.accessInterval);
    expect(status.hasAccess, isTrue);
    expect(await questionsIn(const Duration(minutes: 1)), 0);
  });
}
