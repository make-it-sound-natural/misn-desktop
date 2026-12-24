import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations_en.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/results_row.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/corrected_text.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

import 'home_test_support.dart';

void main() {
  const balanced = CorrectionVariantKind.balanced;
  const casual = CorrectionVariantKind.casual;
  const formal = CorrectionVariantKind.formal;
  const concise = CorrectionVariantKind.concise;
  final l10n = AppLocalizationsEn();

  late TestRewrite test;
  late List<int> applied;
  late List<int> copied;

  Future<void> pumpRow(
    WidgetTester tester, {
    Size window = const Size(1180, 720),
    double scale = 1,
    double editorFontSize = 16,
    TextDirection? textDirection,
    Locale? locale,
    bool isMotionReduced = false,
  }) async {
    test = await TestRewrite.create();
    applied = [];
    copied = [];
    // A selection goes with the focus only in the app that is in front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final layout = RewriteLayout(
      size: Size(window.width - 40, window.height - 76),
      scale: scale,
      editorFontSize: editorFontSize,
      unfold: 1,
    );
    await pumpInApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: layout.size.width,
            height: layout.cardHeight,
            child: ListenableBuilder(
              listenable: test.controller,
              builder: (context, _) => ResultsRow(
                flow: test.controller.state,
                layout: layout,
                defaultVariant: test.settings.defaultVariant,
                flashIndex: test.controller.flashIndex,
                onApply: applied.add,
                onCopy: copied.add,
                onOpenCorrections: test.controller.openCorrections,
              ),
            ),
          ),
        ),
      ),
      size: window,
      menuFontSize: 14 * scale,
      textDirection: textDirection,
      locale: locale,
      isMotionReduced: isMotionReduced,
    );
  }

  Future<void> run(WidgetTester tester, [String text = 'one two']) async {
    await test.run(text);
    await tester.pumpAndSettle();
  }

  Finder cardOf(CorrectionVariantKind kind) =>
      find.byWidgetPredicate((w) => w is VariantCard && w.kind == kind);

  Finder inCard(CorrectionVariantKind kind, Finder what) =>
      find.descendant(of: cardOf(kind), matching: what);

  Finder editsOf(CorrectionVariantKind kind) =>
      inCard(kind, find.textContaining(RegExp('edit|text')));

  List<double> widths(WidgetTester tester) => [
    for (final kind in CorrectionVariantKind.values)
      tester.getSize(cardOf(kind)).width,
  ];

  /// Goes through a movement and checks every picture of it.
  Future<void> expectCalm(WidgetTester tester) async {
    var last = widths(tester);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = widths(tester);
      expect(
        now.reduce((a, b) => a + b),
        moreOrLessEquals(1140 - 3 * RewriteLayout.gap),
      );
      for (final (i, width) in now.indexed) {
        expect((width - last[i]).abs(), lessThan(110));
      }
      last = now;
    }
    await tester.pumpAndSettle();
    expect(widths(tester), last);
  }

  /// A place in the card where nothing stands.
  Offset besideText(WidgetTester tester, CorrectionVariantKind kind) {
    final foot = tester.getRect(inCard(kind, find.byType(FilledButton)));
    return Offset(foot.center.dx, foot.top - 30);
  }

  group('the widths', () {
    testWidgets('are the same until corrections are open', (tester) async {
      await pumpRow(tester);
      await run(tester);

      expect(widths(tester).toSet(), {276.0});

      await tester.tap(editsOf(casual));
      await tester.pump();
      await expectCalm(tester);

      final [first, second, third, fourth] = widths(tester);
      expect({first, third, fourth}, hasLength(1));
      expect(second, greaterThan(600));
      expect(first, lessThan(180));
    });

    testWidgets('go on from where they are when another card opens', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(cardOf(concise));
      await tester.pump();
      await expectCalm(tester);

      expect(widths(tester).last, greaterThan(600));
      expect(widths(tester).first, lessThan(180));
    });

    testWidgets('change at once when macOS asks for less motion', (
      tester,
    ) async {
      await pumpRow(tester, isMotionReduced: true);
      await run(tester);

      await tester.tap(editsOf(balanced));
      await tester.pump();

      expect(widths(tester).first, greaterThan(600));
    });
  });

  testWidgets('the cards stand in the reading direction', (tester) async {
    await pumpRow(tester, textDirection: TextDirection.rtl);
    await run(tester);

    expect(
      tester.getTopLeft(cardOf(balanced)).dx,
      greaterThan(tester.getTopLeft(cardOf(casual)).dx),
    );
  });

  group('a style that the model has left out', () {
    Future<void> runWithout(WidgetTester tester) async {
      test.native.generate = (_) async =>
          '---BALANCED---\nfirst\n---CASUAL---\nsecond\n---CONCISE---\nlast';
      await run(tester);
    }

    testWidgets('leaves its card without a text', (tester) async {
      await pumpRow(tester);
      await runWithout(tester);

      expect(inCard(formal, find.byType(FilledButton)), findsNothing);
      expect(inCard(formal, find.text(l10n.formalHint)), findsNothing);
      expect(inCard(formal, find.text(l10n.noTextInStyle)), findsOneWidget);
      expect(inCard(concise, find.text('last')), findsOneWidget);
    });

    testWidgets('waits for it only as long as a run goes on', (tester) async {
      await pumpRow(tester);
      await runWithout(tester);
      double topOf(CorrectionVariantKind kind) =>
          tester.getTopLeft(inCard(kind, find.byType(ToneWave))).dy;
      expect(topOf(formal), topOf(casual), reason: 'it does not wait');

      final answer = Completer<String>();
      test.native.generate = (_) => answer.future;
      unawaited(test.run('three'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(inCard(formal, find.text(l10n.formalHint)), findsOneWidget);
      expect(inCard(formal, find.text(l10n.noTextInStyle)), findsNothing);
      expect(topOf(formal), greaterThan(topOf(casual)));

      test.controller.cancel();
      await tester.pumpAndSettle();
      expect(inCard(formal, find.text(l10n.noTextInStyle)), findsOneWidget);
      expect(topOf(formal), topOf(casual));
      answer.complete('');
      await tester.pumpAndSettle();
    });

    testWidgets('screen readers hear which one it is', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpRow(tester);
      await run(tester);
      expect(tester.takeAnnouncements(), isEmpty);

      await runWithout(tester);

      expect(
        tester.takeAnnouncements().map((it) => it.message),
        ['Formal: no text'],
      );
      semantics.dispose();
    });

    testWidgets('does not make its card look like a button', (tester) async {
      await pumpRow(tester);
      await runWithout(tester);
      BoxDecoration field(CorrectionVariantKind kind) =>
          tester
                  .widgetList<DecoratedBox>(
                    inCard(kind, find.byType(DecoratedBox)),
                  )
                  .first
                  .decoration
              as BoxDecoration;
      final before = field(formal);
      final other = field(concise);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: tester.getCenter(cardOf(formal)));
      await tester.pumpAndSettle();
      expect(field(formal), before);
      expect(inCard(formal, find.byType(AppTap)), findsNothing);

      await mouse.moveTo(tester.getCenter(cardOf(concise)));
      await tester.pumpAndSettle();
      expect(field(concise), isNot(other), reason: 'this one can be applied');
    });

    testWidgets('has room for its words beside an opened one', (tester) async {
      await pumpRow(tester, locale: const Locale('de'));
      await runWithout(tester);
      test.controller.openCorrections(0);
      await tester.pumpAndSettle();

      final words = tester.getRect(
        inCard(formal, find.text('Kein Text in diesem Stil')),
      );
      final card = tester.getRect(cardOf(formal));
      expect(words.right, lessThanOrEqualTo(card.right - 18));
      expect(words.width, greaterThan(80));
    });

    testWidgets('moves no other text to its place', (tester) async {
      await pumpRow(tester);
      await runWithout(tester);

      await tester.tap(inCard(concise, find.text(l10n.apply)));
      await tester.tapAt(tester.getCenter(cardOf(formal)));

      expect(applied, [2]);
    });

    testWidgets('gives its card no corrections to open', (tester) async {
      await pumpRow(tester);
      await runWithout(tester);

      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(cardOf(formal)));
      await tester.pumpAndSettle();

      expect(test.controller.state.openedIndex, 0);
    });
  });

  testWidgets('the texts scroll together', (tester) async {
    await pumpRow(tester);
    String lines(int count) =>
        [for (var i = 0; i < count; i++) 'line $i'].join('\n');
    test.native.generate = (_) async =>
        '---BALANCED---\n${lines(30)}\n---CASUAL---\n${lines(60)}\n'
        '---FORMAL---\nshort\n---CONCISE---\n${lines(40)}';
    await run(tester);
    ScrollPosition positionOf(CorrectionVariantKind kind) =>
        tester.widget<VariantCard>(cardOf(kind)).scroll.position;

    final wheel = TestPointer(1, PointerDeviceKind.mouse);
    final place = tester.getCenter(cardOf(casual));
    await tester.sendEventToBinding(wheel.hover(place));
    await tester.sendEventToBinding(wheel.scroll(const Offset(0, 300)));
    await tester.pump();

    final share =
        positionOf(casual).pixels / positionOf(casual).maxScrollExtent;
    expect(positionOf(casual).pixels, 300);
    for (final kind in [balanced, concise]) {
      final position = positionOf(kind);
      expect(
        position.pixels / position.maxScrollExtent,
        moreOrLessEquals(share),
      );
    }
    expect(positionOf(formal).pixels, 0);
  });

  group('a click on a card', () {
    testWidgets('beside the text applies it', (tester) async {
      await pumpRow(tester);
      await run(tester);

      await tester.tapAt(
        besideText(tester, casual),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      // The wave belongs to the card, too.
      await tester.tapAt(
        tester.getTopLeft(cardOf(formal)) + const Offset(60, 30),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      expect(applied, [1, 2]);
    });

    testWidgets('in the text does nothing', (tester) async {
      await pumpRow(tester);
      await run(tester);

      await tester.tap(
        find.text('one two casual'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      expect(applied, isEmpty);
    });

    testWidgets('that moves away does nothing', (tester) async {
      await pumpRow(tester);
      await run(tester);

      final mouse = await tester.startGesture(
        besideText(tester, casual),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(40, 0));
      await mouse.moveBy(const Offset(40, 0));
      await mouse.up();
      await tester.pumpAndSettle();

      expect(applied, isEmpty);
    });

    Future<void> selectIn(WidgetTester tester, String text) async {
      final words = tester.getRect(find.text(text));
      final mouse = await tester.startGesture(
        words.centerLeft + const Offset(1, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await mouse.moveTo(words.centerLeft + const Offset(40, 0));
      await mouse.moveTo(words.centerLeft + const Offset(80, 0));
      await mouse.up();
      await tester.pumpAndSettle();
    }

    Future<void> clickBeside(
      WidgetTester tester,
      CorrectionVariantKind kind,
    ) async {
      await tester.tapAt(
        besideText(tester, kind),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
    }

    for (final (place, kind) in [
      ('the same card', casual),
      ('another card', formal),
    ]) {
      testWidgets('only takes a selection away in $place', (tester) async {
        await pumpRow(tester);
        await run(tester);
        await selectIn(tester, 'one two casual');

        await clickBeside(tester, kind);
        expect(applied, isEmpty);

        await clickBeside(tester, kind);
        expect(applied, [kind.index]);
      });
    }

    testWidgets('applies newer texts, although an older one was selected', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await selectIn(tester, 'one two casual');
      await run(tester, 'three four');

      await clickBeside(tester, formal);

      expect(applied, [formal.index]);
    });

    testWidgets(
      'starts a new selection in a newer text',
      (tester) async {
        await pumpRow(tester);
        await run(tester);
        final start = tester.getRect(find.text('one two casual')).centerLeft;
        const mouse = PointerDeviceKind.mouse;
        await tester.tapAt(start + const Offset(56, -9), kind: mouse);
        await tester.pump();
        // Beside the text, where a menu opens without a selected word.
        await tester.tapAt(
          start + const Offset(112, -22),
          kind: mouse,
          buttons: kSecondaryButton,
        );
        await tester.pump();
        await test.run('one two');
        await tester.pump();

        final drag = await tester.startGesture(
          start + const Offset(54, 23),
          kind: mouse,
        );
        await tester.pump();
        await drag.moveTo(start + const Offset(94, 12));
        await tester.pump();
        await drag.moveTo(start + const Offset(134, 1));
        await tester.pump();
        await drag.up();

        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('applies also after a refused key has taken a selected text', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await selectIn(tester, 'one two casual');
      test.native.generate = (_) async => throw PlatformException(
        code: 'API_ERROR',
        details: {'reason': 'auth', 'provider': 'openrouter', 'message': ''},
      );
      await run(tester);
      expect(test.controller.state.hasVariants, isFalse);
      test.native.generate = (text) async => markedVariants(text);
      await run(tester);

      await clickBeside(tester, casual);

      expect(applied, [casual.index]);
    });

    testWidgets('waits while a run goes on', (tester) async {
      await pumpRow(tester);
      await run(tester);
      final answer = Completer<String>();
      test.native.generate = (_) => answer.future;
      unawaited(test.run('three'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tapAt(besideText(tester, casual));
      await tester.tap(
        inCard(casual, find.byType(FilledButton)),
        warnIfMissed: false,
      );
      await tester.pump();

      expect(applied, isEmpty);
      answer.complete(markedVariants('three'));
      await tester.pumpAndSettle();
      expect(find.text('three casual'), findsOneWidget);
    });
  });

  group('the corrections', () {
    testWidgets('are counted on the card', (tester) async {
      await pumpRow(tester);
      test.native.generate = (_) async =>
          '---BALANCED---\nI have one apple\n'
          '---CASUAL---\nI has one apple\n'
          '---FORMAL---\nНичего общего с этим текстом\n'
          '---CONCISE---\nI have two pears';
      await run(tester, 'I has one apple');

      expect(inCard(balanced, find.text(l10n.editsCount(1))), findsOneWidget);
      expect(inCard(casual, find.text(l10n.editsCount(0))), findsOneWidget);
      expect(inCard(formal, find.text(l10n.editsNewText)), findsOneWidget);
    });

    testWidgets('are found against the text of the run', (tester) async {
      await pumpRow(tester);
      await run(tester);
      final before = inCard(balanced, editsOf(balanced)).evaluate().first;
      final words = (before.widget as Text).data;

      test.source.text = 'something else';
      await tester.pumpAndSettle();

      expect(inCard(balanced, find.text(words!)), findsOneWidget);
    });

    testWidgets('open with a click and close with the same button', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      expect(find.byType(CorrectedText), findsNothing);

      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();
      expect(inCard(balanced, find.byType(CorrectedText)), findsOneWidget);
      expect(find.byType(CorrectedText), findsOneWidget);
      expect(find.text(l10n.allStyles), findsOneWidget);

      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();
      expect(find.byType(CorrectedText), findsNothing);
      expect(test.controller.state.openedIndex, isNull);
    });

    testWidgets('of a slim card open with a click anywhere on it', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();

      await tester.tapAt(
        tester.getBottomRight(cardOf(concise)) - const Offset(30, 30),
      );
      await tester.pumpAndSettle();

      expect(test.controller.state.openedIndex, 3);
      expect(applied, isEmpty);
    });

    testWidgets('are explained in the colours that they have', (tester) async {
      await pumpRow(tester);
      test.native.generate = (_) async =>
          '---BALANCED---\nI have one apple\n'
          '---CASUAL---\nI have one apple\n'
          '---FORMAL---\nI have one apple\n'
          '---CONCISE---\nI have one apple';
      await run(tester, 'I has one apple');

      for (final kind in CorrectionVariantKind.values) {
        test.controller.openCorrections(kind.index);
        await test.controller.apply(kind.index);
        await tester.pumpAndSettle();
        final marked = <String?, Color?>{};
        tester
            .widget<RichText>(
              find.descendant(
                of: find.byType(CorrectedText),
                matching: find.byType(RichText),
              ),
            )
            .text
            .visitChildren((span) {
              marked[(span as TextSpan).text] = span.style?.color;
              return true;
            });
        Color explained(String word) =>
            tester.widget<Text>(inCard(kind, find.text(word))).style!.color!;

        final removed = explained(l10n.editsRemoved);
        expect(removed, marked['has']);
        expect(
          find
              .ancestor(
                of: inCard(kind, find.text(l10n.editsRemoved)),
                matching: find.byType(CustomPaint),
              )
              .first,
          paints
            ..paragraph()
            ..path(color: AppPalette.light.ring.first),
        );
        expect(explained(l10n.editsAdded), marked['have']);
        // The field of an applied card is the deepest one.
        final card = tester
            .widget<DecoratedBox>(
              inCard(kind, find.byType(DecoratedBox)).first,
            )
            .decoration;
        final light = (card as BoxDecoration).color!.computeLuminance() + 0.05;
        expect(
          light / (removed.computeLuminance() + 0.05),
          greaterThan(4.5),
          reason: kind.name,
        );
      }
    });

    testWidgets('leave a click beside them without effect', (tester) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();

      await tester.tapAt(besideText(tester, balanced));
      await tester.pumpAndSettle();

      expect(applied, isEmpty);
      expect(test.controller.state.openedIndex, 0);
    });
  });

  group('the keyboard', () {
    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key, platform: 'macos');
      await tester.pumpAndSettle();
    }

    /// Whether what has the focus lies around or in [what].
    bool isFocused(WidgetTester tester, Finder what) {
      final focused = FocusManager.instance.primaryFocus!.context!;
      final rect = tester.getRect(find.byWidget(focused.widget));
      return rect.contains(tester.getCenter(what));
    }

    testWidgets('goes through one card after the other', (tester) async {
      await pumpRow(tester);
      await run(tester);

      final order = [
        for (final kind in [balanced, casual]) ...[
          editsOf(kind),
          inCard(kind, find.text(l10n.apply)),
          inCard(kind, find.byTooltip(l10n.copy)),
        ],
      ];
      for (final place in order) {
        await press(tester, LogicalKeyboardKey.tab);
        expect(isFocused(tester, place), isTrue, reason: '$place');
      }
    });

    testWidgets('stays with the card that it opens and closes', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await press(tester, LogicalKeyboardKey.tab);

      await press(tester, LogicalKeyboardKey.enter);
      expect(test.controller.state.openedIndex, 0);
      expect(isFocused(tester, editsOf(balanced)), isTrue);

      // From the way back it goes to the button that opens them again.
      await press(tester, LogicalKeyboardKey.tab);
      expect(isFocused(tester, find.text(l10n.allStyles)), isTrue);
      await press(tester, LogicalKeyboardKey.enter);
      expect(test.controller.state.openedIndex, isNull);
      expect(isFocused(tester, editsOf(balanced)), isTrue);
    });

    testWidgets('opens a slim card and stays there', (tester) async {
      await pumpRow(tester);
      await run(tester);
      test.controller.openCorrections(0);
      await tester.pumpAndSettle();

      // Back, apply, copy, and the next card.
      for (var i = 0; i < 5; i++) {
        await press(tester, LogicalKeyboardKey.tab);
      }
      await press(tester, LogicalKeyboardKey.enter);

      expect(test.controller.state.openedIndex, 1);
      expect(isFocused(tester, editsOf(casual)), isTrue);
    });
  });

  testWidgets('the button that scrolls stays while a long text opens', (
    tester,
  ) async {
    await pumpRow(tester);
    // A new text has no words with marks, so nothing takes the place of the
    // button.
    test.native.generate = (_) async =>
        '---BALANCED---\n${'quite another text. ' * 160}';
    await run(tester);
    final further = inCard(balanced, find.byTooltip(l10n.scrollFurther));
    expect(further, findsOneWidget);
    double opacity() => tester
        .widgetList<Opacity>(
          find.ancestor(of: further, matching: find.byType(Opacity)),
        )
        .fold(1, (all, widget) => all * widget.opacity);

    await tester.tap(
      inCard(balanced, find.byWidgetPredicate(_isEditsButton)),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(further, findsOneWidget);
      expect(opacity(), 1);
    }
  });

  testWidgets('the button that scrolls comes only when it is needed', (
    tester,
  ) async {
    await pumpRow(tester);
    final source = 'some words here. ' * 160;
    test.native.generate = (text) async =>
        '---BALANCED---\n${text.replaceAll('here', 'there')}\n'
        '---CASUAL---\nshort';
    await run(tester, source);
    final further = find.byTooltip(l10n.scrollFurther);
    await tester.tap(editsOf(casual));
    await tester.pumpAndSettle();
    expect(further, findsNothing);

    await tester.tap(cardOf(balanced));
    await tester.pumpAndSettle();
    expect(further, findsOneWidget);

    final position = tester
        .widget<CorrectedText>(find.byType(CorrectedText))
        .controller!
        .position;
    for (var i = 0; i < 30 && further.evaluate().isNotEmpty; i++) {
      await tester.tap(further);
      await tester.pumpAndSettle();
    }
    expect(further, findsNothing);
    expect(
      position.pixels,
      moreOrLessEquals(position.maxScrollExtent, epsilon: 4),
    );
  });

  group('an applied card', () {
    testWidgets('says so in a button as wide as before', (tester) async {
      await pumpRow(tester);
      await run(tester);
      final button = inCard(casual, find.byType(FilledButton));
      final before = tester.getRect(button);

      await test.controller.apply(1);
      await tester.pumpAndSettle();

      expect(inCard(casual, find.text(l10n.applied)), findsOneWidget);
      expect(inCard(casual, find.text(l10n.apply)), findsNothing);
      expect(inCard(balanced, find.text(l10n.apply)), findsOneWidget);
      expect(tester.getRect(button), before);
    });

    testWidgets('keeps its longest word inside of the smallest button', (
      tester,
    ) async {
      await pumpRow(
        tester,
        window: const Size(980, 600),
        scale: 20 / 14,
        locale: const Locale('de'),
      );
      await run(tester);
      await test.controller.apply(1);
      await tester.pumpAndSettle();

      final button = tester.getRect(inCard(casual, find.byType(FilledButton)));
      final word = tester.getRect(inCard(casual, find.text('Angewendet')));
      final check = tester.getRect(
        find
            .descendant(
              of: inCard(casual, find.byType(FilledButton)),
              matching: find.byType(AppIcon),
            )
            .last,
      );
      expect(word.right, lessThan(button.right - 7));
      expect(check.left, greaterThan(button.left + 7));
      expect(check.right, lessThan(word.left));
    });

    testWidgets('has as much room beside the word as the check has around it', (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        await pumpRow(tester, textDirection: direction);
        await run(tester);
        await test.controller.apply(1);
        await tester.pumpAndSettle();

        final foot = inCard(casual, find.byType(FilledButton));
        final button = tester.getRect(foot);
        final word = tester.getRect(inCard(casual, find.text(l10n.applied)));
        final check = tester.getRect(
          find.descendant(of: foot, matching: find.byType(AppIcon)).last,
        );
        final (before, after) = switch (direction) {
          TextDirection.ltr => (
            check.left - button.left,
            button.right - word.right,
          ),
          TextDirection.rtl => (
            button.right - check.right,
            word.left - button.left,
          ),
        };
        expect(
          after,
          moreOrLessEquals(before + 2, epsilon: 0.01),
          reason: '$direction',
        );
      }
    });

    testWidgets('fades from one word to the other', (tester) async {
      await pumpRow(tester);
      await run(tester);
      double opacityOf(String word) => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: inCard(casual, find.text(word)),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;

      await test.controller.apply(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(opacityOf(l10n.apply), inExclusiveRange(0.2, 0.8));
      expect(opacityOf(l10n.applied), inExclusiveRange(0.2, 0.8));
      await tester.pumpAndSettle();
    });

    testWidgets('can be applied and copied once more', (tester) async {
      await pumpRow(tester);
      await run(tester);
      await test.controller.apply(1);
      await tester.pumpAndSettle();

      await tester.tap(inCard(casual, find.text(l10n.applied)));
      await tester.tap(inCard(casual, find.byTooltip(l10n.copy)));
      await tester.pumpAndSettle();

      expect(applied, [1]);
      expect(copied, [1]);
    });
  });

  testWidgets('the way back gets smaller where it has no room', (tester) async {
    // Narrower than the window can be: Japanese needs that much more room than
    // the font of the tests has for it.
    await pumpRow(tester, window: const Size(680, 600), scale: 20 / 14);
    await run(tester);
    await tester.tap(editsOf(balanced));
    await tester.pumpAndSettle();

    final words = find.text(l10n.allStyles);
    final paragraph = tester.renderObject<RenderParagraph>(words);
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
    );
    final button = tester.getRect(
      find.ancestor(of: words, matching: find.byType(AppTap)).first,
    );
    expect(tester.getRect(words).left, greaterThan(button.left));
    expect(tester.getRect(words).right, lessThan(button.right));
    expect(tester.getSize(words).width, isNot(tester.getRect(words).width));
  });

  group('the small buttons below the name', () {
    /// The coloured part of a button with [words].
    Finder pillOf(Finder words) => find
        .ancestor(of: words, matching: find.byType(AnimatedContainer))
        .first;

    testWidgets('the key in the way back gets pale during a run, and nothing '
        'moves', (tester) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();
      final words = find.text(l10n.allStyles);
      final key = find.text('Esc');
      List<Rect> places() => [
        tester.getRect(pillOf(words)),
        tester.getRect(words),
        tester.getRect(key),
      ];
      double opacityOfKey() => tester
          .widget<FadeTransition>(
            find.ancestor(of: key, matching: find.byType(FadeTransition)).first,
          )
          .opacity
          .value;
      final before = places();
      expect(opacityOfKey(), 1);

      // Escape stops the run first.
      final answer = Completer<String>();
      test.native.generate = (_) => answer.future;
      unawaited(test.run('three'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(opacityOfKey(), inExclusiveRange(0.3, 0.6));
      expect(places(), before);
      answer.complete(markedVariants('three'));
      await tester.pumpAndSettle();
      expect(opacityOfKey(), 1);
      expect(places(), before);
    });

    testWidgets('the key in the way back has the colour of its card', (
      tester,
    ) async {
      Color? colorOf(Decoration? look) => (look! as BoxDecoration).color;
      Color? fillAround(Finder words) => colorOf(
        tester
            .widget<Container>(
              find.ancestor(of: words, matching: find.byType(Container)).first,
            )
            .decoration,
      );
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));

      Color? lastCard;
      for (final apply in [() async {}, () => test.controller.apply(0)]) {
        await apply();
        await tester.pumpAndSettle();
        final card = colorOf(
          tester
              .widget<DecoratedBox>(
                inCard(balanced, find.byType(DecoratedBox)).first,
              )
              .decoration,
        );
        expect(card, isNot(lastCard));
        expect(fillAround(find.text('Esc')), card);
        expect(fillAround(find.text(l10n.allStyles)), isNot(card));
        lastCard = card;
      }
    });

    double baselineOf(WidgetTester tester, Finder text) {
      final words = tester.renderObject<RenderParagraph>(text);
      const letters = TextBaseline.alphabetic;
      final baseline = words.getDryBaseline(words.constraints, letters)!;
      return words.localToGlobal(Offset(0, baseline)).dy;
    }

    testWidgets('are as high as the key beside them, on one line', (
      tester,
    ) async {
      for (final menuFontSize in [12, 14, 20]) {
        await pumpRow(tester, scale: menuFontSize / 14);
        await run(tester);
        await tester.tap(editsOf(balanced));
        await tester.pumpAndSettle();

        final words = editsOf(balanced);
        final key = tester.getRect(inCard(balanced, find.byType(AppKeyCaps)));
        final button = tester.getRect(pillOf(words));
        final reason = 'with a menu font of $menuFontSize';
        expect(key.top, moreOrLessEquals(button.top), reason: reason);
        expect(key.bottom, moreOrLessEquals(button.bottom), reason: reason);
        for (final text in [
          inCard(balanced, find.text('⌥1')),
          find.text(l10n.allStyles),
          find.text('Esc'),
        ]) {
          expect(
            baselineOf(tester, text),
            moreOrLessEquals(baselineOf(tester, words)),
            reason: '$text $reason',
          );
        }
      }
    });

    testWidgets('have a focus ring that keeps clear of the key and the name', (
      tester,
    ) async {
      InputModality.ensureListening();
      await pumpRow(tester);
      await run(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
      await tester.pumpAndSettle();

      final button = find
          .ancestor(of: editsOf(balanced), matching: find.byType(AppTap))
          .first;
      late Rect ring;
      expect(
        tester.renderObject(button),
        paints..something((method, arguments) {
          if (arguments case [
            final RRect line,
            final Paint paint,
          ] when paint.style == PaintingStyle.stroke) {
            ring = line.outerRect
                .inflate(paint.strokeWidth / 2)
                .shift(tester.getTopLeft(button));
            return true;
          }
          return false;
        }),
      );
      final key = tester.getRect(inCard(balanced, find.byType(AppKeyCaps)));
      final name = inCard(
        balanced,
        find.text(l10n.correctionVariantLabel(balanced)),
      );
      expect(ring.left - key.right, greaterThan(2.9));
      expect(ring.top - baselineOf(tester, name), greaterThan(2.9));
    });

    testWidgets('get smaller while they are pressed, as other buttons do', (
      tester,
    ) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();

      for (final words in [
        inCard(balanced, find.text(l10n.apply)),
        editsOf(balanced),
        find.text(l10n.allStyles),
      ]) {
        final before = tester.getRect(words);
        final press = await tester.startGesture(before.center);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(words).width,
          moreOrLessEquals(0.96 * before.width, epsilon: 0.1),
          reason: '$words',
        );

        await press.cancel();
        await tester.pumpAndSettle();
        expect(tester.getRect(words), before);
      }
    });

    testWidgets('get smaller evenly while another card opens, and hold their '
        'arrow', (tester) async {
      await pumpRow(tester);
      await run(tester);
      double widthOf(Finder what) => tester.getSize(what).width;
      final pill = pillOf(editsOf(casual));
      final words = widthOf(editsOf(casual));
      var last = widthOf(pill);

      await tester.tap(editsOf(balanced));
      await tester.pump();
      expect(widthOf(pill), last);
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = widthOf(pill);
        expect(last - now, inInclusiveRange(0, 5));
        last = now;
      }
      expect(last, words);
    });

    testWidgets('the words of a slim card stand as near to the key as a '
        'button', (tester) async {
      await pumpRow(tester);
      await run(tester);
      await tester.tap(editsOf(balanced));
      await tester.pumpAndSettle();

      double endOfKey(CorrectionVariantKind kind) =>
          tester.getRect(inCard(kind, find.byType(AppKeyCaps))).right;
      final gap =
          tester.getRect(pillOf(editsOf(balanced))).left - endOfKey(balanced);
      for (final kind in [casual, formal, concise]) {
        expect(
          tester.getRect(editsOf(kind)).left - endOfKey(kind),
          moreOrLessEquals(gap),
        );
      }
    });
  });

  for (final language in ['ru', 'fr']) {
    testWidgets('the words below a name have one size in $language', (
      tester,
    ) async {
      await pumpRow(tester, locale: Locale(language));
      // Hardly a word is kept: «New text» stands there instead of a number.
      await run(tester, 'x');
      double heightOf(CorrectionVariantKind kind) =>
          tester.getRect(inCard(kind, find.byType(AppKeyCaps))).height;
      final before = heightOf(balanced);

      test.controller.openCorrections(0);
      await tester.pumpAndSettle();

      for (final kind in CorrectionVariantKind.values) {
        expect(heightOf(kind), moreOrLessEquals(before), reason: '$kind');
      }
    });
  }

  testWidgets('the default style is marked, also after another is applied', (
    tester,
  ) async {
    await pumpRow(tester);
    await run(tester);
    final tag = find.text(l10n.variantDefaultTag);
    expect(inCard(balanced, tag), findsOneWidget);
    expect(tag, findsOneWidget);

    await test.controller.apply(0);
    await tester.pumpAndSettle();

    expect(inCard(balanced, tag), findsOneWidget);
  });

  group('for a screen reader', () {
    testWidgets('a slim card is one button', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRow(tester);
      await run(tester);
      test.controller.openCorrections(0);
      await tester.pumpAndSettle();

      expect(
        find.semantics.byLabel(
          l10n.showEditsOf(l10n.correctionVariantLabel(casual)),
        ),
        findsOne,
      );
      expect(find.semantics.byLabel('one two casual'), findsNothing);
      expect(find.semantics.byLabel(l10n.apply), findsOne);
      handle.dispose();
    });

    testWidgets('the button says whether the corrections are open', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpRow(tester);
      await run(tester);
      Matcher isExpanded({required bool isOpen}) => containsSemantics(
        isButton: true,
        hasExpandedState: true,
        isExpanded: isOpen,
      );

      expect(
        tester.getSemantics(editsOf(balanced)),
        isExpanded(isOpen: false),
      );
      test.controller.openCorrections(0);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(editsOf(balanced)), isExpanded(isOpen: true));
      handle.dispose();
    });
  });

  group('no part is wider than its place', () {
    for (final (name, window, scale, editorFontSize) in [
      ('in a small window', const Size(800, 600), 1.0, 16.0),
      ('with large letters', const Size(980, 600), 20 / 14, 22.0),
      ('with small letters', const Size(1600, 1000), 12 / 14, 12.0),
    ]) {
      testWidgets(name, (tester) async {
        await pumpRow(
          tester,
          window: window,
          scale: scale,
          editorFontSize: editorFontSize,
        );
        final answer = Completer<String>();
        test.native.generate = (_) => answer.future;
        unawaited(test.run('one two three'));
        await tester.pump(const Duration(milliseconds: 400));
        answer.complete(markedVariants('one 2 three'));
        await tester.pumpAndSettle();
        await test.controller.apply(1);
        await tester.pumpAndSettle();
        for (final kind in CorrectionVariantKind.values) {
          test.controller.openCorrections(kind.index);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 60));
          }
          await tester.pumpAndSettle();
          final card = tester.getRect(cardOf(kind));
          expect(
            tester.widget<VariantCard>(cardOf(kind)).mode,
            VariantCardMode.open,
          );
          for (final part in [
            editsOf(kind),
            find.text(l10n.allStyles),
            inCard(kind, find.byType(FilledButton)),
            inCard(kind, find.byTooltip(l10n.copy)),
          ]) {
            expect(card.deflate(17).contains(tester.getCenter(part)), isTrue);
          }
        }
      });
    }
  });
}

/// Whether [widget] opens the corrections, in any language.
bool _isEditsButton(Widget widget) =>
    widget is Semantics && widget.properties.expanded == false;
