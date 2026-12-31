import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: EdmnLocales.supported,
  localizationsDelegates: const [
    EdmnLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('copy icon button writes the text, shows a check, then returns', (
    t,
  ) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'Clipboard.setData') {
          copied = (c.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(
      _host(
        const EdmnCopyIconButton(key: Key('c'), text: '0100', label: 'نسخ'),
      ),
    );
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    await t.tap(find.byKey(const Key('c')));
    await t.pump(const Duration(milliseconds: 500));
    expect(copied, '0100');
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1700));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    expect(find.byTooltip('نسخ'), findsOneWidget);
  });

  group('EdmnMotionQuantityStepper behaves like EdmnQuantityStepper', () {
    Future<List<int>> run(
      WidgetTester t,
      Widget Function(int, ValueChanged<int>) make,
    ) async {
      final got = <int>[];
      var v = 2;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            make(v, (x) {
              got.add(x);
              set(() => v = x);
            }),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('qty-inc')));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const Key('qty-dec')));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const Key('qty-dec')));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const Key('qty-dec')));
      await t.pump(const Duration(milliseconds: 600));
      return got;
    }

    testWidgets('same callbacks, same min limit', (t) async {
      final old = await run(
        t,
        (v, f) => EdmnQuantityStepper(value: v, min: 1, onChanged: f),
      );
      final neu = await run(
        t,
        (v, f) => EdmnMotionQuantityStepper(value: v, min: 1, onChanged: f),
      );
      expect(neu, old);
      expect(neu, [3, 2, 1]);
    });

    testWidgets('busy disables both buttons and shows the spinner', (t) async {
      var n = 0;
      await t.pumpWidget(
        _host(
          EdmnMotionQuantityStepper(
            value: 2,
            busy: true,
            onChanged: (_) => n++,
          ),
        ),
      );
      await t.tap(find.byKey(const Key('qty-inc')), warnIfMissed: false);
      expect(n, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('same size as the old stepper', (t) async {
      await t.pumpWidget(
        _host(EdmnQuantityStepper(value: 12, onChanged: (_) {})),
      );
      final a = t.getSize(find.byType(EdmnQuantityStepper));
      await t.pumpWidget(
        _host(EdmnMotionQuantityStepper(value: 12, onChanged: (_) {})),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(t.getSize(find.byType(EdmnMotionQuantityStepper)), a);
    });
  });

  testWidgets(
    'compact ink switch keeps a 48 px touch box and the row does not grow',
    (t) async {
      var on = false;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            EdmnInkSwitchListTile(
              key: const Key('r'),
              value: on,
              onChanged: (v) => set(() => on = v),
              title: const Text('x'),
            ),
          ),
        ),
      );
      final h = t.getSize(find.byKey(const Key('r'))).height;
      expect(h, lessThanOrEqualTo(56));
      final box = t.getSize(find.byType(EdmnInkSwitchCompact));
      expect(box.width >= 48 && box.height >= 48, isTrue);
      await t.tap(find.byKey(const Key('r')));
      await t.pump(const Duration(milliseconds: 600));
      expect(on, isTrue);
      await t.tap(find.byType(EdmnInkSwitchCompact));
      await t.pump(const Duration(milliseconds: 600));
      expect(on, isFalse);
    },
  );
}
