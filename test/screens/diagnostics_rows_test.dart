import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/advanced_section.dart';
import 'package:make_it_sound_natural/screens/settings/diagnostics_rows.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelMethods.channelName);
  final switchFinder = find.byKey(const Key('diagnosticLogs-switch'));
  final showFinder = find.byKey(const Key('diagnosticLogs-showInFinder'));
  final deleteFinder = find.byKey(const Key('diagnosticLogs-delete'));
  late List<MethodCall> methodCalls;
  late bool nativeEnabled;
  late bool enableFails;
  late bool deleteFails;
  late bool showFails;
  Completer<void>? setReply;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    methodCalls = [];
    nativeEnabled = false;
    enableFails = false;
    deleteFails = false;
    showFails = false;
    setReply = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          methodCalls.add(call);
          switch (call.method) {
            case MethodChannelMethods.getDiagnosticsEnabled:
              return nativeEnabled;
            case MethodChannelMethods.setDiagnosticsEnabled:
              if (enableFails) {
                throw PlatformException(code: 'DIAGNOSTICS_FOLDER_ERROR');
              }
              await setReply?.future;
              nativeEnabled = call.arguments as bool;
              return null;
            case MethodChannelMethods.showDiagnosticsFolder:
              if (showFails) {
                throw PlatformException(code: 'DIAGNOSTICS_FOLDER_ERROR');
              }
              return null;
            case MethodChannelMethods.deleteDiagnostics:
              if (deleteFails) {
                throw PlatformException(code: 'DIAGNOSTICS_DELETE_ERROR');
              }
              return null;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpRows(
    WidgetTester tester, {
    Widget body = const DiagnosticsSettingsRows(),
    Locale locale = const Locale('en'),
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark
            ? AppTheme.dark(menuFontSize: AppDefaults.menuFontSizeMax)
            : AppTheme.light(menuFontSize: AppDefaults.menuFontSizeMax),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: body),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the switch off and the full description', (tester) async {
    await tester.binding.setSurfaceSize(const Size(660, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpRows(tester);

    final description = find.text(
      'Saves app logs and your last 20 rewrite requests on this Mac: your '
      'text, text read from the app you type in, screenshots and the '
      "model's answers. These logs are not sent anywhere.",
    );
    final title = find.text('Diagnostic logs');
    expect(tester.widget<Switch>(switchFinder).value, isFalse);
    expect(description, findsOneWidget);
    expect(
      tester.getSize(description).height,
      greaterThan(tester.getSize(title).height),
    );
  });

  testWidgets('shows the switch on when native reports it on', (tester) async {
    nativeEnabled = true;
    await pumpRows(tester);

    expect(tester.widget<Switch>(switchFinder).value, isTrue);
  });

  testWidgets('turning the switch on enables diagnostics natively', (
    tester,
  ) async {
    final reply = Completer<void>();
    setReply = reply;
    await pumpRows(tester);

    await tester.tap(switchFinder);
    await tester.pump();
    expect(methodCalls.last.method, MethodChannelMethods.setDiagnosticsEnabled);
    expect(methodCalls.last.arguments, isTrue);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);

    reply.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(switchFinder).value, isTrue);
  });

  testWidgets(
    'a native failure leaves the switch off and shows the folder toast',
    (tester) async {
      enableFails = true;
      await pumpRows(tester);

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(switchFinder).value, isFalse);
      expect(find.text("Couldn't create the logs folder"), findsOneWidget);
      final toast = find.byType(SnackBar);
      expect(
        tester.widget<SnackBar>(toast).backgroundColor,
        AppStatusColors.of(tester.element(toast)).warning,
      );
    },
  );

  testWidgets('turning the switch off disables diagnostics natively', (
    tester,
  ) async {
    nativeEnabled = true;
    await pumpRows(tester);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(methodCalls.last.method, MethodChannelMethods.setDiagnosticsEnabled);
    expect(methodCalls.last.arguments, isFalse);
    expect(tester.widget<Switch>(switchFinder).value, isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Show in Finder asks native to open the folder', (tester) async {
    await pumpRows(tester);

    await tester.tap(showFinder);
    await tester.pumpAndSettle();

    expect(methodCalls.last.method, MethodChannelMethods.showDiagnosticsFolder);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a folder that cannot be shown gives the folder warning', (
    tester,
  ) async {
    showFails = true;
    await pumpRows(tester);

    await tester.tap(showFinder);
    await tester.pumpAndSettle();

    expect(find.text("Couldn't create the logs folder"), findsOneWidget);
    final toast = find.byType(SnackBar);
    expect(
      tester.widget<SnackBar>(toast).backgroundColor,
      AppStatusColors.of(tester.element(toast)).warning,
    );
  });

  testWidgets('Delete logs asks native to delete and confirms with a toast', (
    tester,
  ) async {
    await pumpRows(tester);

    await tester.tap(deleteFinder);
    await tester.pumpAndSettle();

    expect(methodCalls.last.method, MethodChannelMethods.deleteDiagnostics);
    expect(find.text('Logs deleted'), findsOneWidget);
    final toast = find.byType(SnackBar);
    expect(
      tester.widget<SnackBar>(toast).backgroundColor,
      AppStatusColors.of(tester.element(toast)).success,
    );
  });

  testWidgets('a failed delete warns instead of confirming', (tester) async {
    deleteFails = true;
    await pumpRows(tester);

    await tester.tap(deleteFinder);
    await tester.pumpAndSettle();

    expect(methodCalls.last.method, MethodChannelMethods.deleteDiagnostics);
    expect(find.text('Logs deleted'), findsNothing);
    expect(find.text("Couldn't delete the logs"), findsOneWidget);
    final toast = find.byType(SnackBar);
    expect(
      tester.widget<SnackBar>(toast).backgroundColor,
      AppStatusColors.of(tester.element(toast)).warning,
    );
  });

  testWidgets(
    'Advanced section lists the diagnostics rows after Custom prompt',
    (tester) async {
      await pumpRows(tester, body: const AdvancedSettingsSection());

      final prompt = tester.getTopLeft(find.text('Custom Prompt'));
      final diagnostics = tester.getTopLeft(find.text('Diagnostic logs'));
      final files = tester.getTopLeft(find.text('Log files'));
      expect(diagnostics.dy, greaterThan(prompt.dy));
      expect(files.dy, greaterThan(diagnostics.dy));
    },
  );

  for (final locale in AppLocalizations.supportedLocales) {
    for (final dark in [false, true]) {
      testWidgets('diagnostics rows fit $locale, dark=$dark, large text', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(660, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await pumpRows(tester, locale: locale, dark: dark);

        final context = tester.element(find.byType(DiagnosticsSettingsRows));
        final l10n = AppLocalizations.of(context)!;
        expect(find.text(l10n.diagnosticLogsDescription), findsOneWidget);
        expect(
          find.widgetWithText(TextButton, l10n.showInFinder),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(TextButton, l10n.deleteLogs),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
