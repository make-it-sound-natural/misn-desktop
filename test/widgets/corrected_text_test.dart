import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/corrected_text.dart';

const _source = 'I have made the changes what you asked.';
const _rewrite = 'I made the changes you asked for.';

Future<void> _pump(WidgetTester tester) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: CorrectedText(
          corrections: TextCorrections.between(_source, _rewrite),
          style: const TextStyle(fontSize: 14),
          removedStyle: const TextStyle(
            decoration: TextDecoration.lineThrough,
          ),
          addedStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ),
  ),
);

String? _copied;

void main() {
  setUp(() {
    _copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            _copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pressWithCommand(
    WidgetTester tester,
    LogicalKeyboardKey key,
  ) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
  }

  /// Selects with the mouse from one corner of the text to the other.
  Future<void> dragOver(WidgetTester tester) async {
    final text = find.byType(RichText).first;
    final gesture = await tester.startGesture(
      tester.getTopLeft(text) + const Offset(1, 4),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(tester.getBottomRight(text) - const Offset(1, 4));
    await tester.pump();
    await gesture.up();
    await tester.pump();
  }

  testWidgets('shows the removed words beside the new ones', (tester) async {
    await _pump(tester);

    final shown = tester
        .widget<RichText>(find.byType(RichText).first)
        .text
        .toPlainText(includeSemanticsLabels: false);
    expect(shown, contains('have'));
    expect(shown, contains('for'));
  });

  testWidgets(
    'copies the rewritten text without the removed words',
    (tester) async {
      await _pump(tester);

      await dragOver(tester);
      await pressWithCommand(tester, LogicalKeyboardKey.keyC);

      expect(_copied, _rewrite);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('VoiceOver reads the rewritten text', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    expect(find.bySemanticsLabel(_rewrite), findsOneWidget);
    semantics.dispose();
  });
}
