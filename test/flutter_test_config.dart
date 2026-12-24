import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';

/// Runs before every test file.
///
/// Widget tests draw text with a font of squares, almost twice as wide as the
/// one the app brings along. With the real font the tests see the same line
/// breaks and the same free space as a user does.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader(AppFonts.family);
  for (final weight in ['Regular', 'Medium', 'SemiBold']) {
    final file = File('assets/fonts/Rubik-$weight.ttf');
    loader.addFont(file.readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
  await testMain();
}
