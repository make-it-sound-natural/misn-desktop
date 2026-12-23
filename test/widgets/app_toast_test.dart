import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The look of a message. Where and how long it is there is in
/// app_toast_layer_test.dart.
void main() {
  const long =
      'Error: You exceeded your current quota, please check your plan and '
      'billing details. For more information on this error, read the docs: '
      'https://platform.openai.com/docs/guides/error-codes/api-errors.';

  Future<void> pump(
    WidgetTester tester,
    Widget toast, {
    Size window = const Size(980, 600),
    double? width,
    double menuFontSize = 14,
    bool isDark = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = window;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: isDark
            ? AppTheme.dark(menuFontSize: menuFontSize)
            : AppTheme.light(menuFontSize: menuFontSize),
        home: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: width ?? 620,
              maxHeight: window.height - 40,
            ),
            child: toast,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  BoxDecoration fillOf(WidgetTester tester) => tester
      .widgetList<Container>(
        find.descendant(
          of: find.byType(AppToast),
          matching: find.byType(Container),
        ),
      )
      .map((container) => container.decoration)
      .whereType<BoxDecoration>()
      .first;

  testWidgets('its fill says what it is about', (tester) async {
    for (final palette in [AppPalette.light, AppPalette.dark]) {
      final hues = {
        AppToastKind.neutral: palette.night,
        AppToastKind.success: palette.night,
        AppToastKind.warning: palette.pink,
        AppToastKind.error: palette.red,
      };
      for (final MapEntry(key: kind, value: hue) in hues.entries) {
        await pump(
          tester,
          AppToast(message: 'Message', kind: kind),
          isDark: palette.isDark,
        );

        expect(fillOf(tester).color, hue.solid, reason: kind.name);
        final words = tester.widget<Text>(find.text('Message'));
        expect(words.style?.color, hue.onSolid, reason: kind.name);
      }
    }
  });

  testWidgets('a message about a style has its colour and its wave', (
    tester,
  ) async {
    for (final tone in CorrectionVariantKind.values) {
      await pump(tester, AppToast(message: 'Applied', tone: tone));

      final hue = AppPalette.light.ofTone(tone);
      expect(fillOf(tester).color, hue.solid);
      final wave = tester.widget<ToneWave>(find.byType(ToneWave));
      expect(wave.tone, tone);
      expect(wave.color, hue.onSolid);
      expect(tester.getSize(find.byType(ToneWave)), const Size(40, 14));
    }
  });

  testWidgets('a success has a check mark, an error a button to close it', (
    tester,
  ) async {
    for (final kind in AppToastKind.values) {
      await pump(tester, AppToast(message: 'Message', kind: kind));

      expect(
        find.byWidgetPredicate(
          (widget) => widget is AppIcon && widget.icon == AppIcons.check,
        ),
        kind == AppToastKind.success ? findsOneWidget : findsNothing,
        reason: kind.name,
      );
      expect(
        find.byTooltip('Close'),
        kind == AppToastKind.error ? findsOneWidget : findsNothing,
        reason: kind.name,
      );
    }
  });

  testWidgets('is a low pill beside the main button, with a shadow elsewhere', (
    tester,
  ) async {
    await pump(
      tester,
      const AppToast(message: 'Saved', placement: AppToastPlacement.beside),
    );
    expect(tester.getSize(find.byType(AppToast)).height, 36);
    expect(fillOf(tester).boxShadow, isEmpty);

    await pump(
      tester,
      const AppToast(message: 'Saved', placement: AppToastPlacement.below),
    );
    expect(tester.getSize(find.byType(AppToast)).height, 42);
    expect(fillOf(tester).boxShadow, hasLength(1));
  });

  testWidgets('a long message has smaller letters', (tester) async {
    double sizeOf(String text) =>
        tester.widget<Text>(find.text(text)).style!.fontSize!;

    await pump(tester, const AppToast(message: 'Short'));
    expect(sizeOf('Short'), 13.5);

    await pump(tester, const AppToast(message: long));
    expect(sizeOf(long), 12.5);

    // From here on, a screen hides what the message could cover.
    final edge = 'a' * AppToast.longText;
    await pump(tester, AppToast(message: edge));
    expect(sizeOf(edge), 13.5);
    await pump(tester, AppToast(message: '${edge}a'));
    expect(sizeOf('${edge}a'), 12.5);

    await pump(
      tester,
      const AppToast(message: long, placement: AppToastPlacement.beside),
    );
    expect(sizeOf(long), 12, reason: 'in a narrow window');

    await pump(
      tester,
      const AppToast(message: long, placement: AppToastPlacement.beside),
      window: const Size(1180, 720),
    );
    expect(sizeOf(long), 12.5, reason: 'in a wide window');

    await pump(tester, const AppToast(message: 'Short'), menuFontSize: 20);
    expect(sizeOf('Short'), 17);
    await pump(tester, const AppToast(message: long), menuFontSize: 20);
    expect(sizeOf(long), 15);
  });

  testWidgets('screen readers read it out and reach its buttons', (
    tester,
  ) async {
    await pump(
      tester,
      AppToast(
        message: 'The provider rejected the API key',
        kind: AppToastKind.error,
        action: AppToastAction(label: 'Check API key', onPressed: () {}),
      ),
    );

    expect(
      tester.getSemantics(find.byType(AppToast)),
      containsSemantics(
        label: 'The provider rejected the API key',
        isLiveRegion: true,
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp('The provider rejected')),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.byType(TextButton)),
      containsSemantics(
        label: 'Check API key',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.byType(IconButton)),
      containsSemantics(tooltip: 'Close', isButton: true, hasTapAction: true),
    );
  });

  testWidgets('a button gets lighter under the pointer and keeps its place', (
    tester,
  ) async {
    await pump(
      tester,
      AppToast(
        message: 'Error',
        kind: AppToastKind.error,
        action: AppToastAction(label: 'Help', onPressed: () {}),
      ),
    );
    Color? fillOfHelp() {
      final box = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(TextButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      return (box.decoration! as ShapeDecoration).color;
    }

    final place = tester.getRect(find.byType(AppToast));
    expect(fillOfHelp(), Colors.black.withValues(alpha: 0.2));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(find.byType(TextButton)));
    await tester.pumpAndSettle();

    expect(
      fillOfHelp(),
      AppPalette.light.red.onSolid.withValues(alpha: 0.2),
    );
    expect(tester.getRect(find.byType(AppToast)), place);
  });

  testWidgets('nothing reaches over its edge, however long the words are', (
    tester,
  ) async {
    const messages = [
      'Fehler: Der Anbieter hat den Authentifizierungsschlüssel zurückgewiesen',
      'خطأ: رفض مزوّد الخدمة مفتاح واجهة برمجة التطبيقات الخاص بك',
      long,
      '$long $long $long $long $long $long $long $long $long $long $long',
    ];
    for (final menuFontSize in [14.0, 20.0]) {
      for (final width in [326.0, 416.0, 620.0]) {
        for (final message in messages) {
          await pump(
            tester,
            AppToast(
              message: message,
              kind: AppToastKind.error,
              action: AppToastAction(
                label: 'API-Schlüssel prüfen',
                onPressed: () {},
              ),
            ),
            width: width,
            menuFontSize: menuFontSize,
          );

          expect(tester.takeException(), isNull, reason: '$width: $message');
          expect(
            tester.getSize(find.byType(AppToast)).width,
            lessThanOrEqualTo(width),
          );
        }
      }
    }
  });
}
