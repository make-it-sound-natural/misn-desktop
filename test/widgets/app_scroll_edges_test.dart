import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';

const _window = Size(200, 200);

/// How much is left of a black content at the edges and in the middle: 1 where
/// nothing fades.
typedef _Ink = ({double above, double middle, double below});

void main() {
  final picture = GlobalKey();

  Future<void> pumpEdges(WidgetTester tester, Widget edges) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(menuFontSize: 14),
          home: Center(
            child: RepaintBoundary(
              key: picture,
              child: SizedBox.fromSize(size: _window, child: edges),
            ),
          ),
        ),
      );

  Widget list(double height, [ScrollController? controller]) =>
      SingleChildScrollView(
        controller: controller,
        child: Container(height: height, color: Colors.black),
      );

  Future<_Ink> inkOf(WidgetTester tester) async {
    await tester.pumpAndSettle();
    final boundary =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return data!;
    });
    double at(int y) {
      final pixel = (y * _window.width.toInt() + 100) * 4;
      return bytes!.getUint8(pixel + 3) / 255;
    }

    return (above: at(0), middle: at(100), below: at(199));
  }

  bool hasLayer(WidgetTester tester) =>
      tester.layers.any((layer) => layer is ShaderMaskLayer);

  const none = (above: 1.0, middle: 1.0, below: 1.0);

  testWidgets('fades the edges that hide something', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpEdges(tester, AppScrollEdges(child: list(600, scroll)));

    var ink = await inkOf(tester);
    expect(ink.above, 1);
    expect(ink.middle, 1);
    expect(ink.below, lessThan(0.1));

    scroll.jumpTo(200);
    ink = await inkOf(tester);
    expect(ink.above, lessThan(0.1));
    expect(ink.middle, 1);
    expect(ink.below, lessThan(0.1));

    scroll.jumpTo(400);
    ink = await inkOf(tester);
    expect(ink.above, lessThan(0.1));
    expect(ink.below, 1);
  });

  testWidgets('costs nothing when everything is visible', (tester) async {
    await pumpEdges(tester, AppScrollEdges(child: list(150)));
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);

    // A few points that hang over do not count.
    await pumpEdges(tester, AppScrollEdges(child: list(204)));
    expect(await inkOf(tester), none);
    expect(hasLayer(tester), isFalse);
  });

  testWidgets('notices when the content changes', (tester) async {
    await pumpEdges(tester, AppScrollEdges(child: list(150)));
    await pumpEdges(tester, AppScrollEdges(child: list(600)));
    expect((await inkOf(tester)).below, lessThan(0.1));

    await pumpEdges(tester, AppScrollEdges(child: list(150)));
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);
  });

  testWidgets('notices when the scrollable is gone', (tester) async {
    await pumpEdges(tester, AppScrollEdges(child: list(600)));
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isTrue);

    await pumpEdges(
      tester,
      AppScrollEdges(child: Container(color: Colors.black)),
    );
    expect(await inkOf(tester), none);
  });

  testWidgets('says when there is more below, and when there is not', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final news = <bool>[];
    await pumpEdges(
      tester,
      AppScrollEdges(onMoreBelow: news.add, child: list(600, scroll)),
    );
    await tester.pumpAndSettle();
    expect(news, [true]);

    scroll.jumpTo(100);
    await tester.pumpAndSettle();
    expect(news, [true]);

    scroll.jumpTo(400);
    await tester.pumpAndSettle();
    expect(news, [true, false]);
  });

  testWidgets('can leave the lower edge as it is', (tester) async {
    await pumpEdges(
      tester,
      AppScrollEdges(isBelowFaded: false, child: list(600)),
    );

    expect(await inkOf(tester), none);
  });

  testWidgets('never fades the line that somebody types', (tester) async {
    final text = TextEditingController(text: 'words\n' * 40)
      ..selection = const TextSelection.collapsed(offset: 0);
    final focus = FocusNode();
    addTearDown(text.dispose);
    addTearDown(focus.dispose);
    await pumpEdges(
      tester,
      Material(
        child: AppScrollEdges(
          child: TextField(
            controller: text,
            focusNode: focus,
            maxLines: null,
            expands: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isTrue);

    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);

    focus.unfocus();
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isTrue);
  });

  testWidgets('does not mind what scrolls further inside', (tester) async {
    final inner = ScrollController();
    addTearDown(inner.dispose);
    Future<void> pumpNested(double height) => pumpEdges(
      tester,
      AppScrollEdges(
        child: SingleChildScrollView(
          child: SizedBox(height: 100, child: list(height, inner)),
        ),
      ),
    );
    await pumpNested(600);
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);

    await pumpNested(700);
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);

    inner.jumpTo(100);
    await tester.pumpAndSettle();
    expect(hasLayer(tester), isFalse);
  });

  testWidgets('does not mind what scrolls sideways', (tester) async {
    await pumpEdges(
      tester,
      AppScrollEdges(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(width: 900, color: Colors.black),
        ),
      ),
    );

    expect(await inkOf(tester), none);
  });

  testWidgets('draws hairlines, for which there is always room', (
    tester,
  ) async {
    final line = AppPalette.light.line;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Border border() {
      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(AppScrollEdges),
              matching: find.byType(Container),
            )
            .first,
      );
      return (box.decoration! as BoxDecoration).border! as Border;
    }

    await pumpEdges(
      tester,
      AppScrollEdges(showsLines: true, child: list(600, scroll)),
    );
    await tester.pumpAndSettle();
    final place = tester.getRect(find.byType(SingleChildScrollView));
    expect(border().top.color.a, 0);
    expect(border().bottom.color, line);

    scroll.jumpTo(400);
    await tester.pumpAndSettle();
    expect(border().top.color, line);
    expect(border().bottom.color.a, 0);
    expect(tester.getRect(find.byType(SingleChildScrollView)), place);
    expect(hasLayer(tester), isFalse);
  });
}
