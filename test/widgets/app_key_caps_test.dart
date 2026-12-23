import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double menuFontSize = 14,
    double width = 600,
    TextDirection textDirection = TextDirection.ltr,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: menuFontSize),
      home: Directionality(
        textDirection: textDirection,
        child: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Finder capOf(String key) =>
      find.ancestor(of: find.text(key), matching: find.byType(Container)).first;

  Color? fillOf(WidgetTester tester, String key) =>
      (tester.widget<Container>(capOf(key)).decoration! as BoxDecoration).color;

  test('a shortcut in one word has a cap for every key', () {
    expect(AppKeyCaps.keysOf('⌘⇧J'), ['⌘', '⇧', 'J']);
    expect(AppKeyCaps.keysOf('⌃⌥⌘Space'), ['⌃', '⌥', '⌘', 'Space']);
    expect(AppKeyCaps.keysOf('⌘↵'), ['⌘', '↵']);
    expect(AppKeyCaps.keysOf('Esc'), ['Esc']);
    expect(AppKeyCaps.keysOf('⌘'), ['⌘']);
    expect(AppKeyCaps.keysOf(''), isEmpty);
  });

  group('AppKeyCaps', () {
    testWidgets('screen readers hear the keys as one word', (tester) async {
      await pump(tester, const AppKeyCaps(keys: ['⌘', '⇧', 'J']));

      expect(find.text('⌘'), findsOneWidget);
      expect(find.text('⇧'), findsOneWidget);
      expect(find.text('J'), findsOneWidget);
      expect(tester.getSemantics(find.byType(AppKeyCaps)).label, '⌘⇧J');
      expect(find.bySemanticsLabel('J'), findsNothing);
    });

    testWidgets('caps are grey, or have the colours of a style', (
      tester,
    ) async {
      const palette = AppPalette.light;
      await pump(tester, const AppKeyCaps(keys: ['J']));
      expect(fillOf(tester, 'J'), palette.mute);
      expect(tester.widget<Text>(find.text('J')).style!.color, palette.ink);

      await pump(
        tester,
        AppKeyCaps(
          keys: const ['⌥1'],
          color: palette.blue.field,
          ink: palette.blue.ink,
        ),
      );
      expect(fillOf(tester, '⌥1'), palette.blue.field);
      expect(
        tester.widget<Text>(find.text('⌥1')).style!.color,
        palette.blue.ink,
      );
    });

    testWidgets('caps of one shortcut are equally high in every size', (
      tester,
    ) async {
      for (final size in AppKeyCapSize.values) {
        await pump(
          tester,
          AppKeyCaps(keys: const ['⌘', '⇧', 'J', '↵'], size: size),
        );
        final height = tester.getSize(capOf('J')).height;

        for (final key in ['⌘', '⇧', '↵']) {
          expect(tester.getSize(capOf(key)).height, height, reason: size.name);
        }
      }
    });

    testWidgets('signs that the font draws high go down to the others', (
      tester,
    ) async {
      for (final size in AppKeyCapSize.values) {
        await pump(
          tester,
          AppKeyCaps(keys: const ['⌘', '⌃', 'J', '↵'], size: size),
        );
        double topOf(String key) => tester.getTopLeft(find.text(key)).dy;

        expect(topOf('⌘'), topOf('J'), reason: size.name);
        for (final key in ['⌃', '↵']) {
          expect(topOf(key), greaterThan(topOf('J') + 0.8), reason: size.name);
        }
      }
    });

    testWidgets('the value of a setting has big caps', (tester) async {
      await pump(tester, const AppKeyCaps(keys: ['⌘', 'J']));
      final usual = tester.getSize(capOf('J'));
      expect(usual.width, 20);

      await pump(tester, const AppKeyCaps(keys: ['⌘', 'J'], isBig: true));
      final big = tester.getSize(capOf('J'));
      expect(big, const Size(46, 46));
      expect(tester.getSize(capOf('⌘')), big);
      expect(
        tester.getTopLeft(capOf('J')).dx - tester.getTopRight(capOf('⌘')).dx,
        6,
      );
    });

    testWidgets('caps grow with the font of the menus', (tester) async {
      await pump(
        tester,
        const AppKeyCaps(keys: ['J'], isBig: true),
        menuFontSize: 20,
      );

      expect(tester.getSize(capOf('J')).width, closeTo(46 * 20 / 14, 0.1));
    });

    testWidgets('a long key does not press its letters', (tester) async {
      await pump(tester, const AppKeyCaps(keys: ['⌘', 'Backspace']));

      expect(
        tester.getSize(capOf('Backspace')).width,
        tester.getSize(find.text('Backspace')).width + 10,
      );
    });
  });

  group('AppKeySentence', () {
    const parts = [
      AppKeySentencePart.words('Select text and press'),
      AppKeySentencePart.keys(['⌘', '⇧', 'J']),
      AppKeySentencePart.words(', then'),
      AppKeySentencePart.keys(['⌘', '⇧', 'L']),
      AppKeySentencePart.words('to add more to it'),
    ];

    /// The words between the caps.
    RenderParagraph wordsOf(WidgetTester tester) =>
        tester.renderObject<RenderParagraph>(
          find
              .descendant(
                of: find.byType(AppKeySentence),
                matching: find.bySubtype<RichText>(),
              )
              .first,
        );

    Rect boxOf(WidgetTester tester, String letter) {
      final words = wordsOf(tester);
      final at = words.text.toPlainText().indexOf(letter);
      final box = words
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + 1),
          )
          .first
          .toRect();
      return box.shift(words.localToGlobal(Offset.zero));
    }

    testWidgets('screen readers hear one sentence', (tester) async {
      await pump(tester, const AppKeySentence(parts: parts));

      expect(
        tester.getSemantics(find.byType(AppKeySentence)).label,
        'Select text and press ⌘⇧J, then ⌘⇧L to add more to it',
      );
    });

    testWidgets('a comma stays with the caps before it', (tester) async {
      final linesSeen = <int>{};
      for (var width = 150.0; width < 520; width += 3) {
        await pump(tester, const AppKeySentence(parts: parts), width: width);
        final cap = tester.getRect(capOf('J'));
        final comma = tester.getRect(find.text(','));
        expect(comma.left, cap.right, reason: 'in $width');
        expect(comma.right, lessThanOrEqualTo(width));
        expect(cap.center.dy, inInclusiveRange(comma.top, comma.bottom));
        linesSeen.add((wordsOf(tester).size.height / 19).round());
      }
      expect(linesSeen.length, greaterThan(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('words on both sides keep a space to the caps', (
      tester,
    ) async {
      await pump(tester, const AppKeySentence(parts: parts));

      final firstCap = tester.getRect(capOf('⌘').first);
      expect(firstCap.left - boxOf(tester, 'Select').left, greaterThan(130));
      expect(
        wordsOf(tester).text.toPlainText(),
        'Select text and press \uFFFC then \uFFFC to add more to it',
      );
    });

    testWidgets('a full stop can end the sentence behind the keys', (
      tester,
    ) async {
      await pump(
        tester,
        const AppKeySentence(
          parts: [
            AppKeySentencePart.words('To stop, press'),
            AppKeySentencePart.keys(['Esc']),
            AppKeySentencePart.words('.'),
          ],
        ),
      );

      expect(find.text('.'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(AppKeySentence)).label,
        'To stop, press Esc.',
      );
    });

    testWidgets('words, caps, and commas stand on one line', (tester) async {
      double baselineOf(RenderBox text) =>
          text.localToGlobal(Offset.zero).dy +
          text.getDryBaseline(text.constraints, TextBaseline.alphabetic)!;

      for (final size in AppKeyCapSize.values) {
        await pump(tester, AppKeySentence(parts: parts, capSize: size));

        final line = baselineOf(wordsOf(tester));
        for (final text in [',', '⌘', '⇧', 'J']) {
          expect(
            baselineOf(tester.renderObject(find.text(text).first)),
            closeTo(line, 1),
            reason: '«$text» in the size of a ${size.name}',
          );
        }
      }
    });

    testWidgets('caps can stand in the middle of large words', (tester) async {
      double baselineOf(RenderBox text) =>
          text.localToGlobal(Offset.zero).dy +
          text.getDryBaseline(text.constraints, TextBaseline.alphabetic)!;

      for (final size in AppKeyCapSize.values) {
        await pump(
          tester,
          AppKeySentence(
            parts: parts,
            style: const TextStyle(fontSize: 20),
            capSize: size,
            centersCaps: true,
          ),
          width: 1200,
        );

        final line = baselineOf(wordsOf(tester));
        expect(
          baselineOf(tester.renderObject(find.text(',').first)),
          closeTo(line, 1),
          reason: 'a comma belongs to the words',
        );
        final letter = find.text('J');
        final small = tester.widget<Text>(letter).style!.fontSize!;
        expect(
          baselineOf(tester.renderObject(letter)) - 0.35 * small,
          closeTo(line - 0.35 * 20, 0.6),
          reason: 'the middle of the capitals in the size of a ${size.name}',
        );
      }
    });

    testWidgets('keys can come first', (tester) async {
      await pump(
        tester,
        const AppKeySentence(
          parts: [
            AppKeySentencePart.keys(['Esc']),
            AppKeySentencePart.words('stops it'),
          ],
        ),
      );

      expect(
        tester.getSemantics(find.byType(AppKeySentence)).label,
        'Esc stops it',
      );
      expect(tester.getTopLeft(capOf('Esc')).dx, 0);
    });

    testWidgets('a name stands out from the words around it', (tester) async {
      const palette = AppPalette.light;
      await pump(
        tester,
        AppKeySentence(
          parts: const [
            AppKeySentencePart.name('Fix selected text'),
            AppKeySentencePart.words(', now'),
            AppKeySentencePart.keys(['⌘', 'J']),
          ],
          style: TextStyle(color: palette.dim),
        ),
      );

      final looks = <String, TextStyle>{};
      wordsOf(tester).text.visitChildren((span) {
        if (span case TextSpan(:final text?, :final style)) {
          looks[text] = wordsOf(tester).text.style!.merge(style);
        }
        return true;
      });
      expect(looks['Fix selected text']!.color, palette.ink);
      expect(looks['Fix selected text']!.fontWeight, FontWeight.w500);
      expect(looks[', now']!.color, palette.dim);
      expect(looks[', now']!.fontWeight, isNot(FontWeight.w500));
      expect(
        tester.getSemantics(find.byType(AppKeySentence)).label,
        'Fix selected text, now ⌘J',
      );
    });

    testWidgets('reads from right to left', (tester) async {
      await pump(
        tester,
        const AppKeySentence(
          parts: [
            AppKeySentencePart.words('حدد النص واضغط'),
            AppKeySentencePart.keys(['⌘', '⇧', 'J']),
            AppKeySentencePart.words('، لاستبداله.'),
          ],
        ),
        textDirection: TextDirection.rtl,
      );

      final sentence = tester.getRect(find.byType(AppKeySentence));
      final comma = tester.getRect(find.text('،'));
      expect(sentence.right, 600);
      expect(boxOf(tester, 'ح').right, closeTo(600, 1));
      expect(
        tester.getCenter(capOf('⌘')).dx,
        lessThan(tester.getCenter(capOf('J')).dx),
        reason: 'shortcuts are written like this in every language',
      );
      expect(comma.right, tester.getRect(capOf('⌘')).left);
      expect(
        tester.getSemantics(find.byType(AppKeySentence)).label,
        'حدد النص واضغط ⌘⇧J، لاستبداله.',
      );
    });

    testWidgets('names the keys in the order of a right-to-left sentence', (
      tester,
    ) async {
      const sentence = AppKeySentence(
        parts: [
          AppKeySentencePart.words('المفاتيح من'),
          AppKeySentencePart.keys(['1']),
          AppKeySentencePart.words('إلى'),
          AppKeySentencePart.keys(['Esc']),
          AppKeySentencePart.words('تغيّر الأسلوب'),
        ],
      );

      for (var width = 100.0; width <= 600; width += 20) {
        await pump(
          tester,
          sentence,
          width: width,
          textDirection: TextDirection.rtl,
        );

        final first = tester.getRect(capOf('1'));
        final second = tester.getRect(capOf('Esc'));
        final isSameLine = second.top < first.bottom;
        expect(
          isSameLine ? first.left >= second.right : first.top < second.top,
          isTrue,
          reason: 'in $width px, 1 is at $first and Esc at $second',
        );
        expect(boxOf(tester, 'م').right, greaterThan(first.left));
      }
    });

    testWidgets('no caps lie on the words of a right-to-left sentence', (
      tester,
    ) async {
      const sentence = AppKeySentence(
        parts: [
          AppKeySentencePart.words('حدد النص واضغط'),
          AppKeySentencePart.keys(['⌃', '⌥', '⇧', '⌘', 'J']),
          AppKeySentencePart.words('لاستبدال السياق أو'),
          AppKeySentencePart.keys(['L']),
          AppKeySentencePart.words('للإضافة إليه ثم'),
          AppKeySentencePart.keys(['⌘', 'Esc']),
        ],
      );

      for (var width = 150.0; width <= 990; width += 20) {
        await pump(
          tester,
          sentence,
          width: width,
          textDirection: TextDirection.rtl,
        );
        final words = wordsOf(tester);
        final text = words.text.toPlainText();
        final places = [
          for (final word in RegExp(r'[^\uFFFC\s]+').allMatches(text))
            for (final box in words.getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            ))
              box.toRect().shift(words.localToGlobal(Offset.zero)),
        ];

        for (final caps in find.byType(AppKeyCaps).evaluate()) {
          final box = caps.renderObject! as RenderBox;
          final place = box.localToGlobal(Offset.zero) & box.size;
          expect(
            places.where(place.deflate(0.5).overlaps),
            isEmpty,
            reason: '${(caps.widget as AppKeyCaps).keys} in $width px',
          );
        }
      }
    });

    testWidgets('a key with its modifier reads from left to right', (
      tester,
    ) async {
      await pump(
        tester,
        const AppKeyCaps(keys: ['⌥1']),
        textDirection: TextDirection.rtl,
      );

      final letters = tester.renderObject<RenderParagraph>(find.text('⌥1'));
      double leftOf(int at) => letters
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + 1),
          )
          .single
          .left;
      expect(leftOf(0), lessThan(leftOf(1)));
    });

    testWidgets('has the style and the caps of the place it stands in', (
      tester,
    ) async {
      const palette = AppPalette.light;
      await pump(
        tester,
        AppKeySentence(
          parts: parts,
          style: TextStyle(color: palette.dim, fontSize: 12),
          capColor: palette.page,
          capSize: AppKeyCapSize.note,
        ),
      );

      expect(fillOf(tester, 'J'), palette.page);
      expect(tester.widget<Text>(find.text('J')).style!.fontSize, 11);
      expect(wordsOf(tester).text.style!.color, palette.dim);
      expect(wordsOf(tester).text.style!.fontSize, 12);
    });

    testWidgets('caps in a large title follow the size of its letters', (
      tester,
    ) async {
      for (final (letters, cap) in const [
        (36.0, Size(40.2, 37.9)),
        (33.3, Size(37.2, 35.1)),
      ]) {
        await pump(
          tester,
          AppKeySentence(
            parts: parts,
            style: TextStyle(fontSize: letters),
            capSize: AppKeyCapSize.title,
          ),
        );

        final size = tester.getSize(capOf('J').first);
        expect(size.width, closeTo(cap.width, 0.6), reason: '$letters px');
        expect(size.height, closeTo(cap.height, 0.6), reason: '$letters px');
      }
    });

    testWidgets('lines of a balanced sentence are about equally long', (
      tester,
    ) async {
      await pump(tester, const AppKeySentence(parts: parts), width: 380);
      final usual = wordsOf(tester).size;

      await pump(
        tester,
        const AppKeySentence(
          parts: parts,
          textAlign: TextAlign.center,
          isBalanced: true,
        ),
        width: 380,
      );
      final even = tester.getRect(
        find
            .descendant(
              of: find.byType(AppKeySentence),
              matching: find.byType(RichText),
            )
            .first,
      );

      expect(even.height, usual.height);
      expect(even.width, lessThan(usual.width - 60));
      expect(even.center.dx, closeTo(usual.width / 2, 20));
    });
  });
}
