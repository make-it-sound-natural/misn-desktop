import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/screens/settings/accessibility_context_row.dart';
import 'package:make_it_sound_natural/screens/settings/default_variant_row.dart';
import 'package:make_it_sound_natural/screens/settings/screenshot_context_row.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';

/// The page Writing: which style is pasted, and what the provider sees besides
/// the text.
class WritingSettingsSection extends StatelessWidget {
  /// Creates the page.
  const WritingSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final account = ShortcutService().account;
    final l10n = AppLocalizations.of(context)!;
    return AppSettingsRows(
      children: [
        const DefaultVariantSettingsRow(),
        if (account != null) AppParagraph(l10n.misnShared),
        if (account == null || account.mode == ProcessingMode.byok) ...[
          if (account != null) AppParagraph(l10n.misnOwnOnly),
          const ScreenshotContextSettingsRow(),
          const AccessibilityContextSettingsRow(),
        ] else
          AppParagraph(l10n.misnContextOwnOnly),
      ],
    );
  }
}
