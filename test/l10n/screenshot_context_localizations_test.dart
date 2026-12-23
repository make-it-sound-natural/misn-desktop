import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/screenshot_context_localizations.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';

void main() {
  test('names each mode after what is on the screenshot', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    expect(
      {
        for (final mode in ScreenshotContextMode.values)
          mode: l10n.screenshotContextLabel(mode),
      },
      {
        ScreenshotContextMode.off: 'Off',
        ScreenshotContextMode.fieldArea: 'Around Field',
        ScreenshotContextMode.activeApplication: 'Application',
        ScreenshotContextMode.fullScreen: 'Full Screen',
      },
    );
  });

  test('gives no two modes the same name in any language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(
        ScreenshotContextMode.values.map(l10n.screenshotContextLabel).toSet(),
        hasLength(ScreenshotContextMode.values.length),
        reason: '$locale',
      );
    }
  });
}
