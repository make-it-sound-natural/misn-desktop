import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The lists of System Settings that the app opens for the two permissions.
const String accessibilityList =
    'x-apple.systempreferences:com.apple.preference.security'
    '?Privacy_Accessibility';

/// See [accessibilityList].
const String screenRecordingList =
    'x-apple.systempreferences:com.apple.preference.security'
    '?Privacy_ScreenCapture';

/// Stands in for `url_launcher`: remembers what Dart opens and answers it.
class UrlLauncherStub {
  /// Takes the place of the plugin until the test is over.
  UrlLauncherStub() {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async {
            final arguments = call.arguments as Map<Object?, Object?>;
            launched.add(arguments['url']! as String);
            return answer();
          });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  /// The addresses that Dart has asked for.
  final List<String> launched = [];

  /// What the next launch answers, or throws.
  Object? Function() answer = () => true;
}
