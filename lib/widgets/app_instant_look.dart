import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// Shows a new theme and a new text size at once.
///
/// They change every part of the screen. If each part took its own time for
/// that, a button would still be light while the page is dark already. So
/// nothing below moves in the frame in which one of them changes.
class AppInstantLook extends StatefulWidget {
  /// Watches the theme and the text size for [child].
  const AppInstantLook({required this.child, super.key});

  /// Everything that changes at once.
  final Widget child;

  @override
  State<AppInstantLook> createState() => _AppInstantLookState();
}

class _AppInstantLookState extends State<AppInstantLook> {
  (bool isDark, double scale)? _look;

  /// Whether the look has changed in this frame.
  bool _isNew = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final look = (
      AppPalette.of(context).isDark,
      AppTextStyles.scaleOf(context),
    );
    _isNew = _look != null && _look != look;
    _look = look;
    if (!_isNew) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _isNew = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: media.disableAnimations || _isNew,
      ),
      child: widget.child,
    );
  }
}
