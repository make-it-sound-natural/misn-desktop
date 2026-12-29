import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/out_of_reach.dart';

/// A button at the bottom of an [OnboardingPage].
@immutable
class OnboardingAction {
  /// Creates a button.
  const OnboardingAction({
    required this.key,
    required this.label,
    required this.onPressed,
  });

  /// Key of the button.
  final Key key;

  /// What it does, in one to three words.
  final String label;

  /// Does it.
  final VoidCallback onPressed;
}

/// The words and the buttons of one step.
///
/// The buttons always stand at the bottom of the window. The words stand below
/// the header with some space above them. When they need more room they take
/// this space first and scroll then. In a low window the space scrolls away
/// with them, so that nothing jumps when another line comes.
class OnboardingPage extends StatefulWidget {
  /// Creates the page of a step.
  const OnboardingPage({
    required this.title,
    required this.description,
    required this.mainAction,
    required this.mainFocus,
    super.key,
    this.details = const [],
    this.quietAction,
    this.notice,
    this.answer,
    this.hasMuchToSay = false,
    this.isDone = false,
  });

  /// The title. It gets its style from the page.
  final Widget title;

  /// The first paragraph.
  final String description;

  /// What stands below it.
  final List<Widget> details;

  /// Goes on.
  final OnboardingAction mainAction;

  /// Focus of the button that goes on.
  final FocusNode mainFocus;

  /// The way around this step.
  final OnboardingAction? quietAction;

  /// What the user accepts by going on. It stands below the buttons.
  final Widget? notice;

  /// What the user has been told at the end of the words. In a small window
  /// the words scroll there when it changes, or nobody would see it.
  final Object? answer;

  /// Whether the words get smaller and move closer together in a low window.
  final bool hasMuchToSay;

  /// Whether there is nothing left to do here. The buttons go away then.
  final bool isDone;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final ScrollController _scrolling = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.answer != null) _showAnswer(isFirst: true);
  }

  @override
  void didUpdateWidget(OnboardingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.answer != null && widget.answer != oldWidget.answer) {
      _showAnswer(isFirst: false);
    }
  }

  @override
  void dispose() {
    _scrolling.dispose();
    super.dispose();
  }

  void _showAnswer({required bool isFirst}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final end = _scrolling.position.maxScrollExtent;
      if (isFirst || AppMotion.isReduced(context)) {
        _scrolling.jumpTo(end);
      } else {
        unawaited(
          _scrolling.animateTo(
            end,
            duration: AppMotion.move,
            curve: AppMotion.curve,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final measures = OnboardingMeasures.of(context);
    final savesRoom = widget.hasMuchToSay && measures.isLow;
    // With it Page Down scrolls the words from the buttons too.
    return PrimaryScrollController(
      controller: _scrolling,
      child: CustomMultiChildLayout(
        delegate: _PageLayout(
          space: savesRoom ? 0 : measures.space,
        ),
        children: [
          LayoutId(
            id: _Part.words,
            child: AppScrollEdges(
              child: CustomScrollView(
                controller: _scrolling,
                shrinkWrap: true,
                physics: AppMotion.isReduced(context)
                    ? null
                    : const _SlidingBackPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      OnboardingMeasures.overhang,
                      6 + (savesRoom ? measures.lowSpace : 0),
                      OnboardingMeasures.overhang,
                      6,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _Words(widget, savesRoom: savesRoom),
                    ),
                  ),
                ],
              ),
            ),
          ),
          LayoutId(
            id: _Part.buttons,
            child: OnboardingFarewell(
              isGone: widget.isDone,
              child: _Buttons(widget),
            ),
          ),
        ],
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words(this.page, {required this.savesRoom});

  final OnboardingPage page;
  final bool savesRoom;

  @override
  Widget build(BuildContext context) {
    final measures = OnboardingMeasures.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: savesRoom ? 14 : 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: savesRoom ? 10 : 16,
          children: [
            Semantics(
              header: true,
              child: DefaultTextStyle.merge(
                style: AppTextStyles.pageTitleOf(context).copyWith(
                  fontSize: savesRoom
                      ? measures.lowTitleSize
                      : measures.titleSize,
                  height: 1.18,
                  color: AppHueScope.of(context).ink,
                ),
                child: page.title,
              ),
            ),
            AppParagraph(
              page.description,
              style: AppTextStyles.bodyOf(context).copyWith(
                fontSize: savesRoom ? measures.lowLeadSize : measures.leadSize,
              ),
            ),
          ],
        ),
        ...page.details,
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons(this.page);

  final OnboardingPage page;

  static const double _quietPadding = 13;

  static ButtonStyle _style(double padding) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: padding, vertical: 7),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The words of the quiet button begin where all other words begin when
      // it stands in a line of its own.
      padding: const EdgeInsetsDirectional.only(
        start: OnboardingMeasures.overhang - _quietPadding,
        end: OnboardingMeasures.overhang,
        top: 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: _quietPadding),
                child: FilledButton(
                  key: page.mainAction.key,
                  focusNode: page.mainFocus,
                  style: _style(
                    OnboardingMeasures.of(context).mainButtonPadding,
                  ),
                  onPressed: page.mainAction.onPressed,
                  child: Text(page.mainAction.label),
                ),
              ),
              if (page.quietAction case final action?)
                TextButton(
                  key: action.key,
                  style: _style(_quietPadding),
                  onPressed: action.onPressed,
                  child: Text(action.label),
                ),
            ],
          ),
          if (page.notice case final notice?)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: _quietPadding,
                top: 12,
              ),
              child: notice,
            ),
        ],
      ),
    );
  }
}

