import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/target_profile_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:make_it_sound_natural/theme/app_cursor.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_frame.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/target_profile_delete_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_editor_dialog.dart';
import 'package:make_it_sound_natural/widgets/target_profile_row.dart';

/// Dialog for searching, selecting, creating, and removing target profiles.
///
/// It returns the profile to use from now on. That is also a profile that the
/// user has just made, the one in use after it was changed, and the default
/// after the one in use was deleted.
class TargetProfilePickerDialog extends StatefulWidget {
  /// Creates a target profile picker dialog.
  const TargetProfilePickerDialog({
    required this.service,
    this.currentProfile,
    this.forceSelection = false,
    this.onChanged,
    super.key,
  });

  /// Target profile service.
  final TargetProfileService service;

  /// Currently selected profile.
  final TargetProfile? currentProfile;

  /// Whether the user must select a profile before closing.
  final bool forceSelection;

  /// Called when the profiles have changed and the dialog stays open.
  final VoidCallback? onChanged;

  @override
  State<TargetProfilePickerDialog> createState() =>
      _TargetProfilePickerDialogState();
}

class _TargetProfilePickerDialogState extends State<TargetProfilePickerDialog> {
  final _query = TextEditingController();
  final _scroll = AppScrollController();
  final GlobalKey _chosenRow = GlobalKey();

  /// What the search finds, or null before the first answer.
  List<TargetProfile>? _found;

  /// Whether the list stands at the chosen row. It would jump there for all to
  /// see if it was painted before.
  bool _isPlaced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The names depend on the language of the app.
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<List<TargetProfile>> _find() => widget.service.searchProfiles(
    _query.text,
    localNameOf: AppLocalizations.of(context)!.targetProfileLocalName,
  );

  Future<void> _load({bool showsTop = false}) async {
    final query = _query.text;
    final found = await _find();
    // The answer to an older question comes too late.
    if (!mounted || query != _query.text) return;
    final isFirst = _found == null;
    setState(() => _found = found);
    if (isFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _placeList());
    } else if (showsTop) {
      _scroll.jumpTo(0);
    }
  }

  void _placeList() {
    if (!mounted) return;
    final row = _chosenRow.currentContext;
    if (row != null) unawaited(Scrollable.ensureVisible(row, alignment: 0.5));
    setState(() => _isPlaced = true);
  }

  /// Enter takes the only one that is left. It may be faster than the list.
  Future<void> _chooseOnlyOne() async {
    final found = await _find();
    if (found.length == 1) _choose(found.single);
  }

  void _choose(TargetProfile profile) {
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    Navigator.of(context).pop(profile);
  }

  Future<void> _add() async {
    final created = await showTargetProfileEditor(
      context: context,
      service: widget.service,
    );
    if (created != null) _choose(created);
  }

  Future<void> _edit(TargetProfile profile) async {
    final saved = await showTargetProfileEditor(
      context: context,
      service: widget.service,
      profile: profile,
    );
    if (saved == null) return;
    if (saved.id == widget.currentProfile?.id) {
      _choose(saved);
    } else {
      await _showChange();
    }
  }

  Future<void> _delete(TargetProfile profile) async {
    final result = await askToDeleteTargetProfile(
      context: context,
      service: widget.service,
      profile: profile,
    );
    if (result == null || !mounted) return;
    if (result.fallbackProfile case final fallback?) {
      _choose(fallback);
      return;
    }
    showAppToast(
      context,
      AppLocalizations.of(context)!.targetProfileDeleted,
      kind: AppToastKind.success,
    );
    await _showChange();
  }

  Future<void> _showChange() {
    widget.onChanged?.call();
    return _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isForced = widget.forceSelection;
    return AppDialogShell(
      title: l10n.chooseTargetLanguage,
      subtitle: isForced ? l10n.chooseTargetForcedSubtitle : null,
      compact: false,
      dismissible: !isForced,
      scrollsContent: false,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _SearchField(
            controller: _query,
            onChanged: () => unawaited(_load(showsTop: true)),
            onSubmitted: () => unawaited(_chooseOnlyOne()),
          ),
          Flexible(
            child: _ListBox(
              controller: _scroll,
              child: Visibility.maintain(
                visible: _isPlaced,
                child: _Results(
                  profiles: _found,
                  chosenId: isForced ? null : widget.currentProfile?.id,
                  chosenKey: _chosenRow,
                  onChoose: _choose,
                  onEdit: (profile) => unawaited(_edit(profile)),
                  onDelete: (profile) => unawaited(_delete(profile)),
                ),
              ),
            ),
          ),
        ],
      ),
      leadingAction: OutlinedButton(
        key: const Key('addTargetProfileButton'),
        onPressed: () => unawaited(_add()),
        child: AppButtonLabel(icon: AppIcons.plus, text: l10n.addCustom),
      ),
      actions: [
        if (!isForced)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  /// It gets higher when the letters need that.
  static const double _height = 46;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final style = AppTextStyles.bodyOf(context);
    final hint = AppLocalizations.of(context)!.searchTargetProfiles;
    final line = style.fontSize! * style.height!;
    final above = math.max<double>(10, (_height - line) / 2);
    return AppFieldFrame(
      radius: _height / 2,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => Semantics(
              label: value.text.isEmpty ? null : hint,
              child: TextField(
                key: const Key('targetProfileSearchField'),
                controller: controller,
                autocorrect: false,
                enableSuggestions: false,
                style: style,
                textDirection: value.text.isEmpty
                    ? null
                    : readingDirectionOf(value.text),
                cursorWidth: AppCursor.width,
                cursorHeight: AppCursor.heightFor(style.fontSize!),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: AppTextStyles.dimOf(context),
                  // The words begin where the names in the list begin.
                  contentPadding: EdgeInsetsDirectional.fromSTEB(
                    54,
                    above,
                    20,
                    above,
                  ).subtract(const EdgeInsets.only(right: AppCursor.room)),
                ),
                onChanged: (_) => onChanged(),
                // The focus stays here.
                onEditingComplete: controller.clearComposing,
                onSubmitted: (_) => onSubmitted(),
              ),
            ),
          ),
          PositionedDirectional(
            start: 18,
            child: AppIcon(
              AppIcons.search,
              stroke: 2.2,
              color: palette.dim,
            ),
          ),
        ],
      ),
    );
  }
}

