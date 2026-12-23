import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';

/// The caps of a shortcut that is written as one word, for example `⌘⇧J`.
class AppKbdChip extends StatelessWidget {
  /// Creates the caps of [label].
  const AppKbdChip(this.label, {super.key});

  /// Shortcut text.
  final String label;

  @override
  Widget build(BuildContext context) =>
      AppKeyCaps(keys: AppKeyCaps.keysOf(label));
}
