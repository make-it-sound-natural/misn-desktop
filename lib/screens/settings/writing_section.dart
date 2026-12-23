import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/screens/settings/accessibility_context_row.dart';
import 'package:make_it_sound_natural/screens/settings/default_variant_row.dart';
import 'package:make_it_sound_natural/screens/settings/screenshot_context_row.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';

/// The page Writing: which style is pasted, and what the provider sees besides
/// the text.
class WritingSettingsSection extends StatelessWidget {
  /// Creates the page.
  const WritingSettingsSection({super.key});

  @override
  Widget build(BuildContext context) => const AppSettingsRows(
    children: [
      DefaultVariantSettingsRow(),
      ScreenshotContextSettingsRow(),
      AccessibilityContextSettingsRow(),
    ],
  );
}
