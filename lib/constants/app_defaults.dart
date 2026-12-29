import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';

/// Application default values.
///
/// Centralized constants to ensure consistency across the codebase.
class AppDefaults {
  AppDefaults._();

  /// Default keyboard shortcut for text correction (Cmd+Shift+K)
  static const String correctionShortcut = 'cmd+shift+k';

  /// Default keyboard shortcut for context replace (Cmd+Shift+J)
  static const String replaceShortcut = 'cmd+shift+j';

  /// Default keyboard shortcut for context append (Cmd+Shift+L)
  static const String appendShortcut = 'cmd+shift+l';

  /// Provider id for direct OpenAI requests.
  static const String openAiProvider = 'openai';

  /// Provider id for OpenRouter requests.
  static const String openRouterProvider = 'openrouter';

  /// Keep in sync with AppDefaults.anthropicApiVersion in the macOS runner.
  static const anthropicApiVersion = '2026-10-21';

  /// Provider id for native Anthropic Messages API requests.
  static const String anthropicProvider = 'anthropic-messages';

  /// Empty until a model and its provider are selected.
  static const String apiProvider = '';

  /// Empty until the user chooses a model.
  static const String model = '';

  /// Default reasoning budget for rewrites.
  static const ReasoningEffort reasoningEffort = ReasoningEffort.low;

  /// Default processing tier for rewrites.
  static const RequestSpeed requestSpeed = RequestSpeed.standard;

  /// Default correction variant used when no variant has been saved.
  static const CorrectionVariantKind variant = CorrectionVariantKind.balanced;

  /// Rewrites that a guest gets, for display before the server has opened the
  /// trial and tells its real size.
  static const int hostedGuestLimit = 10;

  /// Rewrites that an account gets every 7 days, for the offers before the
  /// sign-in. After it the server tells the real size.
  static const int hostedAccountLimit = 10;

  /// Part of the width that the text field takes beside the context field.
  static const double sourceFieldShare = 0.6;

  /// Narrowest text field, as a share of both fields.
  static const double sourceFieldShareMin = 0.35;

  /// Widest text field, as a share of both fields.
  static const double sourceFieldShareMax = 0.72;

  /// Default screenshot context mode used when no value has been saved.
  static const ScreenshotContextMode screenshotContextMode =
      ScreenshotContextMode.off;

  /// Version for the local appearance preferences object.
  static const int appearanceSchemaVersion = 1;

  /// SharedPreferences key for the versioned appearance preferences object.
  static const String appearancePreferencesKey = 'appearance_preferences';

  /// Default base font size for menus, navigation, labels, and buttons.
  static const double menuFontSize = 14;

  /// Minimum base font size for menu/UI text.
  static const double menuFontSizeMin = 12;

  /// Maximum base font size for menu/UI text.
  static const double menuFontSizeMax = 20;

  /// Default base font size for rewrite editor and context input text.
  static const double editorFontSize = 14;

  /// Minimum base font size for editor/context text.
  static const double editorFontSizeMin = 12;

  /// Maximum base font size for editor/context text.
  static const double editorFontSizeMax = 24;
}
