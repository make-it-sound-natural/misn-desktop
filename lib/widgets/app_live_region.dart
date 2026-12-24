import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Lets VoiceOver say a [message] that has come on the screen by itself.
///
/// An urgent one interrupts what is being said, any other waits for its turn.
void announce(BuildContext context, String message, {bool isUrgent = false}) {
  if (!SemanticsBinding.instance.semanticsEnabled) return;
  unawaited(
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      Directionality.of(context),
      assertiveness: isUrgent ? Assertiveness.assertive : Assertiveness.polite,
    ),
  );
}

/// Words that change by themselves. Screen readers say the new ones.
///
/// [Semantics.properties] have a flag for this, but Flutter hands it over to no
/// screen reader on macOS.
class AppLiveRegion extends StatefulWidget {
  /// Something that must not be missed: said as soon as it appears, and in the
  /// middle of other words.
  const AppLiveRegion.alert({
    required this.message,
    required this.child,
    super.key,
  }) : _isAlert = true;

  /// How something goes on: said when it changes, after other words.
  const AppLiveRegion.status({
    required this.message,
    required this.child,
    super.key,
  }) : _isAlert = false;

  /// What is said. Null while there is nothing to say.
  final String? message;

  /// What shows the words.
  final Widget child;

  final bool _isAlert;

  @override
  State<AppLiveRegion> createState() => _AppLiveRegionState();
}

class _AppLiveRegionState extends State<AppLiveRegion> {
  late String? _said = widget._isAlert ? null : widget.message;

  void _sayWhatIsNew() {
    final message = widget.message;
    if (message == _said) return;
    _said = message;
    if (message != null) {
      announce(context, message, isUrgent: widget._isAlert);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sayWhatIsNew();
  }

  @override
  void didUpdateWidget(AppLiveRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sayWhatIsNew();
  }

  @override
  Widget build(BuildContext context) {
    final hasWords = widget.message != null;
    return Semantics(
      container: hasWords,
      liveRegion: hasWords,
      child: widget.child,
    );
  }
}
