import 'dart:async';

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_splitter.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// The text to rewrite and its context, side by side. The user moves the
/// border between them.
class SourceFields extends StatefulWidget {
  /// Creates the two fields.
  const SourceFields({
    required this.source,
    required this.contextText,
    required this.isReading,
    required this.replaceShortcut,
    required this.appendShortcut,
    required this.onSourceChanged,
    required this.onContextChanged,
    required this.onClearContext,
    super.key,
    this.onRestoreDraft,
    this.heightAtRest,
  });

  /// The text to rewrite.
  final TextEditingController source;

  /// What the model should know about it.
  final TextEditingController contextText;

  /// Whether the model reads the text right now.
  final bool isReading;

  /// Puts selected text of another app into the context.
  final String replaceShortcut;

  /// Adds selected text of another app to the context.
  final String appendShortcut;

  /// Hears that the user types in the first field.
  final VoidCallback onSourceChanged;

  /// Hears that the user types in the second field.
  final VoidCallback onContextChanged;

  /// Empties the context.
  final VoidCallback onClearContext;

  /// Brings back the text that a shortcut has replaced. Null when there is
  /// none.
  final VoidCallback? onRestoreDraft;

  /// How high the fields will be when they have come to rest.
  final double? heightAtRest;

  @override
  State<SourceFields> createState() => _SourceFieldsState();
}

class _SourceFieldsState extends State<SourceFields> {
  /// Half of the ring button, which stands in the middle of the window, as a
  /// share of the width.
  static const double _ringShare = 0.05;

  final _settings = SettingsService();
  double _share = AppDefaults.sourceFieldShare;

  @override
  void initState() {
    super.initState();
    unawaited(_loadShare());
  }

  Future<void> _loadShare() async {
    final share = await _settings.getSourceFieldShare();
    if (mounted) setState(() => _share = share);
  }

  void _setShare(double share) => setState(() => _share = share);

  void _saveShare(double share) =>
      unawaited(_settings.setSourceFieldShare(share));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The ring button stands between the fields. Tab goes there after both.
    return AppFocusGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (ShortcutService().account?.hosted ?? false) {
            return RewriteField(
              key: const Key('rewrite-source'),
              label: l10n.textToImprove,
              placeholder: l10n.textToImproveHint,
              controller: widget.source,
              onChanged: (_) => widget.onSourceChanged(),
              onClear: widget.source.clear,
              onRestoreDraft: widget.onRestoreDraft,
              isReading: widget.isReading,
              isCovered: true,
              heightAtRest: widget.heightAtRest,
            );
          }
          final extent = constraints.maxWidth - AppSplitter.width;
          final first = extent * _share;
          return Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: first,
                child: RewriteField(
                  key: const Key('rewrite-source'),
                  label: l10n.textToImprove,
                  placeholder: l10n.textToImproveHint,
                  controller: widget.source,
                  onChanged: (_) => widget.onSourceChanged(),
                  onClear: widget.source.clear,
                  isReading: widget.isReading,
                  isCovered: _share > 0.5 - _ringShare,
                ),
              ),
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                width: extent - first,
                child: RewriteField(
                  key: const Key('rewrite-context'),
                  label: l10n.contextOptional,
                  labelWithText: l10n.contextLabel,
                  placeholder: l10n.addContextHint,
                  controller: widget.contextText,
                  onChanged: (_) => widget.onContextChanged(),
                  onClear: widget.onClearContext,
                  isCovered: _share < 0.5 + _ringShare,
                  isTailAtEnd: true,
                  note: _ContextNote(
                    replaceShortcut: widget.replaceShortcut,
                    appendShortcut: widget.appendShortcut,
                  ),
                  heightAtRest: widget.heightAtRest,
                ),
              ),
              // The last one, so that it can also be taken a little beside it.
              PositionedDirectional(
                start: first,
                top: 0,
                bottom: 0,
                child: AppSplitter(
                  key: const Key('rewrite-splitter'),
                  value: _share,
                  min: AppDefaults.sourceFieldShareMin,
                  max: AppDefaults.sourceFieldShareMax,
                  initialValue: AppDefaults.sourceFieldShare,
                  extent: extent,
                  onChanged: _setShare,
                  onChangeEnd: _saveShare,
                  semanticLabel: l10n.resizeFields,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Which shortcuts bring text of other apps into the context.
class _ContextNote extends StatelessWidget {
  const _ContextNote({
    required this.replaceShortcut,
    required this.appendShortcut,
  });

  final String replaceShortcut;
  final String appendShortcut;

  static AppKeySentencePart _keys(String shortcut) => AppKeySentencePart.keys(
    ShortcutFormatter.keysOf(shortcut),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: appToastMessage,
      builder: (context, message, child) => Visibility.maintain(
        // A message of several lines lies on it.
        visible: message == null || message.length <= AppToast.longText,
        child: child!,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 8, end: 12),
        child: AppKeySentence(
          // Key caps in two rows must not touch.
          style: AppTextStyles.smallOf(context).copyWith(height: 1.9),
          capColor: palette.page,
          capSize: AppKeyCapSize.note,
          parts: [
            AppKeySentencePart.words(l10n.contextShortcutHintLead),
            _keys(replaceShortcut),
            AppKeySentencePart.words(l10n.contextShortcutHintReplace),
            _keys(appendShortcut),
            AppKeySentencePart.words(l10n.contextShortcutHintAppend),
          ],
        ),
      ),
    );
  }
}
