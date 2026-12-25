import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_menu_row.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/menu_place.dart';

export 'package:make_it_sound_natural/widgets/app_menu_row.dart'
    show AppMenuEntry, AppMenuHeading, AppMenuItem, AppMenuRow;

/// Opens a menu beside the button whose [context] this is.
///
/// Completes with the chosen value, or with null when the menu was closed
/// without a choice. Then the focus is back where it was before, so the button
/// should have it when it calls this.
///
/// [semanticLabel] says what is chosen here. The menu is [width] wide, by
/// default at least as wide as the button. With [alignsEnd] the ends of both
/// are in line, not the starts.
Future<T?> showAppMenu<T>({
  required BuildContext context,
  required List<AppMenuEntry<T>> entries,
  required String semanticLabel,
  T? selected,
  double? width,
  bool alignsEnd = false,
}) {
  final isRtl = Directionality.of(context) == TextDirection.rtl;
  return Navigator.of(context).push(
    _MenuRoute<T>(
      button: context.findRenderObject()! as RenderBox,
      below: Focus.maybeOf(context, scopeOk: true, createDependency: false),
      entries: entries,
      semanticLabel: semanticLabel,
      selected: selected,
      width: width,
      alignsRight: alignsEnd != isRtl,
      transitionDuration: AppMotion.of(
        context,
        const Duration(milliseconds: 140),
      ),
      barrierLabel: MaterialLocalizations.of(context).menuDismissLabel,
    ),
  );
}

/// Closes the menu above the page of [context] if one is open. Nothing is
/// chosen in it.
void closeAppMenu(BuildContext context) =>
    Navigator.of(context).popUntil((route) => route is! _MenuRoute);

class _MenuRoute<T> extends PopupRoute<T> {
  _MenuRoute({
    required this.button,
    required this.below,
    required this.entries,
    required this.semanticLabel,
    required this.selected,
    required this.width,
    required this.alignsRight,
    required this.transitionDuration,
    required this.barrierLabel,
  });

  final RenderBox button;

  /// Where the button stands among what can have the focus.
  final FocusNode? below;
  final List<AppMenuEntry<T>> entries;
  final String semanticLabel;
  final T? selected;
  final double? width;
  final bool alignsRight;

  @override
  final Duration transitionDuration;

  /// The menu is gone at once: now what was chosen counts.
  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  void close() {
    if (isActive) navigator?.removeRoute(this);
  }

  /// A press outside closes the menu and still reaches what lies there, so one
  /// click is enough to go on.
  @override
  Widget buildModalBarrier() => BlockSemantics(
    child: Semantics(
      label: barrierLabel,
      onTap: close,
      onDismiss: close,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => close(),
        child: const SizedBox.expand(),
      ),
    ),
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _Menu<T>(route: this);
}

class _Menu<T> extends StatefulWidget {
  const _Menu({required this.route});

  final _MenuRoute<T> route;

  @override
  State<_Menu<T>> createState() => _MenuState<T>();
}

class _MenuState<T> extends State<_Menu<T>> {
  static const Duration _typingPause = Duration(milliseconds: 700);

  late final List<AppMenuEntry<T>> _entries = widget.route.entries;
  late final List<GlobalKey> _keys = [for (final _ in _entries) GlobalKey()];

  /// Where the choices stand among the entries.
  late final List<int> _choices = [
    for (final (i, entry) in _entries.indexed)
      if (entry is AppMenuItem<T>) i,
  ];

  /// Index in [_choices] of the row that Enter chooses, or -1. The pointer and
  /// the arrow keys share it, so there is never more than one.
  late int _active = _choices.indexWhere(
    (at) => _itemAt(at).value == widget.route.selected,
  );

  /// As a menu of macOS, it does not wait for somebody who has gone to another
  /// app.
  late final AppLifecycleListener _app;

  final AppScrollController _scroll = AppScrollController();
  Rect _button = Rect.zero;
  bool _isPlaced = false;
  String _typed = '';
  Timer? _typingTimer;

