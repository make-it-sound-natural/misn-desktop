import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Keeps the saved settings, and holds back every write from the first one
/// that [from] picks until [release].
class HeldWrites extends InMemorySharedPreferencesStore {
  HeldWrites._(this.from) : super.empty();

  /// Takes the place of the store until the test ends.
  factory HeldWrites.install({required bool Function(String key) from}) {
    final usual = SharedPreferencesStorePlatform.instance;
    addTearDown(() => SharedPreferencesStorePlatform.instance = usual);
    return SharedPreferencesStorePlatform.instance = HeldWrites._(from);
  }

  /// Whether holding begins with the write of this key.
  final bool Function(String key) from;
  final _released = Completer<void>();

  /// Whether a write waits.
  bool isHolding = false;

  /// Lets all writes through.
  void release() => _released.complete();

  Future<void> _wait(String key) async {
    isHolding = isHolding || from(key);
    if (isHolding) await _released.future;
  }

  @override
  Future<bool> remove(String key) async {
    await _wait(key);
    return super.remove(key);
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    await _wait(key);
    return super.setValue(valueType, key, value);
  }
}
