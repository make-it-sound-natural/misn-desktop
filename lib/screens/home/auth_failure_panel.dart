import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_mark_theme.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_wrapping_row.dart';

/// Says in the place of the cards that the provider has rejected the API key.
class AuthFailurePanel extends StatelessWidget {
  /// Creates the message.
  const AuthFailurePanel({
    required this.providerName,
    required this.message,
    required this.onCheckKey,
    required this.onRetry,
    required this.onHeight,
    super.key,
  });

  /// Who has rejected the key.
  final String providerName;

  /// What the provider said, in its own words. May be empty.
  final String message;

  /// Opens the settings of the provider.
  final VoidCallback onCheckKey;

  /// Runs the rewrite once more.
  final VoidCallback onRetry;

  /// Hears how high the message is.
  final ValueChanged<double> onHeight;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final red = AppPalette.of(context).red;
    final body = AppTextStyles.bodyOf(context).copyWith(color: red.ink);
    return AppLiveRegion.alert(
      message: [
        l10n.authFailureBannerTitle,
        if (message.isNotEmpty) message,
      ].join('\n'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: ColoredBox(
          color: red.field,
          child: AppHueScope(
            hue: red,
            ground: AppGround.tint,
            // It comes as high as the cards were, and what lies below it
            // slides up to it.
            child: AppScrollView(
              child: _HeightReporter(
                onHeight: onHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 26,
                  ),
                  child: AppWrappingRow(
                    minWordsWidth: 280,
                    spacing: 24,
                    runSpacing: 14,
                    leadingGap: 24,
                    leading: AppMark(
                      pose: AppMarkPose.error,
                      size: 88,
                      colors: AppMarkTheme.colorsOf(
                        context,
                        tint: AppMarkTheme.tintOf(
                          context,
                          pose: AppMarkPose.error,
                          hue: red,
                        ),
                      ),
                    ),
                    words: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: AppParagraph(
                            l10n.authFailureBannerTitle,
                            style: AppTextStyles.groupTitleOf(context).copyWith(
                              fontSize: 20 * AppTextStyles.scaleOf(context),
                              height: 1.3,
                              color: red.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AppParagraph(
                          l10n.authFailureBannerBody(providerName),
                          style: body,
                        ),
                        if (message.isNotEmpty)
                          Text(
                            l10n.providerMessage(providerName, message),
                            textDirection: readingDirectionOf(message),
                            style: AppTextStyles.dimOf(context),
                          ),
                      ],
                    ),
                    trailing: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton(
                            onPressed: onCheckKey,
                            child: Text(l10n.checkApiKey),
                          ),
                          OutlinedButton(
                            onPressed: onRetry,
                            child: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells how high its child is, after the frame in which that changes.
class _HeightReporter extends SingleChildRenderObjectWidget {
  const _HeightReporter({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderHeightReporter).onHeight = onHeight;
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
