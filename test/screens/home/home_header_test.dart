import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/home_header.dart';
import 'package:make_it_sound_natural/screens/home/setup_bar.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';

import 'home_test_support.dart';

void main() {
  Future<List<Object>> pumpHeader(
    WidgetTester tester, {
    TextDirection? textDirection,
  }) async {
    final calls = <Object>[];
    await pumpInApp(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: HomeHeader(
            defaultVariant: CorrectionVariantKind.balanced,
            onDefaultVariantChanged: calls.add,
            onOpenSettings: () => calls.add('settings'),
          ),
        ),
      ),
      size: const Size(980, 600),
      textDirection: textDirection,
    );
    return calls;
  }

  group('HomeHeader', () {
    testWidgets('chooses the style that the shortcut pastes', (tester) async {
      final calls = await pumpHeader(tester);

      await tester.tap(find.byKey(const Key('rewrite-auto-apply')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Formal').last);
      await tester.pumpAndSettle();

      expect(calls, [CorrectionVariantKind.formal]);
    });

    testWidgets('opens the settings', (tester) async {
      final calls = await pumpHeader(tester);

      await tester.tap(find.byTooltip('Settings'));

      expect(calls, ['settings']);
    });

    testWidgets('the tip of the gear ends with it at the edge of the window', (
      tester,
    ) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      for (final direction in TextDirection.values) {
        await pumpHeader(tester, textDirection: direction);
        final gear = tester.getRect(find.byKey(const Key('home-openSettings')));
        await mouse.moveTo(gear.center);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        final words = tester.getRect(find.text('Settings'));
        if (direction == TextDirection.ltr) {
          // It has 12 px beside its words.
          expect(words.right + 12, moreOrLessEquals(gear.right, epsilon: 0.5));
        } else {
          expect(
            words.center.dx,
            moreOrLessEquals(gear.center.dx, epsilon: 0.5),
          );
        }
        await mouse.moveTo(const Offset(490, 400));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('leaves the lights of the window free in every language', (
      tester,
    ) async {
      final header = find.byType(HomeHeader);
      for (final direction in TextDirection.values) {
        await pumpHeader(tester, textDirection: direction);

        final controls = [
          find.byType(Text),
          find.byType(IconButton),
          find.byKey(const Key('rewrite-auto-apply')),
        ];
        for (final control in controls) {
          for (final element in control.evaluate()) {
            final box = element.renderObject! as RenderBox;
            expect(
              box.localToGlobal(Offset.zero).dx,
              greaterThanOrEqualTo(88),
              reason: '$direction $element',
            );
          }
        }
        expect(tester.getSize(header).height, 56);
      }
    });
  });

  group('The account button', () {
    final button = find.byKey(const Key('home-account'));
    late HostedAccount account;
    late List<String> calls;
    var revision = 0;

    void show(
      String status, {
      String mode = 'misn',
      int? remaining,
      String? email,
      String? error,
      bool trialStarted = true,
    }) => account.applySnapshot({
      'revision': ++revision,
      'mode': mode,
      'status': status,
      'trialStarted': trialStarted,
      'email': email,
      'error': error,
      if (remaining != null) 'quota': {'limit': 10, 'remaining': remaining},
    });

    setUp(() {
      calls = [];
      account = HostedAccount();
    });
    tearDown(() => account.dispose());

    Future<void> pumpWithAccount(
      WidgetTester tester, {
      HostedAccount? shown,
      Locale? locale,
      double? textScale,
      double menuFontSize = AppDefaults.menuFontSize,
    }) async {
      final header = HomeHeader(
        defaultVariant: CorrectionVariantKind.balanced,
        onDefaultVariantChanged: (_) {},
        onOpenSettings: () {},
        account: shown,
        onOpenAccount: () => calls.add('account'),
      );
      await pumpInApp(
        tester,
        Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale ?? 1),
                ),
                child: header,
              ),
            ),
          ),
        ),
        size: const Size(980, 600),
        locale: locale,
        menuFontSize: menuFontSize,
      );
    }

    /// The words in the button.
    List<String?> words(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(of: button, matching: find.byType(Text)),
      ))
        text.data,
    ];

    testWidgets('the account button tells the balance', (tester) async {
      const email = 'anna@example.com';
      final semantics = tester.ensureSemantics();
      show('guest', trialStarted: false);
      await pumpWithAccount(tester, shown: account, locale: const Locale('en'));
      expect(words(tester), ['Guest · 10 of 10']);
      await tester.tap(button);
      expect(calls, ['account']);

      tester.takeAnnouncements();
      show('guest', remaining: 9);
      await tester.pump();
      expect(words(tester), ['Guest · 9 of 10']);
      expect(
        [for (final it in tester.takeAnnouncements()) it.message],
        ['Guest · 9 of 10'],
      );

      show('signedIn', remaining: 4, email: email);
      await tester.pump();
      expect(words(tester), ['A', '4 of 10']);
      show('signedOut');
      await tester.pump();
      expect(words(tester), ['Sign in']);

      for (final status in ['guest', 'signedIn', 'unknown']) {
        show(status, email: status == 'signedIn' ? email : null);
        await tester.pump();
        expect(words(tester), isEmpty, reason: status);
        expect(
          tester.getSemantics(button),
          containsSemantics(label: 'Checking balance…', isButton: true),
        );
      }
      for (final (status, expected) in [
        ('guest', ['Account']),
        ('signedIn', ['A', 'Account']),
        ('unknown', ['Account']),
        ('deletion', ['Account']),
      ]) {
        show(
          status,
          email: status == 'signedIn' ? email : null,
          error: 'keychain',
        );
        await tester.pump();
        expect(words(tester), expected, reason: status);
      }

      for (final mode in ['byok', 'undecided']) {
        show('guest', mode: mode, remaining: 9);
        await tester.pump();
        expect(button, findsNothing);
      }
      await pumpWithAccount(tester);
      expect(button, findsNothing);
      semantics.dispose();
    });

    testWidgets('the account button fits', (tester) async {
      for (final language in ['ru', 'de', 'ar']) {
        for (final (scale, fontSize) in [
          (1.6, AppDefaults.menuFontSize),
          (1.0, AppDefaults.menuFontSizeMax),
        ]) {
          show('guest', remaining: 10);
          await pumpWithAccount(
            tester,
            shown: account,
            locale: Locale(language),
            textScale: scale,
            menuFontSize: fontSize,
          );
          expect(tester.takeException(), isNull, reason: '$language $scale');
          final place = tester.getRect(button);
          final gear = tester.getRect(
            find.byKey(const Key('home-openSettings')),
          );
          expect(place.left, greaterThanOrEqualTo(88));
          expect(place.overlaps(gear), isFalse);

          show('signedIn', remaining: 10, email: 'anna@example.com');
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$language $scale');
        }
      }
    });
  });

  testWidgets('SetupBar leads to the provider and can be closed', (
    tester,
  ) async {
    final calls = <String>[];
    await pumpInApp(
      tester,
      Scaffold(
        body: SetupBar(
          onConfigure: () => calls.add('configure'),
          onDismiss: () => calls.add('dismiss'),
        ),
      ),
    );

    await tester.tap(find.text('Configure'));
    await tester.tap(find.byTooltip('Close'));

    expect(calls, ['configure', 'dismiss']);
  });
}
