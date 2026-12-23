import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';

/// How far the recording of a new shortcut is.
enum ShortcutRecordingState {
  /// It waits for the first key.
  idle,

  /// Keys are held down.
  recording,

  /// The keys are released, and they can be a shortcut.
  valid,

  /// The keys are released, but ⌘ or ⌃ is missing, or a key besides them.
  invalid,

  /// Native is asked whether the shortcut can be used.
  validating,

  /// It cannot be used, see [ShortcutRecording.takenBy].
  refused,
}

typedef _Record = ({
  ShortcutRecordingState state,
  String shortcut,
  String? takenBy,
});

/// Makes a shortcut out of the keys that are pressed.
///
/// It grows with every key that goes down and stays as it is while the keys
/// are released one after the other.
class ShortcutRecording extends ChangeNotifier {
  static const _Record _nothing = (
    state: ShortcutRecordingState.idle,
    shortcut: '',
    takenBy: null,
  );

  _Record _now = _nothing;

  /// What was there before the first key of this recording.
  _Record _before = _nothing;

  /// The names that the keys have in a saved shortcut, as native tells them. A
  /// key that is missing cannot be a part of one.
  Map<PhysicalKeyboardKey, String> keyNames = const {};

  /// The keys that are held down with their names. A modifier has none.
  final Map<PhysicalKeyboardKey, String?> _held = {};

  /// Whether native knows the key besides the modifiers.
  bool _isKeyKnown = false;

  /// How far the recording is.
  ShortcutRecordingState get state => _now.state;

  /// The keys as they are saved, for example `cmd+shift+k`. Empty before the
  /// first key.
  String get shortcut => _now.shortcut;

  /// What already uses a refused shortcut, as native calls it. Null when the
  /// shortcut cannot be used for another reason.
  String? get takenBy => _now.takenBy;

  /// Takes a key that was pressed or released.
  void onKey(KeyEvent event) {
    if (state == ShortcutRecordingState.validating) return;
    switch (event) {
      case KeyDownEvent():
        _press(event);
      case KeyUpEvent():
        _release(event);
      case _:
        break;
    }
  }

  void _press(KeyDownEvent event) {
    if (state != ShortcutRecordingState.recording) {
      _before = _now;
      _held.clear();
    }
    _held[event.physicalKey] = _nameOf(event);
    final key = _held.entries.where((key) => key.value != null).lastOrNull;
    _isKeyKnown = keyNames.containsKey(key?.key);
    _become((
      state: ShortcutRecordingState.recording,
      shortcut: ShortcutFormatter.shortcutToString(
        HardwareKeyboard.instance,
        key?.value,
      ),
      takenBy: null,
    ));
  }

  /// A key without a name is shown as Flutter calls it. That word is never
  /// saved: on many keyboards native would find it on another key.
  String? _nameOf(KeyDownEvent event) {
    final key = event.logicalKey;
    if (ShortcutFormatter.isModifier(key)) return null;
    return keyNames[event.physicalKey] ?? key.keyLabel.toLowerCase();
  }

  void _release(KeyUpEvent event) {
    _held.remove(event.physicalKey);
    if (state != ShortcutRecordingState.recording || _held.isNotEmpty) return;
    if (!ShortcutFormatter.validateShortcutStructure(shortcut)) {
      _goTo(ShortcutRecordingState.invalid);
    } else if (_isKeyKnown) {
      _goTo(ShortcutRecordingState.valid);
    } else {
      refuse(takenBy: null);
    }
  }

  /// Forgets the keys that are held down, and goes back to what was recorded
  /// before them.
  void abandon() {
    if (state == ShortcutRecordingState.recording) _become(_before);
  }

  /// Forgets everything.
  void clear() => _become(_nothing);

  /// The shortcut is being checked now.
  void validate() => _goTo(ShortcutRecordingState.validating);

  /// The shortcut cannot be used.
  void refuse({required String? takenBy}) => _become((
    state: ShortcutRecordingState.refused,
    shortcut: shortcut,
    takenBy: takenBy,
  ));

  void _goTo(ShortcutRecordingState state) =>
      _become((state: state, shortcut: shortcut, takenBy: null));

  void _become(_Record next) {
    _now = next;
    notifyListeners();
  }
}
