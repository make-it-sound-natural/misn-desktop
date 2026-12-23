import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';

/// Whether the user has asked macOS for less motion.
///
/// Flutter does not pass this setting on in macOS, so our native side does.
class MotionPreference extends ValueNotifier<bool> {
  /// Creates the preference. It is false until [load] has asked macOS.
  MotionPreference({ShortcutService? shortcutService})
    : _service = shortcutService ?? ShortcutService(),
      super(false) {
    _changes = _service.reduceMotionStream.listen(
      (isReduced) => value = isReduced,
    );
  }

  final ShortcutService _service;
  late final StreamSubscription<bool> _changes;

  /// Asks macOS. Later changes come by themselves.
  Future<void> load() async => value = await _service.getReduceMotion();

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }
}
