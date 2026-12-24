import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_wave_slider.dart';

void main() {
  setUp(InputModality.ensureListening);

  testWidgets('shows the value and a sample of it', (tester) async {
    await tester.pumpWidget(const _Slider(value: 14));

    expect(find.text('14 px'), findsOneWidget);
    expect(find.text('Sample 14'), findsOneWidget);
  });

  testWidgets('ends with the sample, whatever its size is', (tester) async {
    for (final menuFontSize in [12.0, 14.0, 20.0]) {
      await tester.pumpWidget(_Slider(value: 14, menuFontSize: menuFontSize));
      await tester.pumpAndSettle();

      final slider = tester.getRect(find.byType(AppWaveSlider));
      final sample = tester.getRect(find.text('Sample 14'));
      expect(sample.bottom, slider.bottom, reason: '$menuFontSize');
      expect(sample.left, slider.left, reason: '$menuFontSize');
    }
  });

  testWidgets('goes to the nearest whole step when it is pressed', (
    tester,
  ) async {
    await tester.pumpWidget(const _Slider(value: 14));

    await tester.tapAt(_placeOf(tester, 17.4));
    await tester.pumpAndSettle();
    expect(_told(tester), [17]);

    await tester.tapAt(_placeOf(tester, 18.6));
    await tester.pumpAndSettle();
    expect(_told(tester), [17, 19]);
    expect(find.text('19 px'), findsOneWidget);
  });

  testWidgets('tells every step while it is dragged', (tester) async {
    await tester.pumpWidget(const _Slider(value: 14));

    final mouse = await _press(tester, 14);
    expect(_told(tester), isEmpty);

    await mouse.moveTo(_placeOf(tester, 15.1));
    await mouse.moveTo(_placeOf(tester, 16.2));
    await tester.pump();
    expect(_told(tester), [15, 16]);
    expect(find.text('Sample 16'), findsOneWidget);

    // Beyond the end, and beside the track.
    await mouse.moveTo(_placeOf(tester, 27) + const Offset(0, 90));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(_told(tester), [15, 16, 20]);
  });

  testWidgets('does not move when the thumb is taken at its edge', (
    tester,
  ) async {
    await tester.pumpWidget(const _Slider(value: 14));

    final mouse = await tester.startGesture(
      _placeOf(tester, 14) + const Offset(13, 5),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(15, 0));
    expect(_told(tester), isEmpty);

    // A step is 40 px wide here.
    await mouse.moveBy(const Offset(10, 0));
    expect(_told(tester), [15]);
    await mouse.up();
  });

  testWidgets('a late one waits until the thumb is let go', (tester) async {
    await tester.pumpWidget(const _Slider(value: 14, isLate: true));

    final mouse = await _press(tester, 14);
    await mouse.moveTo(_placeOf(tester, 16));
    await mouse.moveTo(_placeOf(tester, 18));
    await tester.pump();

    expect(_told(tester), isEmpty);
    expect(find.text('18 px'), findsOneWidget);
    expect(find.text('Sample 18'), findsOneWidget);

    await mouse.up();
    await tester.pumpAndSettle();
    expect(_told(tester), [18]);
    expect(find.text('18 px'), findsOneWidget);
  });

  testWidgets('a late one listens to the keyboard at once', (tester) async {
    await tester.pumpWidget(const _Slider(value: 14, isLate: true));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(_told(tester), [15]);
  });

  testWidgets('goes to the ends and in steps with the keyboard', (
    tester,
  ) async {
    await tester.pumpWidget(const _Slider(value: 14));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowDown);
    expect(_told(tester), [15, 16, 15, 14]);

    await press(LogicalKeyboardKey.end);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.home);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(_told(tester).skip(4), [20, 12]);
  });

  testWidgets('goes to whole steps from a value between them', (tester) async {
    await tester.pumpWidget(const _Slider(value: 13.5));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(_told(tester), [14]);

    await tester.pumpWidget(_Slider(key: UniqueKey(), value: 13.5));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(_told(tester), [13]);
  });

  testWidgets('takes the arrows after a click', (tester) async {
    await tester.pumpWidget(const _Slider(value: 14));

    await tester.tapAt(_placeOf(tester, 16));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    expect(_told(tester), [16, 17]);
  });

  testWidgets('is mirrored where text runs from right to left', (tester) async {
    await tester.pumpWidget(
      const _Slider(value: 14, direction: TextDirection.rtl),
    );
    final track = _trackOf(tester);
    expect(_painted, paints..scale(x: -1, y: 1));

    await tester.tapAt(track.centerLeft + const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(_told(tester), [20]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(_told(tester), [20, 19]);
  });

  testWidgets('draws both parts of the wave around the thumb', (tester) async {
    await tester.pumpWidget(const _Slider(value: 16));

    expect(
      _painted,
      paints
        ..path(color: AppPalette.light.neutral.solid, strokeWidth: 6)
        ..path(color: AppPalette.light.muteStrong, strokeWidth: 6)
        ..circle(
          x: 160,
          y: 0,
          radius: 15,
          color: AppPalette.light.neutral.solid,
        ),
    );
    expect(_painted, isNot(paints..scale()));
  });

  testWidgets('shows a ring only for the keyboard', (tester) async {
    await tester.pumpWidget(const _Slider(value: 16));
    final ring = paints
      ..circle()
      ..circle(radius: 19.5, strokeWidth: 3);

    await tester.tapAt(_placeOf(tester, 16));
    await tester.pumpAndSettle();
    expect(_painted, isNot(ring));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(_painted, ring);
  });

  testWidgets('glides from step to step', (tester) async {
    await tester.pumpWidget(const _Slider(value: 12));

    await tester.tapAt(_placeOf(tester, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(_painted, isNot(paints..circle(x: 0)));
    expect(_painted, isNot(paints..circle(x: 320)));

    await tester.pumpAndSettle();
    expect(_painted, paints..circle(x: 320));
  });

  testWidgets('gives the value back when the page scrolls instead', (
    tester,
  ) async {
    await tester.pumpWidget(const _Slider(value: 14));

    await tester.dragFrom(_placeOf(tester, 18), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(_told(tester), [18, 14]);
    expect(find.text('14 px'), findsOneWidget);
  });

  testWidgets('is a slider for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Slider(value: 14));
    final slider = find.semantics.byLabel('Size of the menu');

    expect(
      slider,
      containsSemantics(
        isSlider: true,
        isFocusable: true,
        value: '14 px',
        increasedValue: '15 px',
        decreasedValue: '13 px',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    expect(find.semantics.byLabel('Sample 14'), findsOne);

    tester.semantics.increase(slider);
    await tester.pumpAndSettle();
    tester.semantics.performAction(slider, SemanticsAction.decrease);
    await tester.pumpAndSettle();
    expect(_told(tester), [15, 14]);
    semantics.dispose();
  });

  testWidgets('has room for large letters in a narrow place', (tester) async {
    await tester.pumpWidget(
      const _Slider(value: 20, width: 330, menuFontSize: 20),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('20 px')).width, 72);
  });
}

final Finder _track = find.byWidgetPredicate(
  (it) => it is CustomPaint && it.size == const Size(double.infinity, 56),
);

Finder get _painted => _track;

Rect _trackOf(WidgetTester tester) => tester.getRect(_track);

/// Where the middle of the thumb is for [value].
Offset _placeOf(WidgetTester tester, double value) {
  final track = _trackOf(tester);
  return track.centerLeft +
      Offset(15 + (track.width - 30) * (value - 12) / 8, 0);
}

Future<TestGesture> _press(WidgetTester tester, double value) =>
    tester.startGesture(
      _placeOf(tester, value),
      kind: PointerDeviceKind.mouse,
    );

/// The values that the slider has told, in their order.
List<double> _told(WidgetTester tester) =>
    tester.state<_SliderState>(find.byType(_Slider))._told;

class _Slider extends StatefulWidget {
  const _Slider({
    required this.value,
    super.key,
    this.isLate = false,
    // The track is 350 px wide then, and a step 40 px.
    this.width = 350 + 20 + 72,
    this.menuFontSize = 14,
    this.direction = TextDirection.ltr,
  });

  final double value;
  final bool isLate;
  final double width;
  final double menuFontSize;
  final TextDirection direction;

  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  late double _value = widget.value;
  final List<double> _told = [];

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(menuFontSize: widget.menuFontSize),
      home: Directionality(
        textDirection: widget.direction,
        child: Scaffold(
          body: ListView(
            padding: const EdgeInsets.only(top: 200, bottom: 600),
            children: [
              Center(
                child: SizedBox(
                  width: widget.width,
                  child: AppWaveSlider(
                    value: _value,
                    min: 12,
                    max: 20,
                    semanticLabel: 'Size of the menu',
                    format: (value) => '${value.round()} px',
                    sampleBuilder: (context, shown) =>
                        Text('Sample ${shown.round()}'),
                    isLate: widget.isLate,
                    onChanged: (value) => setState(() {
                      _told.add(value);
                      _value = value;
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
