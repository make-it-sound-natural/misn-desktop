import 'dart:convert';
import 'dart:io';

import 'l10n_rules.dart';

void main() {
  final template = _read(File('lib/l10n/app_en.arb'));
  final files = [
    for (final file in Directory('lib/l10n').listSync())
      if (file is File && file.path.endsWith('.arb')) file,
  ]..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final arb = _read(file);
    final problems = findProblems(
      arb,
      template: template,
      locale: arb['@@locale']! as String,
    );
    if (problems.isEmpty) continue;
    exitCode = 1;
    stderr.writeln('${file.path}:');
    problems.forEach(
      (rule, names) => stderr.writeln('  $rule: ${names.join(', ')}'),
    );
  }
}

Map<String, Object?> _read(File file) =>
    jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
