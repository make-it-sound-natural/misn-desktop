import 'dart:async';

import 'package:flutter/widgets.dart';

/// Lets a movement end that would go on for as long as nothing happens.
///
/// A pointer that somebody has left on a control, or a menu that stays open, is
/// no reason to draw for hours.
mixin Patience<T extends StatefulWidget> on State<T> {
  /// How long a movement goes on after the last [wake].
  static const Duration limit = Duration(seconds: 10);

  Timer? _timer;
  bool _isAwake = false;

  /// Whether something has happened a short time ago.
  bool get isAwake => _isAwake;

  /// Something has happened.
  void wake() {
    _timer?.cancel();
    _timer = Timer(limit, () => setState(() => _isAwake = false));
    if (!_isAwake) setState(() => _isAwake = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
