import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';

/// Names of the screenshots that can be sent, in the language of the app.
extension ScreenshotContextLocalizations on AppLocalizations {
  /// The name of [mode], where the user chooses one and where one waits.
  String screenshotContextLabel(ScreenshotContextMode mode) => switch (mode) {
    ScreenshotContextMode.off => screenshotContextOff,
    ScreenshotContextMode.fieldArea => screenshotContextFieldArea,
    ScreenshotContextMode.activeApplication => screenshotContextApplication,
    ScreenshotContextMode.fullScreen => screenshotContextFullScreen,
  };
}
