import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(
  Widget child, {
  bool reduce = false,
  TextDirection dir = TextDirection.rtl,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Directionality(
      textDirection: dir,
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  testWidgets('showcase renders all six widgets', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_host(const EdmnMotionShowcase()));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(EdmnInkSwitch), findsNWidgets(2));
    expect(find.byType(EdmnHoldToConfirm), findsOneWidget);
    expect(find.byType(EdmnOdometerStepper), findsOneWidget);
    expect(find.byType(EdmnLikeBurst), findsOneWidget);
    expect(find.byType(EdmnCopyButton), findsOneWidget);
    expect(find.byType(EdmnTideProgress), findsOneWidget);
  });

  testWidgets('ink switch calls onChanged and exposes toggled semantics', (
    t,
  ) async {
    final h = t.ensureSemantics();
    var v = false;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (c, set) => _host(
          EdmnInkSwitch(
            value: v,
            onChanged: (x) => set(() => v = x),
            semanticLabel: 'x',
          ),
        ),
      ),
    );
    await t.tap(find.byType(EdmnInkSwitch));
    await t.pump(const Duration(milliseconds: 700));
    expect(v, isTrue);
    expect(
      t.getSemantics(find.byType(EdmnInkSwitch)),
      matchesSemantics(
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
        label: 'x',
      ),
    );
    h.dispose();
  });

  testWidgets(
    'hold to confirm: early release does not confirm, full hold does',
    (t) async {
      var n = 0;
      await t.pumpWidget(
        _host(
          EdmnHoldToConfirm(label: 'حذف', hint: 'h', onConfirmed: () => n++),
        ),
      );
      var g = await t.startGesture(t.getCenter(find.byType(EdmnHoldToConfirm)));
      await t.pump(const Duration(milliseconds: 300));
      await g.up();
      await t.pump(const Duration(milliseconds: 600));
      expect(n, 0);
      g = await t.startGesture(t.getCenter(find.byType(EdmnHoldToConfirm)));
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 1200));
      await g.up();
      expect(n, 1);
      await t.pump(const Duration(milliseconds: 2500)); // reset timer
      await t.pump(const Duration(milliseconds: 600));
    },
  );

  testWidgets('hold to confirm under reduced motion confirms at once', (
    t,
  ) async {
    var n = 0;
    await t.pumpWidget(
      _host(
        EdmnHoldToConfirm(label: 'حذف', onConfirmed: () => n++),
        reduce: true,
      ),
    );
    final g = await t.startGesture(t.getCenter(find.byType(EdmnHoldToConfirm)));
    await g.up();
    expect(n, 1);
    await t.pump(const Duration(milliseconds: 2500));
  });

  testWidgets('odometer: tap steps, respects limits, hold repeats', (t) async {
    var v = 8;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (c, set) => _host(
          EdmnOdometerStepper(
            value: v,
            max: 10,
            onChanged: (x) => set(() => v = x),
          ),
        ),
      ),
    );
    final plus = find.byIcon(Icons.add_rounded);
    await t.tap(plus);
    await t.pump(const Duration(milliseconds: 500));
    expect(v, 9);
    final g = await t.startGesture(t.getCenter(plus));
    await t.pump(const Duration(milliseconds: 1000));
    await g.up();
    await t.pump(const Duration(milliseconds: 600));
    expect(v, 10); // stopped at max
    await t.tap(find.byIcon(Icons.remove_rounded));
    await t.pump(const Duration(milliseconds: 600));
    expect(v, 9);
  });

  testWidgets('like burst toggles and the counter follows', (t) async {
    var liked = false;
    var c = 5;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (ctx, set) => _host(
          EdmnLikeBurst(
            liked: liked,
            count: c,
            onChanged: (x) => set(() {
              liked = x;
              c += x ? 1 : -1;
            }),
          ),
        ),
      ),
    );
    await t.tap(find.byType(GestureDetector).first);
    await t.pump(const Duration(milliseconds: 700));
    expect(liked, isTrue);
    expect(find.text('6'), findsOneWidget);
    await t.tap(find.byType(GestureDetector).first);
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('copy button writes the text to the clipboard and confirms', (
    t,
  ) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await t.pumpWidget(
      _host(
        const EdmnCopyButton(text: 'EDMN10', label: 'نسخ', doneLabel: 'تم'),
      ),
    );
    await t.tap(find.byType(EdmnCopyButton));
    await t.pump(const Duration(milliseconds: 500));
    expect(copied, 'EDMN10');
    expect(find.text('تم'), findsWidgets);
    await t.pump(const Duration(milliseconds: 2000));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  testWidgets(
    'tide progress follows value and shows the percentage in semantics',
    (t) async {
      final h = t.ensureSemantics();
      var v = .4;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            EdmnTideProgress(
              value: v,
              onTap: () => set(() => v = .65),
              semanticLabel: 'p',
            ),
          ),
        ),
      );
      await t.tap(find.byType(EdmnTideProgress));
      await t.pump(const Duration(milliseconds: 800));
      expect(find.bySemanticsLabel('p'), findsOneWidget);
      expect(t.getSemantics(find.bySemanticsLabel('p')).value, '65%');
      await t.pumpWidget(const SizedBox());
      h.dispose();
    },
  );
}