  AppMenuItem<T> _itemAt(int entry) => _entries[entry] as AppMenuItem<T>;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onInactive: widget.route.close);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reveal();
      setState(() => _isPlaced = true);
      _followButton();
    });
  }

  @override
  void dispose() {
    _app.dispose();
    _typingTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the menu beside its button while the page below moves, and closes it
  /// when the button goes away. It only looks after frames that are drawn
  /// anyway.
  void _followButton() {
    if (!mounted) return;
    final now = _findButton();
    if (now == null) return widget.route.close();
    if (now != _button) setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _followButton());
  }

  /// The place of the button in the window, or null when it is gone.
  Rect? _findButton() {
    final button = widget.route.button;
    if (!button.attached || !button.hasSize) return null;
    final window = Navigator.of(context).overlay?.context.findRenderObject();
    return MatrixUtils.transformRect(
      button.getTransformTo(window),
      Offset.zero & button.size,
    );
  }

  void _activate(int choice) {
    if (choice != _active) setState(() => _active = choice);
  }

  /// Goes to a row with the keyboard: it may have to scroll there.
  void _goTo(int choice) {
    _activate(choice);
    _reveal();
  }

  /// Scrolls until the active row is clear of the faded edges.
  void _reveal() {
    if (_active < 0 || !_scroll.hasClients) return;
    final last = _choices[_active];
    // A title is shown together with its first choice.
    final hasTitle = last > 0 && _entries[last - 1] is AppMenuHeading<T>;
    final top = _keys[hasTitle ? last - 1 : last].currentContext;
    final bottom = _keys[last].currentContext;
    if (top == null || bottom == null) return;
    final row = bottom.findRenderObject()!;
    final viewport = RenderAbstractViewport.of(row);
    final highest = viewport.getOffsetToReveal(top.findRenderObject()!, 0);
    final lowest = viewport.getOffsetToReveal(row, 1);
    final position = _scroll.position;
    final wanted = math.min(
      math.max(position.pixels, lowest.offset + AppScrollEdges.below),
      highest.offset - AppScrollEdges.above,
    );
    _scroll.jumpTo(
      wanted.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  void _pick(int choice) =>
      Navigator.of(context).pop(_itemAt(_choices[choice]).value);

  /// With ⌘ a key is not meant for the menu. What lies below may know it, and
  /// then the menu is in its way.
  KeyEventResult _leaveToPage(FocusNode menu, KeyEvent event) {
    // They get the key anyway when nobody has a use for it.
    final others = menu.ancestors.toSet();
    for (
      var node = widget.route.below;
      node != null && !others.contains(node);
      node = node.parent
    ) {
      final result = node.onKeyEvent?.call(node, event);
      if (result == null || result == KeyEventResult.ignored) continue;
      widget.route.close();
      return result;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final last = _choices.length - 1;
    final to = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => math.min(last, _active + 1),
      LogicalKeyboardKey.arrowUp => math.max(0, _active - 1),
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => last,
      _ => null,
    };
    if (to != null) {
      if (last >= 0) _goTo(to);
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isMetaPressed) {
      return _leaveToPage(node, event);
    }
    // The key that has opened the menu may still be held. It chooses nothing.
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.space:
        final keyboard = HardwareKeyboard.instance;
        final isOther = keyboard.isAltPressed || keyboard.isControlPressed;
        if (_active >= 0 && !isOther) _pick(_active);
      case LogicalKeyboardKey.tab || LogicalKeyboardKey.escape:
        widget.route.close();
      default:
        return _type(event.character);
    }
    return KeyEventResult.handled;
  }

  /// Goes to the first row that begins with the letters typed so far.
  KeyEventResult _type(String? letter) {
    final keyboard = HardwareKeyboard.instance;
    if (letter == null || letter.isEmpty || keyboard.isControlPressed) {
      return KeyEventResult.ignored;
    }
    _typed += letter.toLowerCase();
    _typingTimer?.cancel();
    _typingTimer = Timer(_typingPause, () => _typed = '');
    final found = _choices.indexWhere(
      (at) => _itemAt(at).label.toLowerCase().startsWith(_typed),
    );
    if (found >= 0) _goTo(found);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    // The page below is laid out before the menu. So the button already stands
    // where this frame shows it.
    return LayoutBuilder(
      builder: (context, _) {
        _button = _findButton() ?? _button;
        return Stack(
          children: [
            // A press on the button itself only closes the menu. Should it
            // reach the button, the menu would open again.
            Positioned.fromRect(
              rect: _button,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => route.close(),
              ),
            ),
            Positioned.fill(
              child: MenuPlace(
                button: _button,
                width: route.width,
                alignsRight: route.alignsRight,
                child: _MenuPanel(
                  // Before the first frame nobody knows how far the menu has to
                  // scroll.
                  animation: _isPlaced
                      ? route.animation!
                      : kAlwaysDismissedAnimation,
                  semanticLabel: route.semanticLabel,
                  scroll: _scroll,
                  onKey: _onKey,
                  children: [
                    for (final (i, entry) in _entries.indexed)
                      KeyedSubtree(key: _keys[i], child: _line(i, entry)),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _line(int at, AppMenuEntry<T> entry) {
    switch (entry) {
      case AppMenuHeading<T>():
        return AppMenuTitle(entry.label);
      case AppMenuItem<T>():
        final choice = _choices.indexOf(at);
        return AppMenuRow<T>(
          item: entry,
          isChosen: entry.value == widget.route.selected,
          isActive: choice == _active,
          onPointer: () => _activate(choice),
          onPick: () => _pick(choice),
        );
    }
  }
}

/// The box of a menu. It grows a little while it appears.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({
    required this.animation,
    required this.semanticLabel,
    required this.scroll,
    required this.onKey,
    required this.children,
  });

  final Animation<double> animation;
  final String semanticLabel;
  final AppScrollController scroll;
  final FocusOnKeyEventCallback onKey;
  final List<Widget> children;

  static final BorderRadius _corners = BorderRadius.circular(20);

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final shown = animation.drive(CurveTween(curve: AppMotion.curve));
    return FadeTransition(
      opacity: shown,
      child: ScaleTransition(
        scale: shown.drive(Tween(begin: 0.96, end: 1)),
        child: Semantics(
          role: SemanticsRole.menu,
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: semanticLabel,
          child: Focus(
            autofocus: true,
            includeSemantics: false,
            onKeyEvent: onKey,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.menu,
                borderRadius: _corners,
                boxShadow: palette.shadows,
              ),
              child: ClipRRect(
                borderRadius: _corners,
                child: AppScrollEdges(
                  child: AppScrollView(
                    controller: scroll,
                    padding: const EdgeInsets.all(6),
                    child: DefaultTextStyle(
                      style: AppTextStyles.bodyOf(context),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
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
