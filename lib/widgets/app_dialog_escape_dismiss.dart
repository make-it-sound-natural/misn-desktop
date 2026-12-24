import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Adds a consistent Escape-to-cancel behavior to app dialogs.
class AppDialogEscapeDismiss extends StatelessWidget {
  /// Creates an Escape dismissal wrapper.
  const AppDialogEscapeDismiss({
    required this.child,
    this.enabled = true,
    super.key,
  });

  /// Wrapped dialog widget.
  final Widget child;

  /// Whether Escape should dismiss the dialog.
  final bool enabled;

  bool _dismiss(BuildContext context) {
    if (!enabled) return false;
    final navigator = Navigator.of(context);
    if (!navigator.canPop()) return false;
    navigator.pop();
    return true;
  }

  // The tree has the same shape whether it is enabled or not. Otherwise the
  // whole dialog would start anew when that changes.
  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        if (enabled)
          const SingleActivator(LogicalKeyboardKey.escape):
              const DismissIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          if (enabled)
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                _dismiss(context);
                return null;
              },
            ),
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent ||
                event.logicalKey != LogicalKeyboardKey.escape) {
              return KeyEventResult.ignored;
            }
            return _dismiss(context)
                ? KeyEventResult.handled
                : KeyEventResult.ignored;
          },
          child: child,
        ),
      ),
    );
  }
}
