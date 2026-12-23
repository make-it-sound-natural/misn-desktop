import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/native_ui_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_side_stub.dart';

void main() {
  final platform =
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  late NativeSideStub native;
  late AppearanceController appearance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    native = NativeSideStub();
    appearance = AppearanceController();
    addTearDown(appearance.dispose);
  });

  Future<void> start() async {
    final sync = NativeUiSync(appearance: appearance);
    addTearDown(sync.stop);
    await sync.start();
  }

  /// Chooses the languages of macOS.
  void speak(List<Locale> locales) {
    platform.localesTestValue = locales;
    addTearDown(platform.clearLocalesTestValue);
  }

  String? wordFor(String name) =>
      (native.argumentsOf(MethodChannelMethods.setBubbleTexts).last! as Map)
          .cast<String, String>()[name];

  test('sends the saved theme and text size before it is done', () async {
    await appearance.setThemeMode(AppearanceThemeMode.dark);
    await appearance.setMenuFontSize(20);

    await start();

    expect(native.argumentsOf(MethodChannelMethods.setAppearance), [
      {'theme': 'dark', 'textScale': 20 / 14},
    ]);
  });

  test('sends a change once, and only what macOS draws with', () async {
    await start();
    native.calls.clear();

    await appearance.setThemeMode(AppearanceThemeMode.light);
    await appearance.setMenuFontSize(16);
    await appearance.setEditorFontSize(20);

    expect(native.argumentsOf(MethodChannelMethods.setAppearance), [
      {'theme': 'light', 'textScale': 1.0},
      {'theme': 'light', 'textScale': 16 / 14},
    ]);
  });

  test('gives the bubble the words of the language of the app', () async {
    speak(const [Locale('ru', 'RU')]);

    await start();

    expect(wordFor('Formal'), 'Формальный');
    expect(wordFor('copied'), 'Не заменилось, текст скопирован');
  });

  test('sends the words again when macOS speaks another language', () async {
    speak(const [Locale('ru', 'RU')]);
    await start();

    // Danish is not there, so the window speaks the second one too.
    speak(const [Locale('da'), Locale('de', 'AT')]);
    await pumpEventQueue();

    expect(wordFor('done'), 'Fertig');
  });

  test('is quiet after it was stopped', () async {
    final sync = NativeUiSync(appearance: appearance);
    await sync.start();
    sync.stop();
    native.calls.clear();

    await appearance.setThemeMode(AppearanceThemeMode.dark);
    speak(const [Locale('fr')]);
    await pumpEventQueue();

    expect(native.calls, isEmpty);
  });
}
