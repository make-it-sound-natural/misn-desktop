import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';

/// Sets up logging for the entire application.
/// Logs will continue to be printed to the console. On macOS each record
/// is also forwarded to the native side, which writes it to the app log.
/// The subscription lets a test stop the listener it started.
StreamSubscription<LogRecord> setupLogging() {
  const channel = MethodChannel(MethodChannelMethods.channelName);
  Logger.root.level = Level.ALL;
  return Logger.root.onRecord.listen((record) {
    // Format: [LEVEL] ClassName: Message
    final message =
        '[${record.level.name}] ${record.loggerName}: ${record.message}';

    // Print to console (this will still show in debug mode)
    developer.log(
      record.message,
      time: record.time,
      sequenceNumber: record.sequenceNumber,
      level: record.level.value,
      name: record.loggerName,
      error: record.error,
      stackTrace: record.stackTrace,
    );

    // Also print to stderr for visibility in all environments
    // ignore: avoid_print
    print(message);

    if (defaultTargetPlatform == TargetPlatform.macOS) {
      unawaited(
        channel
            .invokeMethod<void>(MethodChannelMethods.appendLog, {
              'logger': record.loggerName,
              'message': '[${record.level.name}] ${record.message}',
            })
            .catchError((Object error) {
              // Logging this error would feed a broken channel its own failure.
            }),
      );
    }
  });
}

/// Gets a logger for the specified name (typically class name).
Logger getLogger(String name) {
  return Logger(name);
}
