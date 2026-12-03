import 'package:edmn_customer/src/common/screen_protect.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-SCREEN-PROTECT-01 — SecureScreen drives the native channel on mount/dispose,
/// reference-counts nested protected widgets, and shows the owner's warning on an iOS screenshot.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('edmn/screen_protect');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    ScreenProtect.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    ScreenProtect.reset();
  });

  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('secure on mount, unsecure on dispose', (tester) async {
    await tester.pumpWidget(host(const SecureScreen(child: Text('secret'))));
    await tester.pump();
    expect(calls, ['secure']);

    await tester.pumpWidget(host(const Text('plain')));
    await tester.pump();
    expect(calls, ['secure', 'unsecure']);
  });

  testWidgets('nested protected widgets are reference-counted', (tester) async {
    await tester.pumpWidget(
      host(
        const SecureScreen(
          child: Column(children: [SecureScreen(child: Text('inner')), Text('outer')]),
        ),
      ),
    );
    await tester.pump();
    expect(calls, ['secure']);

    // Removing the inner one keeps protection on.
    await tester.pumpWidget(host(const SecureScreen(child: Text('outer'))));
    await tester.pump();
    expect(calls, ['secure']);

    // Removing the last one lifts it.
    await tester.pumpWidget(host(const Text('plain')));
    await tester.pump();
    expect(calls, ['secure', 'unsecure']);
  });

  testWidgets('protected widget registers the screenshot callback and shows the owner warning', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ar'),
        supportedLocales: EdmnLocales.supported,
        localizationsDelegates: [EdmnLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: Scaffold(body: SecureScreen(child: Text('secret'))),
      ),
    );
    await tester.pumpAndSettle();
    // The iOS native side sends onScreenshot over the channel; the channel handler calls this.
    expect(ScreenProtect.onScreenshot, isNotNull);
    ScreenProtect.onScreenshot!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('متشاركش الكود ده مع حد غير المندوب وقت الاستلام'), findsOneWidget);
  });

  testWidgets('disposing the protected widget clears the callback', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SecureScreen(child: Text('secret')))),
    );
    await tester.pump();
    expect(ScreenProtect.onScreenshot, isNotNull);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('plain'))));
    await tester.pump();
    expect(ScreenProtect.onScreenshot, isNull);
  });
}
