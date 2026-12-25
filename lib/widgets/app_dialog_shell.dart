import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_escape_dismiss.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_panel.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_route.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';

/// Shared chrome for every app dialog: a title, a line below it, the content,
/// and a row of buttons.
///
/// It takes its colour from `showAppDialog`. Escape closes it, and a click
/// beside it too unless the route forbids that or the dialog [hasChanges]. A
/// dialog that needs an answer is not [dismissible]: only its own buttons close
/// it.
class AppDialogShell extends StatelessWidget {
  /// Creates the shared dialog shell.
  const AppDialogShell({
    required this.title,
    required this.content,
    super.key,
    this.subtitle,
    this.subtitleWidget,
    this.actions = const [],
    this.leadingAction,
    this.compact = true,
    this.dismissible = true,
    this.hasChanges,
    this.scrollsContent = true,
  });

  /// Dialog title.
  final String title;

  /// Optional muted line under the title.
  final String? subtitle;

  /// Stands under the title when a plain [subtitle] is not enough, for example
  /// for a line with key caps.
  final Widget? subtitleWidget;

  /// Dialog body.
  final Widget content;

  /// Actions at the end of the button row, ordered least to most prominent.
  final List<Widget> actions;

  /// An action at the start of the button row. It may come and go.
  ///
  /// The words of a [TextButton] stand in line with the content.
  final Widget? leadingAction;

  /// Uses the compact width when true, the default width otherwise.
  final bool compact;

  /// Whether Escape and a click beside the dialog close it.
  final bool dismissible;

  /// Tells whether the user would lose something that was typed or chosen
  /// here. A click beside the dialog does not close it then, Escape still does.
  final ValueGetter<bool>? hasChanges;

  /// Whether the whole [content] scrolls when the window is too low for it.
  ///
  /// Otherwise the content gets the height that is left and has to shrink by
  /// itself: it contains a list or an editor that scrolls.
  final bool scrollsContent;

  /// Space between the edge of the panel and the content.
  static const double _inset = 30;

  /// Windows up to this height get tighter dialogs.
  static const double _lowWindow = 640;

  /// Decides about a click beside the dialog, when it comes.
  void _onPop(BuildContext context, {required bool isClosed}) {
    final hasChanges = this.hasChanges;
    if (isClosed || !dismissible || hasChanges == null) return;
    if (!hasChanges()) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scale = AppTextStyles.scaleOf(context);
    final isLow = MediaQuery.sizeOf(context).height <= _lowWindow;
    final dialog = PopScope(
      canPop: dismissible && hasChanges == null,
      onPopInvokedWithResult: (isClosed, _) =>
          _onPop(context, isClosed: isClosed),
      child: AppDialogEscapeDismiss(
        enabled: dismissible,
        child: Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          constraints: const BoxConstraints(),
          insetPadding: EdgeInsets.symmetric(
            horizontal: 20,
            vertical: isLow ? 14 : 20,
          ),
          insetAnimationDuration: Duration.zero,
          child: AppDialogPanel(
            width: compact ? 350 + 130 * scale : 520 + 120 * scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    _inset,
                    isLow ? 22 : 28,
                    _inset,
                    0,
                  ),
                  child: _Header(
                    title: title,
                    subtitle: subtitle,
                    subtitleWidget: subtitleWidget,
                  ),
                ),
                Flexible(child: _body(isLow: isLow)),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    // The fill of a quiet button shows only under the pointer.
                    leadingAction is TextButton ? _inset - 12 : _inset,
                    isLow ? 14 : 20,
                    _inset,
                    isLow ? 22 : 28,
                  ),
                  child: _Buttons(leading: leadingAction, actions: actions),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (AppDialogRoute.maybeOf(context) != null) return dialog;
    return AppDialogHue(hue: AppHueScope.of(context), child: dialog);
  }

  Widget _body({required bool isLow}) {
    if (!scrollsContent) {
      return Padding(
        padding: EdgeInsets.fromLTRB(_inset, isLow ? 16 : 20, _inset, 0),
        child: content,
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: isLow ? 14 : 20),
      child: AppScrollEdges(
        showsLines: true,
        child: AppScrollView(
          padding: const EdgeInsets.symmetric(horizontal: _inset),
          child: content,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.subtitleWidget,
  });

  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final below =
        subtitleWidget ?? (subtitle == null ? null : AppParagraph(subtitle));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Semantics(
          header: true,
          namesRoute: true,
          child: AppParagraph(
            title,
            style: AppTextStyles.dialogTitleOf(context),
          ),
        ),
        if (below != null)
          DefaultTextStyle(
            style: AppTextStyles.dimOf(context),
            child: below,
          ),
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.leading, required this.actions});

  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ButtonStyle? tall(ButtonStyle? style) => style?.copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
    );
    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: tall(theme.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: tall(theme.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: tall(theme.textButtonTheme.style),
        ),
      ),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 8,
        overflowSpacing: leading == null ? 0 : 8,
        children: [
          // It appears softly, and it is gone at once.
          AnimatedOpacity(
            opacity: leading == null ? 0 : 1,
            duration: leading == null
                ? Duration.zero
                : AppMotion.of(context, AppMotion.fast),
            child: leading,
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: actions,
          ),
        ],
      ),
    );
  }
}

/// Shows a dialog, usually an [AppDialogShell], behind a veil in its colour.
///
/// Without a [hue] the dialog has the colour of the place that opens it. A
/// click beside it closes it, unless [barrierDismissible] is false or
/// a [PopScope] inside of it says no, such as that of an [AppDialogShell].
///
/// Nothing opens, and the result is null, when something else is in front of
/// the page or the dialog around [context]. Enter may come twice before the
/// first dialog has the keyboard.
///
/// A dialog that is opened over another one, or right after another one was
/// closed, takes its place: see [AppDialogRoute].
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  AppHue? hue,
  bool barrierDismissible = true,
}) async {
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return null;
  return Navigator.of(context, rootNavigator: true).push(
    AppDialogRoute<T>(
      context: context,
      builder: builder,
      hue: hue,
      barrierDismissible: barrierDismissible,
    ),
  );
}

/// Asks before something happens, and returns true only for a yes.
///
/// When it [isDestructive] the dialog is red and Enter cancels, because the
/// focus is on that button. Otherwise the focus is on the main button, and the
/// dialog has the colour of the place that opens it.
Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required Widget message,
  required String confirmLabel,
  required String cancelLabel,
  bool isDestructive = true,
}) async {
  final confirmed = await showAppDialog<bool>(
    context: context,
    hue: isDestructive ? AppPalette.of(context).red : null,
    builder: (context) => AppDialogShell(
      title: title,
      content: DefaultTextStyle(
        style: AppTextStyles.sayOf(context),
        child: message,
      ),
      actions: [
        OutlinedButton(
          autofocus: isDestructive,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          autofocus: !isDestructive,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Asks for consent, for example before another source of context is used.
///
/// Returns true only when the user opts in.
Future<bool> showAppConsentDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  required String cancelLabel,
}) {
  return showAppConfirmDialog(
    context: context,
    title: title,
    message: AppParagraph(message),
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    isDestructive: false,
  );
}
