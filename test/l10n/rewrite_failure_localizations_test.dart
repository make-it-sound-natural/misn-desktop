import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/rewrite_failure_localizations.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';

void main() {
  test('shows hosted failures without provider secrets', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final words = lookupAppLocalizations(locale);
      for (final reason in RewriteFailureReason.values.where(
        (item) => item.name.startsWith('misn'),
      )) {
        final text = words.rewriteFailureText(
          RewriteFailure(reason: reason, message: 'private'),
        );
        expect(text, isNot(contains('private')));
        expect(text, isNot(contains('API')));
      }
      expect(
        RewriteFailureReason.values.byName('misnSignIn'),
        RewriteFailureReason.misnSignIn,
      );
    }
  });

  final russian = lookupAppLocalizations(const Locale('ru'));

  test('a known reason is told in the language of the app', () {
    const failure = RewriteFailure(
      reason: RewriteFailureReason.offline,
      message: 'NSURLErrorDomain -1009',
    );

    expect(
      russian.errorLabel(russian.rewriteFailureText(failure)),
      'Ошибка: нет подключения к интернету',
    );
  });

  test('a network failure does not show the words of macOS', () {
    const failure = RewriteFailure(
      reason: RewriteFailureReason.network,
      message: 'A TLS error caused the secure connection to fail.',
    );

    expect(
      russian.rewriteFailureText(failure),
      russian.rewriteFailureNetwork,
    );
  });

  test('a provider speaks for itself when only it knows the reason', () {
    const told = RewriteFailure(
      reason: RewriteFailureReason.other,
      message: 'This model is retired.',
    );
    const silent = RewriteFailure(
      reason: RewriteFailureReason.other,
      message: ' ',
    );

    expect(russian.rewriteFailureText(told), 'This model is retired.');
    expect(
      russian.rewriteFailureText(silent),
      'запрос не удался, попробуйте ещё раз',
    );
  });

  test('no two reasons sound the same, in any language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final texts = {
        for (final reason in RewriteFailureReason.values)
          l10n.rewriteFailureText(RewriteFailure(reason: reason)),
        for (final reason in ScreenshotSkipReason.values)
          l10n.screenshotSkippedText(reason),
      };

      expect(
        texts,
        hasLength(
          RewriteFailureReason.values.length +
              ScreenshotSkipReason.values.length,
        ),
        reason: '$locale',
      );
    }
  });
}
