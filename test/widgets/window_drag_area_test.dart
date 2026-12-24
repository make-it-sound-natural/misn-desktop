import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

void main() {
  const channel = MethodChannel(MethodChannelMethods.windowChannelName);
  const drag = MethodChannelMethods.startWindowDrag;
  const click = MethodChannelMethods.clickTitleBar;
  const empty = Offset(400, 28);

  /// Runs [body] with a header at the top, a button and a text field in it, a
  /// field below it, and the native calls that were made.
  void testArea(
    String description,
    Future<void> Function(WidgetTester tester, List<String> calls) body,
  ) {
    testWidgets(description, (tester) async {
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const MaterialApp(home: _Page()));
      await body(tester, calls);
    });
  }

  Future<TestGesture> press(
    WidgetTester tester,
    Offset place, {
    PointerDeviceKind kind = PointerDeviceKind.mouse,
    int buttons = kPrimaryButton,
  }) => tester.startGesture(place, kind: kind, buttons: buttons);

  testArea('moves the window by an empty part', (tester, calls) async {
    final gesture = await press(tester, empty);
    expect(calls, isEmpty);

    await gesture.moveBy(const Offset(12, 5));
    await gesture.moveBy(const Offset(12, 5));
    await gesture.up();

    expect(calls, [drag]);
  });

  testArea('moves the window by a text', (tester, calls) async {
    final gesture = await press(tester, tester.getCenter(find.text('Title')));
    await gesture.moveBy(const Offset(0, 8));
    await gesture.up();

    expect(calls, [drag]);
  });

  testArea('reports each click, also with a shaky hand', (tester, calls) async {
    final gesture = await press(tester, empty);
    await gesture.moveBy(const Offset(1, 1));
    await gesture.up();
    expect(calls, [click]);

    await (await press(tester, empty)).up();
    expect(calls, [click, click]);
  });

  testArea('moves the window again after a click', (tester, calls) async {
    await (await press(tester, empty)).up();
    final gesture = await press(tester, empty);
    await gesture.moveBy(const Offset(12, 5));
    await gesture.up();

    expect(calls, [click, drag]);
  });

  testArea('leaves clicks to a button', (tester, calls) async {
    final button = tester.getCenter(find.text('Button'));

    await (await press(tester, button)).up();
    await tester.pump();

    expect(find.text('Pressed 1'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testArea('does not move the window by a button', (tester, calls) async {
    final gesture = await press(tester, tester.getCenter(find.text('Button')));
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(15, 0));
    }
    await gesture.up();
    await tester.pump();

    expect(find.text('Button'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testArea('leaves a text field its selection', (tester, calls) async {
    final field = find.byKey(_Page.innerField);
    final start = tester.getTopLeft(field) + const Offset(2, 10);

    final gesture = await press(tester, start);
    await tester.pump();
    await gesture.moveTo(tester.getBottomRight(field));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final text = tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    expect(text.textEditingValue.selection.textInside('words'), 'words');
    expect(calls, isEmpty);
  });

  testArea('answers only the left button of a mouse', (tester, calls) async {
    for (final (kind, buttons) in [
      (PointerDeviceKind.mouse, kSecondaryButton),
      (PointerDeviceKind.touch, kPrimaryButton),
    ]) {
      final gesture = await press(tester, empty, kind: kind, buttons: buttons);
      await gesture.moveBy(const Offset(30, 0));
      await gesture.up();
    }
    final scroll = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await scroll.panZoomStart(empty);
    await scroll.panZoomUpdate(empty, pan: const Offset(0, 40));
    await scroll.panZoomEnd();

    expect(calls, isEmpty);
  });

  testArea('leaves the text cursor where it is', (tester, calls) async {
    final field = find.byKey(_Page.outerField);
    await tester.tap(field, kind: PointerDeviceKind.mouse);
    await tester.pump();
    bool isTyping() => tester
        .state<EditableTextState>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .widget
        .focusNode
        .hasFocus;
    expect(isTyping(), isTrue);

    final gesture = await press(tester, empty);
    await gesture.moveBy(const Offset(12, 5));
    await gesture.up();
    await tester.pump();

    expect(calls, [drag]);
    expect(isTyping(), isTrue);
  });

  testWidgets('does nothing without the native side', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Page()));

    final gesture = await press(tester, empty);
    await gesture.moveBy(const Offset(12, 5));
    await gesture.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}

class _Page extends StatefulWidget {
  const _Page();

  static const innerField = Key('inner');
  static const outerField = Key('outer');

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int _presses = 0;
  final _words = TextEditingController(text: 'words');

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          WindowDragArea(
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  const Text('Title'),
                  const Spacer(),
                  SizedBox(
                    width: 120,
                    child: TextField(key: _Page.innerField, controller: _words),
                  ),
                  FilledButton(
                    onPressed: () => setState(() => _presses++),
                    child: Text(_presses == 0 ? 'Button' : 'Pressed $_presses'),
                  ),
                ],
              ),
            ),
          ),
          const TextField(key: _Page.outerField),
        ],
      ),
    );
  }
}