/// Fades buttons out that have nothing more to do. They keep their room.
class OnboardingFarewell extends StatelessWidget {
  /// Creates a place for the buttons in [child].
  const OnboardingFarewell({
    required this.isGone,
    required this.child,
    super.key,
  });

  /// Whether the buttons are not needed any more.
  final bool isGone;

  /// One or more buttons.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return OutOfReach(
      isOut: isGone,
      child: AnimatedOpacity(
        opacity: isGone ? 0 : 1,
        duration: AppMotion.of(context, AppMotion.fade),
        curve: Curves.ease,
        child: child,
      ),
    );
  }
}

enum _Part { words, buttons }

class _PageLayout extends MultiChildLayoutDelegate {
  _PageLayout({required this.space});

  /// Space above the words. They take it before they scroll.
  final double space;

  @override
  void performLayout(Size size) {
    BoxConstraints upTo(double height) => BoxConstraints(
      minWidth: size.width,
      maxWidth: size.width,
      maxHeight: height,
    );
    final buttons = layoutChild(_Part.buttons, upTo(size.height));
    final room = math.max<double>(0, size.height - buttons.height);
    final words = layoutChild(_Part.words, upTo(room));
    positionChild(
      _Part.words,
      Offset(0, math.min(space, room - words.height)),
    );
    positionChild(_Part.buttons, Offset(0, size.height - buttons.height));
  }

  @override
  bool shouldRelayout(_PageLayout oldDelegate) => oldDelegate.space != space;
}

/// When the words get shorter while they are scrolled, they slide to their new
/// end. Otherwise the control that has just been clicked would jump away.
class _SlidingBackPhysics extends ScrollPhysics {
  const _SlidingBackPhysics({super.parent});

  @override
  _SlidingBackPhysics applyTo(ScrollPhysics? ancestor) =>
      _SlidingBackPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final isResized =
        oldPosition.viewportDimension != newPosition.viewportDimension;
    return isResized
        ? super.adjustPositionForNewDimensions(
            oldPosition: oldPosition,
            newPosition: newPosition,
            isScrolling: isScrolling,
            velocity: velocity,
          )
        : newPosition.pixels;
  }
}
