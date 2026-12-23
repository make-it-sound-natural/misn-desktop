import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/target_profile_delete_dialog.dart';

import '../services/saved_target_profiles.dart';
import 'dialog_harness.dart';

/// Deletes a profile only when it is told to.
class _SlowService extends TargetProfileService {
  final Completer<void> go = Completer();
  int calls = 0;

  @override
  Future<TargetProfileRemovalResult> removeCustomProfile(String id) async {
    calls++;
    await go.future;
    return super.removeCustomProfile(id);
  }
}

void main() {
  final own = ownProfile('own', name: 'Support voice');
  final delete = find.widgetWithText(FilledButton, 'Delete');

  late List<TargetProfileRemovalResult?> results;

  setUp(() {
    results = [];
    saveTargetProfiles([own], chosen: 'own');
  });

  Future<void> ask(
    WidgetTester tester, {
    TargetProfileService? service,
    bool isPressedTwice = false,
  }) async {
    await pumpDialogPage(
      tester,
      hue: (palette) => palette.green,
      onOpen: (context) async => results.add(
        await askToDeleteTargetProfile(
          context: context,
          service: service ?? TargetProfileService(),
          profile: own,
        ),
      ),
    );
    if (isPressedTwice) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    } else {
      await tester.tap(find.text('open'));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('it asks in red and names the profile', (tester) async {
    await ask(tester);

    expect(find.text('Delete profile?'), findsOneWidget);
    expect(find.textContaining(isolated('Support voice')), findsOneWidget);
    expect(AppHueScope.of(tester.element(delete)), AppPalette.light.red);
  });

  testWidgets('Enter keeps the profile', (tester) async {
    await ask(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(results, [null]);
    expect(await TargetProfileService().getCustomProfiles(), [own]);
  });

  testWidgets('two clicks delete once, and it closes when that is done', (
    tester,
  ) async {
    final service = _SlowService();
    await ask(tester, service: service);

    await tester.tap(delete);
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    service.go.complete();
    await tester.pumpAndSettle();
    expect(service.calls, 1);
    expect(find.byType(Dialog), findsNothing);
    expect(results.single?.fallbackProfile?.id, 'americanEnglish');
    expect(await TargetProfileService().getCustomProfiles(), isEmpty);
  });

  testWidgets('the answer comes too when the dialog closes before', (
    tester,
  ) async {
    final service = _SlowService();
    await ask(tester, service: service);
    await tester.tap(delete);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    service.go.complete();
    await tester.pumpAndSettle();

    expect(results.single?.removed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pressing Enter twice opens it once', (tester) async {
    await ask(tester, isPressedTwice: true);

    expect(find.byType(Dialog), findsOneWidget);
    expect(results, [null], reason: 'the second one gives up');
  });
}