/// The frame around the list. It keeps its height when the list gets shorter.
class _ListBox extends StatelessWidget {
  const _ListBox({required this.controller, required this.child});

  final AppScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(22);
    return Container(
      height: 400 * AppTextStyles.scaleOf(context),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: corners),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: AppPalette.of(context).line),
        borderRadius: corners,
      ),
      child: AppScrollEdges(
        child: AppScrollView(
          controller: controller,
          padding: const EdgeInsets.all(6),
          child: child,
        ),
      ),
    );
  }
}

/// The rows of the list, or a sentence when the search finds nothing.
class _Results extends StatelessWidget {
  const _Results({
    required this.profiles,
    required this.chosenId,
    required this.chosenKey,
    required this.onChoose,
    required this.onEdit,
    required this.onDelete,
  });

  /// Null before the first answer.
  final List<TargetProfile>? profiles;

  final String? chosenId;

  /// Finds the chosen row again, to scroll there.
  final Key chosenKey;

  final ValueChanged<TargetProfile> onChoose;
  final ValueChanged<TargetProfile> onEdit;
  final ValueChanged<TargetProfile> onDelete;

  @override
  Widget build(BuildContext context) {
    final profiles = this.profiles;
    if (profiles == null) return const SizedBox.shrink();
    if (profiles.isEmpty) return const _NothingFound();
    // All rows are there at once, so that the chosen one can be shown first.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final profile in profiles)
          TargetProfileRow(
            key: profile.id == chosenId ? chosenKey : ValueKey(profile.id),
            profile: profile,
            isChosen: profile.id == chosenId,
            onChoose: onChoose,
            onEdit: onEdit,
            onDelete: onDelete,
          ),
      ],
    );
  }
}

class _NothingFound extends StatelessWidget {
  const _NothingFound();

  @override
  Widget build(BuildContext context) {
    final message = AppLocalizations.of(context)!.noMatchingTargetProfiles;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: AppLiveRegion.status(
        message: message,
        child: AppParagraph(
          message,
          style: AppTextStyles.dimOf(context),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
