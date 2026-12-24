import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything that VoiceOver finds on the screen, one thing after the other.
List<SemanticsData> spokenOn(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.getSemanticsData(),
];

/// What can be pressed but has no name. macOS is not told the tooltip, which
/// is here only to find the button.
List<String> namelessOn(WidgetTester tester) => [
  for (final it in spokenOn(tester))
    if (it.hasAction(SemanticsAction.tap) &&
        !it.flagsCollection.isTextField &&
        it.label.isEmpty)
      'tooltip "${it.tooltip}", value "${it.value}", at ${it.rect}',
];
