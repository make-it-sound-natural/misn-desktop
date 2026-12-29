import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_layout.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_page.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_picture.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_instant_look.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';

import '../../widgets/control_harness.dart';
import 'onboarding_test_support.dart';

void main() {
  late FakeSetup setup;

  setUp(() => setup = FakeSetup());

  ScrollPosition wordsOf(WidgetTester tester, Finder word) =>
      Scrollable.of(tester.element(word)).position;

  /// Everything at once: the warning, a choice, and an [answer] of macOS.
  Future<void> pumpContext(
    WidgetTester tester, {
    ScreenRecordingPermissionStatus? answer =
        ScreenRecordingPermissionStatus.manualGrantRequired,
    Size window = const Size(980, 600),
    double menuFontSize = 20,
    Locale locale = const Locale('en'),
    bool reducesMotion = false,
  }) => pumpOnboarding(
    tester,
    setup,
    step: OnboardingStep.screenshotContext,
    isAccessSkipped: true,
    mode: ScreenshotContextMode.activeApplication,
    status: answer,
    window: window,
    menuFontSize: menuFontSize,
    locale: locale,
    reducesMotion: reducesMotion,
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('all words and buttons can be reached in $locale', (
      tester,
    ) async {
      for (final (window, menuFontSize) in const [
        (Size(1180, 720), 14.0),
        (Size(980, 600), 20.0),
        (Size(800, 600), 20.0),
      ]) {
        final place = Offset.zero & window;

        /// Scrolls to [last], the end of the words. The buttons stand below it.
        Future<void> showEnd(String last, {required String button}) async {
          final reason = '$last in $window';
          expect(tester.takeException(), isNull, reason: reason);
          final words = wordsOf(tester, controlOf(last));
          words.jumpTo(words.maxScrollExtent);
          await tester.pump();
          final main = tester.getRect(controlOf(button));
          expect(place.inflate(-8).expandToInclude(main), place.inflate(-8));
          expect(
            tester.getRect(controlOf(last)).bottom,
            lessThanOrEqualTo(main.top),
            reason: reason,
          );
        }

        await pumpOnboarding(
          tester,
          setup,
          step: OnboardingStep.accessibility,
          window: window,
          menuFontSize: menuFontSize,
          locale: locale,
        );
        await showEnd(
          'accessibility-check-again',
          button: 'accessibility-skip',
        );
        for (final answer in [
          null,
          ...ScreenRecordingPermissionStatus.values,
        ]) {
          await pumpContext(
            tester,
            answer: answer,
            window: window,
            menuFontSize: menuFontSize,
            locale: locale,
          );
          await showEnd(
            (answer?.isPending ?? false)
                ? 'screenshot-check-again'
                : 'screenshot-status',
            button: 'skip-optional',
          );
        }
      }
    });
  }

  testWidgets('words and buttons begin at the side where one reads from', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      await pumpOnboarding(
        tester,
        setup,
        step: OnboardingStep.accessibility,
        locale: locale,
      );

      final title = lookupAppLocalizations(locale).onboardingAccessibilityTitle;
      final words = tester.getRect(find.text(title));
      final button = tester.getRect(controlOf('accessibility-grant'));
      final picture = tester.getRect(find.byType(OnboardingPicture));
      if (locale.languageCode == 'ar') {
        expect(button.right, words.right);
      } else {
        expect(button.left, words.left);
      }
      expect(picture.left, 0, reason: 'the picture is not mirrored');
    }
  });

  for (final (menuFontSize, scale) in const [(14.0, 1.0), (21.0, 1.5)]) {
    testWidgets('every step has larger letters than the rest of the app at '
        'menu font $menuFontSize', (tester) async {
      double sizeOf(String words) {
        final text = find.text(words);
        final style = tester.widget<Text>(text).style;
        return DefaultTextStyle.of(
          tester.element(text),
        ).style.merge(style).fontSize!;
      }

      final l10n = lookupAppLocalizations(const Locale('en'));
      for (final (step, lead, words) in [
        (
          OnboardingStep.provider,
          l10n.onboardingIntroDescription,
          [l10n.onboardingProviderDescription, l10n.onboardingContinue],
        ),
        (
          OnboardingStep.accessibility,
          l10n.onboardingAccessibilityDescription,
          [
            l10n.onboardingAccessibilityMissing,
            l10n.onboardingCheckAgain,
            l10n.onboardingAccessibilityGrant,
            l10n.onboardingAccessibilitySkip,
          ],
        ),
        (
          OnboardingStep.screenshotContext,
          l10n.onboardingScreenshotDescription,
          [l10n.onboardingNearbyTextDescription, l10n.onboardingSkipOptional],
        ),
        (
          OnboardingStep.done,
          l10n.onboardingDoneDescription,
          [l10n.onboardingComplete],
        ),
      ]) {
        await pumpOnboarding(
          tester,
          setup,
          step: step,
          window: const Size(1600, 1400),
          menuFontSize: menuFontSize,
        );
        expect(sizeOf(lead), closeTo(17 * scale, 0.01), reason: lead);
        for (final word in [l10n.onboardingTitle, ...words]) {
          expect(sizeOf(word), closeTo(15 * scale, 0.01), reason: word);
        }
      }
    });
  }

  testWidgets('the sign stands in the middle of every answer about '
      'Accessibility', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await pumpOnboarding(tester, setup, step: OnboardingStep.accessibility);
    final sign = tester.getCenter(find.byType(AppStateSign));

    for (final (button, words) in [
      (null, l10n.onboardingAccessibilityMissing),
      ('accessibility-check-again', l10n.onboardingAccessibilityStillMissing),
    ]) {
      if (button != null) await click(tester, button);

      expect(tester.getCenter(find.text(words)).dy, sign.dy, reason: words);
      expect(tester.getCenter(find.byType(AppStateSign)), sign);
    }
  });

  testWidgets('the words stay in their place when an answer comes', (
    tester,
  ) async {
    const locale = Locale('fr');
    await pumpContext(
      tester,
      answer: null,
      window: const Size(1180, 720),
      menuFontSize: 14,
      locale: locale,
    );
    final title = find.text(
      lookupAppLocalizations(locale).onboardingScreenshotTitle,
    );
    final words = wordsOf(tester, title);
    final before = tester.getTopLeft(title);
    expect(words.maxScrollExtent, 0);

    await click(tester, 'continue');

    expect(words.maxScrollExtent, greaterThan(0));
    expect(words.pixels, words.maxScrollExtent);
    expect(
      tester.getTopLeft(title) + Offset(0, words.pixels),
      offsetMoreOrLessEquals(before, epsilon: 0.01),
    );
  });

  for (final step in [OnboardingStep.provider, OnboardingStep.done]) {
    testWidgets('the keys rise into the middle of the words around them on '
        'the page ${step.value}', (tester) async {
      await pumpOnboarding(tester, setup, step: step);

      final sentence = find.byType(AppKeySentence);
      final words = tester.renderObject<RenderParagraph>(
        find
            .descendant(of: sentence, matching: find.bySubtype<RichText>())
            .first,
      );
      final keys = words.text.toPlainText().indexOf('\uFFFC');
      final onLine = words
          .getBoxesForSelection(
            TextSelection(baseOffset: keys, extentOffset: keys + 1),
          )
          .single;
      final caps = find.byType(AppKeyCaps).first;
      final letters = tester.widget<Text>(
        find.descendant(of: caps, matching: find.byType(Text)).first,
      );
      final large = words.text.style!.fontSize!;
      final small = letters.style!.fontSize!;

      expect(small, lessThan(0.8 * large));
      expect(
        words.localToGlobal(Offset(0, onLine.top)).dy -
            tester.getTopLeft(caps).dy,
        moreOrLessEquals(0.35 * (large - small), epsilon: 0.1),
      );
    });
  }

  testWidgets('words that need more room take the space above them first', (
    tester,
  ) async {
    const locale = Locale('ru');
    await pumpOnboarding(
      tester,
      setup,
      step: OnboardingStep.screenshotContext,
      mode: ScreenshotContextMode.activeApplication,
      status: ScreenRecordingPermissionStatus.manualGrantRequired,
      locale: locale,
    );

    final title = find.text(
      lookupAppLocalizations(locale).onboardingScreenshotTitle,
    );
    final words = find.ancestor(
      of: title,
      matching: find.byType(CustomScrollView),
    );
    expect(wordsOf(tester, title).pixels, greaterThan(0));
    expect(
      tester.getTopLeft(title).dy,
      greaterThan(tester.getTopLeft(words).dy),
      reason: 'nothing of the title is cut off',
    );
  });

  testWidgets('words of a short step take the space above them before they '
      'scroll', (tester) async {
    await pumpOnboarding(
      tester,
      setup,
      window: const Size(980, 600),
      menuFontSize: 20,
      locale: const Locale('fr'),
    );

    final page = find.byType(OnboardingPage);
    final words = find.descendant(
      of: page,
      matching: find.byType(CustomScrollView),
    );
    final scrolling = tester.widget<CustomScrollView>(words).controller!;
    expect(scrolling.position.maxScrollExtent, greaterThan(0));
    expect(tester.getTopLeft(words).dy, tester.getTopLeft(page).dy);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('the notice fits below the button in $locale', (tester) async {
      const window = Size(980, 600);
      final account = HostedAccount()
        ..applySnapshot(const {
          'revision': 1,
          'mode': 'undecided',
          'status': 'guest',
          'notice': 'terms',
          'baseURL': 'https://misn.invalid',
        });
      addTearDown(account.dispose);
      await pumpOnboarding(
        tester,
        setup,
        window: window,
        menuFontSize: AppDefaults.menuFontSizeMax,
        locale: locale,
        account: account,
      );
      expect(tester.takeException(), isNull);

      final button = tester.getRect(controlOf('continue'));
      final l10n = lookupAppLocalizations(locale);
      final notice = tester.getRect(find.text(l10n.misnNotice));
      expect(notice.top, greaterThan(button.bottom));
      for (final link in ['notice-terms', 'notice-privacy']) {
        final place = find.byKey(Key(link));
        expect(place.hitTestable(), findsOneWidget);
        expect(tester.getRect(place).bottom, lessThanOrEqualTo(window.height));
      }
      final words = find.descendant(
        of: find.byType(OnboardingPage),
        matching: find.byType(CustomScrollView),
      );
      expect(
        tester.getSize(words).height,
        greaterThan(window.height / 4),
        reason: 'the words above can still be read',
      );
    });
  }

  testWidgets('a focus ring fits between the buttons', (tester) async {
    const room = AppRingShape.usualGap + AppRingShape.width;
    Rect placeOf(Type button) => tester.getRect(find.byType(button).last);

    await pumpContext(tester, window: const Size(1180, 720), menuFontSize: 14);
    final main = placeOf(FilledButton);
    final quiet = placeOf(TextButton);
    expect(quiet.center.dy, main.center.dy);
    expect(quiet.left - main.right, greaterThan(room));

    await pumpOnboarding(
      tester,
      setup,
      step: OnboardingStep.accessibility,
      window: const Size(980, 600),
      menuFontSize: 20,
      locale: const Locale('de'),
    );
    expect(
      placeOf(TextButton).top - placeOf(FilledButton).bottom,
      greaterThan(room),
      reason: 'with large letters they stand below each other',
    );
  });

  testWidgets('a small window shows the answer', (tester) async {
    await pumpContext(tester, answer: null);
    final words = wordsOf(tester, controlOf('screenshot-status'));
    expect(words.pixels, 0);

    await tester.tap(controlOf('continue'));
    await pass(tester, const Duration(milliseconds: 120));
    expect(words.pixels, inExclusiveRange(0, words.maxScrollExtent));

    await pass(tester, const Duration(milliseconds: 300));
    expect(words.pixels, words.maxScrollExtent);
  });

  testWidgets('a resumed step begins with the answer', (tester) async {
    await pumpContext(tester);

    final words = wordsOf(tester, controlOf('screenshot-status'));
    expect(words.pixels, greaterThan(0));
    expect(words.pixels, words.maxScrollExtent);
  });

  for (final platform in [TargetPlatform.macOS, TargetPlatform.android]) {
    testWidgets(
      'words that get shorter slide back',
      variant: TargetPlatformVariant.only(platform),
      (tester) async {
        await pumpContext(tester);
        final words = wordsOf(tester, controlOf('screenshot-status'));
        final longest = words.maxScrollExtent;

        await tester.tap(controlOf('screenshot-mode-full-screen'));
        await tester.pump();
        await tester.pump();

        final end = words.maxScrollExtent;
        expect(end, lessThan(longest - 50));
        expect(words.pixels, greaterThan(end + 40));

        await pass(tester, const Duration(seconds: 1));
        expect(words.pixels, closeTo(end, 0.5));
      },
    );
  }

  testWidgets('with less motion the words are in their place at once', (
    tester,
  ) async {
    await pumpContext(tester, reducesMotion: true);
    final words = wordsOf(tester, controlOf('screenshot-status'));

    await tester.tap(controlOf('screenshot-mode-full-screen'));
    await tester.pump();
    expect(words.pixels, words.maxScrollExtent);

    await tester.tap(controlOf('continue'));
    await tester.pump();
    await tester.pump();
    expect(controlOf('screenshot-open-settings'), findsOneWidget);
    expect(words.pixels, words.maxScrollExtent);
  });

  group('The colour of a step', () {
    Color ground(WidgetTester tester) => tester
        .widgetList<ColoredBox>(
          find.descendant(
            of: find.byKey(const Key('onboarding-screen')),
            matching: find.byType(ColoredBox),
          ),
        )
        .first
        .color;

    testWidgets('goes over to that of the next one', (tester) async {
      const palette = AppPalette.light;
      await pumpOnboarding(tester, setup);
      expect(ground(tester), palette.blue.field);

      await tester.tap(controlOf('continue'));
      await tester.pump();
      await tester.pump(onboardingRecolor * 0.5);
      expect(ground(tester), isNot(palette.blue.field));
      expect(ground(tester), isNot(palette.orange.field));

      await tester.pump(onboardingRecolor * 0.5);
      expect(ground(tester), palette.orange.field);
    });

    testWidgets('comes at once with less motion', (tester) async {
      await pumpOnboarding(tester, setup, reducesMotion: true);

      await tester.tap(controlOf('continue'));
      await tester.pump();

      expect(ground(tester), AppPalette.light.orange.field);
    });

    testWidgets('changes with the theme at once', (tester) async {
      final theme = ValueNotifier(AppTheme.light(menuFontSize: 14));
      addTearDown(theme.dispose);
      await pumpControl(
        tester,
        ValueListenableBuilder(
          valueListenable: theme,
          builder: (context, data, page) => Theme(data: data, child: page!),
          child: const AppInstantLook(
            child: OnboardingLayout(
              step: OnboardingStep.done,
              picture: SizedBox(),
              page: SizedBox(),
            ),
          ),
        ),
      );
      Color words() => tester
          .widget<Text>(find.text('Set up Make It Sound Natural'))
          .style!
          .color!;
      expect(ground(tester), AppPalette.light.green.field);
      expect(words(), AppPalette.light.green.ink);

      theme.value = AppTheme.dark(menuFontSize: 14);
      await tester.pump();

      expect(ground(tester), AppPalette.dark.green.field);
      expect(words(), AppPalette.dark.green.ink);
    });
  });
}
