import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_caps.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_stage.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recording.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

import 'control_harness.dart';

void main() {
  final stage = find.byType(ShortcutRecorderStage);

  late ValueNotifier<(ShortcutRecordingState, String)> now;

  Future<void> pumpStage(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool reducesMotion = false,
  }) async {
    now = ValueNotifier((ShortcutRecordingState.idle, ''));
    addTearDown(now.dispose);
    await pumpControl(
      tester,
      AppHueScope(
        hue: AppPalette.light.purple,
        child: SizedBox(
          width: 460,
          child: ValueListenableBuilder(
            valueListenable: now,
            builder: (context, value, _) =>
                ShortcutRecorderStage(state: value.$1, shortcut: value.$2),
          ),
        ),
      ),
      locale: locale,
      reducesMotion: reducesMotion,
    );
  }

  Future<void> go(
    WidgetTester tester,
    ShortcutRecordingState state,
    String shortcut, [
    Duration time = const Duration(seconds: 1),
  ]) async {
    now.value = (state, shortcut);
    await tester.pump();
    await tester.pump(time);
  }

  double middleOf(WidgetTester tester, String key) =>
      tester.getCenter(find.text(key)).dx;

  ToneWave wave(WidgetTester tester) => tester.widget(find.byType(ToneWave));

  Color ground(WidgetTester tester) =>
      (tester
                  .widget<Container>(
                    find
                        .descendant(
                          of: stage,
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration)
          .color!;

  testWidgets('a cap grows in the middle and pushes the others aside', (
    tester,
  ) async {
    await pumpStage(tester);
    await go(tester, ShortcutRecordingState.recording, 'cmd');
    final middle = tester.getCenter(stage).dx;
    expect(middleOf(tester, '⌘'), moreOrLessEquals(middle, epsilon: 0.01));

    await go(
      tester,
      ShortcutRecordingState.recording,
      'cmd+j',
      const Duration(milliseconds: 60),
    );
    final onTheWay = middleOf(tester, '⌘');
    expect(onTheWay, lessThan(middle));
    await go(tester, ShortcutRecordingState.recording, 'cmd+j');
    expect(middleOf(tester, '⌘'), lessThan(onTheWay));
    expect(
      (middleOf(tester, '⌘') + middleOf(tester, 'J')) / 2,
      moreOrLessEquals(middle, epsilon: 0.01),
    );
  });

  testWidgets('a cap whose key is replaced leaves from its place', (
    tester,
  ) async {
    await pumpStage(tester);
    await go(tester, ShortcutRecordingState.recording, 'cmd+shift+j');
    await go(
      tester,
      ShortcutRecordingState.recording,
      'cmd+k',
      const Duration(milliseconds: 40),
    );
    expect(find.text('⇧'), findsOneWidget);
    expect(find.text('J'), findsOneWidget);
    expect(middleOf(tester, '⌘'), lessThan(middleOf(tester, '⇧')));

    // It comes back before it is gone.
    await go(
      tester,
      ShortcutRecordingState.recording,
      'cmd+shift+k',
      const Duration(milliseconds: 40),
    );
    expect(find.text('⇧'), findsOneWidget);
    await go(tester, ShortcutRecordingState.recording, 'cmd+shift+k');
    expect(find.text('J'), findsNothing);
    expect(middleOf(tester, '⌘'), lessThan(middleOf(tester, '⇧')));
    expect(middleOf(tester, '⇧'), lessThan(middleOf(tester, 'K')));

    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('the wave runs through the middle of the caps', (tester) async {
    await pumpStage(tester);
    await go(tester, ShortcutRecordingState.valid, 'cmd+j');

    expect(
      tester.getCenter(find.byType(ToneWave)).dy,
      moreOrLessEquals(tester.getCenter(find.text('J')).dy, epsilon: 0.5),
    );
  });

  testWidgets('the wave fades out beside the caps', (tester) async {
    final fades = find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).gradient is LinearGradient,
    );
    double opacityOf(Finder fade) => tester
        .widget<Opacity>(
          find.ancestor(of: fade, matching: find.byType(Opacity)).first,
        )
        .opacity;

    await pumpStage(tester);
    expect(opacityOf(fades.first), 0, reason: 'there is no cap');

    await go(tester, ShortcutRecordingState.valid, 'cmd+j');
    expect(opacityOf(fades.first), 1);
    final caps = tester.getRect(find.byType(ShortcutRecorderCaps));
    final middle = tester.getCenter(stage).dx;
    final before = tester.getRect(fades.first);
    final after = tester.getRect(fades.last);
    expect(before.right, lessThan(middleOf(tester, '⌘') - caps.height / 2));
    expect(after.left, greaterThan(middleOf(tester, 'J') + caps.height / 2));
    expect(middle - before.right, moreOrLessEquals(after.left - middle));
  });

  testWidgets('stays the same from the left to the right in Arabic', (
    tester,
  ) async {
    await pumpStage(tester, locale: const Locale('ar'));
    await go(tester, ShortcutRecordingState.valid, 'cmd+shift+j');

    expect(middleOf(tester, '⌘'), lessThan(middleOf(tester, '⇧')));
    expect(middleOf(tester, '⇧'), lessThan(middleOf(tester, 'J')));
  });

  testWidgets('keys that cannot be used are red and shake', (tester) async {
    await pumpStage(tester);
    const palette = AppPalette.light;
    for (final state in [
      ShortcutRecordingState.invalid,
      ShortcutRecordingState.refused,
    ]) {
      await go(tester, ShortcutRecordingState.recording, 'cmd+j');
      expect(ground(tester), palette.purple.field);
      final place = middleOf(tester, 'J');
      await go(tester, state, 'cmd+j', const Duration(milliseconds: 45));
      expect(middleOf(tester, 'J'), lessThan(place));

      await go(tester, state, 'cmd+j');
      expect(middleOf(tester, 'J'), place);
      expect(ground(tester), palette.onRaised(palette.red).field);
      expect(wave(tester).amplitude, 0);
    }
  });

  testWidgets('nothing shakes with reduced motion', (tester) async {
    await pumpStage(tester, reducesMotion: true);
    await go(tester, ShortcutRecordingState.recording, 'cmd+j');
    final place = middleOf(tester, 'J');
    await go(
      tester,
      ShortcutRecordingState.refused,
      'cmd+j',
      const Duration(milliseconds: 45),
    );

    expect(middleOf(tester, 'J'), place);
    expect(
      ground(tester),
      AppPalette.light.onRaised(AppPalette.light.red).field,
    );
  });

  testWidgets('the wave runs only while something happens', (tester) async {
    await pumpStage(tester);
    for (final (state, runs) in const [
      (ShortcutRecordingState.idle, false),
      (ShortcutRecordingState.recording, true),
      (ShortcutRecordingState.valid, false),
      (ShortcutRecordingState.validating, true),
      (ShortcutRecordingState.refused, false),
      (ShortcutRecordingState.invalid, false),
    ]) {
      await go(tester, state, 'cmd+j');
      expect(wave(tester).isRunning, runs, reason: '$state');
      // Without an end this would never settle.
      if (!runs) await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, runs, reason: '$state');
    }
  });
}
