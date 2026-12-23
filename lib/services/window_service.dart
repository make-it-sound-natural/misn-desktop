import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// What the page asks of the window around it.
///
/// `WindowChannel.swift` answers.
abstract final class WindowService {
  static const MethodChannel _channel = MethodChannel(
    MethodChannelMethods.windowChannelName,
  );
  static final Logger _log = getLogger('WindowService');

  /// Shows the window.
  ///
  /// Native keeps it invisible while the app starts, but for one second at
  /// most, so that nobody sees it empty. Later calls change nothing.
  static Future<void> show() => _invoke(MethodChannelMethods.showWindow);

  /// Moves the window with the pointer until the mouse button is up.
  static Future<void> startDrag() =>
      _invoke(MethodChannelMethods.startWindowDrag);

  /// Reports a click on a part of the page that serves as the title bar.
  ///
  /// Native knows which clicks make a double click and what macOS is set to do
  /// then.
  static Future<void> clickTitleBar() =>
      _invoke(MethodChannelMethods.clickTitleBar);

  static Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException catch (e) {
      _log.warning('Window call $method failed', e);
    } on MissingPluginException catch (e) {
      _log.warning('Window channel unavailable for $method', e);
    }
  }
}
