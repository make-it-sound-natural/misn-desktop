import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_model_row.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

import '../../../widgets/control_harness.dart';

void main() {
  /// Shows a row and says what its buttons ask for.
  Future<List<String>> pumpRow(
    WidgetTester tester, {
    String slug = 'llama-4',
    ModelOrigin origin = ModelOrigin.custom,
    bool isHidden = false,
    bool isSelected = false,
    double? averageSeconds,
    double width = 720,
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
  }) async {
    final asked = <String>[];
    await pumpControl(
      tester,
      SizedBox(
        width: width,
        child: ProviderModelRow(
          model: LlmModelEntry(
            provider: 'gateway',
            slug: slug,
            origin: origin,
            isHidden: isHidden,
          ),
          isSelected: isSelected,
          averageSeconds: averageSeconds,
          onEdit: () => asked.add('edit'),
          onDelete: () => asked.add('delete'),
          onToggle: () => asked.add('toggle'),
        ),
      ),
      menuFontSize: menuFontSize,
      locale: locale,
    );
    return asked;
  }

  /// The words of the row, without the marks that part them.
  String wordsOf(WidgetTester tester) => tester
      .widget<RichText>(
        find
            .descendant(
              of: find.byType(ProviderModelRow),
              matching: find.byType(RichText),
            )
            .first,
      )
      .text
      .toPlainText()
      .replaceAll(RegExp('[\u2068\u2069]'), '')
      .replaceAll('\u00A0', ' ');

  Color? colorOf(WidgetTester tester, String words) {
    Color? color;
    final line = tester.widget<RichText>(
      find.textContaining(words, findRichText: true).first,
    );
    line.text.visitChildren((span) {
      if (span is TextSpan && (span.text ?? '').contains(words)) {
        color = span.style?.color;
      }
      return color == null;
    });
    return color;
  }

  testWidgets('says in one line what there is to know', (tester) async {
    await pumpRow(tester, isSelected: true, averageSeconds: 2.44);
    expect(wordsOf(tester), 'llama-4 selected · 2.4s avg · custom');
    expect(find.byWidgetPredicate(_isCheck), findsOneWidget);

    await pumpRow(tester, origin: ModelOrigin.discovered, isHidden: true);
    expect(wordsOf(tester), 'llama-4 hidden · from provider');
    expect(find.byWidgetPredicate(_isCheck), findsNothing);

    await pumpRow(tester, origin: ModelOrigin.bundled);
    expect(wordsOf(tester), 'llama-4');
  });

  testWidgets('is pale while the model is hidden', (tester) async {
    await pumpRow(tester);
    expect(colorOf(tester, 'llama-4'), AppPalette.light.ink);

    await pumpRow(tester, isHidden: true);
    expect(colorOf(tester, 'llama-4'), AppPalette.light.dim);
  });

  testWidgets('lets the user change only an own model', (tester) async {
    final asked = await pumpRow(tester);
    for (final name in ['Edit Model', 'Delete Model', 'Hide model']) {
      await tester.tap(find.byTooltip(name));
    }
    expect(asked, ['edit', 'delete', 'toggle']);

    for (final origin in [ModelOrigin.bundled, ModelOrigin.discovered]) {
      await pumpRow(tester, origin: origin, isHidden: true);
      expect(find.byType(IconButton), findsOneWidget);
      expect(find.byTooltip('Show model'), findsOneWidget);
    }
  });

  testWidgets('ends with an icon in line with the page', (tester) async {
    for (final (menuFontSize, room) in [(14.0, 10), (20.0, 13)]) {
      for (final language in ['en', 'ar']) {
        await pumpRow(
          tester,
          menuFontSize: menuFontSize,
          locale: Locale(language),
        );
        // The letters grow slowly.
        await tester.pumpAndSettle();
        final row = tester.getRect(find.byType(ProviderModelRow));
        final button = tester.getRect(find.byType(IconButton).last);

        expect(
          language == 'en' ? button.right - row.right : row.left - button.left,
          room,
          reason: 'only the room around the icon stands over',
        );
      }
    }
  });

  testWidgets('has room for a very long name', (tester) async {
    const slug =
        'accounts/platform-team/deployments/llama-4-maverick-instruct-turbo'
        '-fp8-long-context-experimental-2026-12-23';
    for (final fontSize in [12.0, 20.0]) {
      for (final language in ['de', 'ar']) {
        await pumpRow(
          tester,
          slug: slug,
          isSelected: true,
          averageSeconds: 12.3,
          width: 300,
          menuFontSize: fontSize,
          locale: Locale(language),
        );

        expect(tester.takeException(), isNull);
        final row = tester.getRect(find.byType(ProviderModelRow));
        expect(row.height, greaterThan(80), reason: 'nothing is cut');
      }
    }
  });

  testWidgets('no line begins with a dot', (tester) async {
    for (var width = 240.0; width < 440; width += 20) {
      await pumpRow(
        tester,
        isSelected: true,
        averageSeconds: 2.4,
        width: width,
      );

      final words = tester.renderObject<RenderParagraph>(
        find.textContaining('selected', findRichText: true),
      );
      for (final dot in '·'.allMatches(words.text.toPlainText())) {
        final place = words
            .getBoxesForSelection(
              TextSelection(baseOffset: dot.start, extentOffset: dot.end),
            )
            .single;
        expect(place.left, greaterThan(0), reason: '$width');
      }
    }
  });

  testWidgets('names of several lines stay apart', (tester) async {
    await pumpRow(tester, slug: 'accounts/models/llama-4' * 3, width: 400);

    final words = find.textContaining('accounts', findRichText: true);
    final row = tester.getSize(find.byType(ProviderModelRow)).height;
    expect(tester.getSize(words).height, greaterThan(30));
    expect(row - tester.getSize(words).height, 8);

    await pumpRow(tester);
    expect(tester.getSize(find.byType(ProviderModelRow)).height, 40);
  });
}

bool _isCheck(Widget widget) =>
    widget is AppIcon && widget.icon == AppIcons.check;
