import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduce = false}) => MaterialApp(
  theme: ThemeData(splashFactory: NoSplash.splashFactory),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

List<EdmnFloatingNavItem> _items({int? badge}) => [
  const EdmnFloatingNavItem(
    key: Key('nav-home'),
    icon: Icons.home_outlined,
    activeIcon: Icons.home_rounded,
    label: 'الرئيسية',
  ),
  const EdmnFloatingNavItem(
    key: Key('nav-categories'),
    icon: Icons.grid_view_outlined,
    activeIcon: Icons.grid_view_rounded,
    label: 'الأقسام',
  ),
  const EdmnFloatingNavItem(
    key: Key('nav-wallet'),
    icon: Icons.account_balance_wallet_outlined,
    activeIcon: Icons.account_balance_wallet_rounded,
    label: 'المحفظة',
  ),
  EdmnFloatingNavItem(
    key: const Key('nav-orders'),
    icon: Icons.shopping_bag_outlined,
    activeIcon: Icons.shopping_bag_rounded,
    label: 'طلباتي',
    badge: badge,
  ),
];

void main() {
  group('EdmnMotionNavigation (same contract as EdmnFloatingNavigation)', () {
    testWidgets('tapping a tab reports its index and nothing else', (t) async {
      final taps = <int>[];
      var index = 0;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            EdmnMotionNavigation(
              items: _items(),
              currentIndex: index,
              onTap: (i) {
                taps.add(i);
                set(() => index = i);
              },
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('nav-wallet')));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byKey(const Key('nav-home')));
      await t.pump(const Duration(milliseconds: 600));
      expect(taps, [2, 0]);
    });

    testWidgets(
      'each tab is announced, the selected one is marked, and every tab is at least 48 px',
      (t) async {
        final h = t.ensureSemantics();
        await t.pumpWidget(
          _host(
            EdmnMotionNavigation(
              items: _items(),
              currentIndex: 1,
              onTap: (_) {},
            ),
          ),
        );
        expect(
          t
              .getSemantics(find.byKey(const Key('nav-categories')))
              .flagsCollection
              .isSelected
              .toString(),
          contains('isTrue'),
        );
        for (final k in [
          'nav-home',
          'nav-categories',
          'nav-wallet',
          'nav-orders',
        ]) {
          final size = t.getSize(find.byKey(Key(k)));
          expect(size.width >= 48 && size.height >= 48, isTrue, reason: k);
        }
        h.dispose();
      },
    );

    testWidgets('badge shows only with a count; bar height is the old 64', (
      t,
    ) async {
      await t.pumpWidget(
        _host(
          EdmnMotionNavigation(
            items: _items(badge: 3),
            currentIndex: 0,
            onTap: (_) {},
          ),
        ),
      );
      expect(find.text('3'), findsOneWidget);
      expect(EdmnMotionNavigation.barHeight, EdmnFloatingNavigation.barHeight);
    });

    testWidgets('reduced motion: switching tab settles at once', (t) async {
      var index = 0;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            EdmnMotionNavigation(
              items: _items(),
              currentIndex: index,
              onTap: (i) => set(() => index = i),
            ),
            reduce: true,
          ),
        ),
      );
      await t.tap(find.byKey(const Key('nav-orders')));
      await t.pump();
      expect(t.hasRunningAnimations, isFalse);
    });
  });

  testWidgets('password score follows the UI Moments rule', (t) async {
    expect(edmnPasswordScore('abc'), 0);
    expect(edmnPasswordScore('abcd'), 1);
    expect(edmnPasswordScore('abcdefgh'), 2);
    expect(edmnPasswordScore('Abcdefg1'), 4);
    expect(edmnPasswordScore('Abcdefg1!'), 4);
  });

  testWidgets('strength meter shows the word for the score', (t) async {
    await t.pumpWidget(
      _host(
        EdmnStrengthMeter(
          password: 'Abcdefg1',
          labels: ['a', 'b', 'c', 'd', 'قوية'],
        ),
      ),
    );
    expect(find.text('قوية'), findsOneWidget);
  });

  testWidgets('pebble rating reports the tapped value and shows its word', (
    t,
  ) async {
    var v = 0;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (c, set) => _host(
          EdmnPebbleRating(
            value: v,
            words: const ['', 'سيئ', 'ضعيف', 'مقبول', 'جيد', 'ممتاز'],
            onChanged: (x) => set(() => v = x),
          ),
        ),
      ),
    );
    await t.tap(find.bySemanticsLabel('4 / 5'));
    await t.pump(const Duration(milliseconds: 700));
    expect(v, 4);
    expect(find.textContaining('جيد'), findsOneWidget);
  });

  testWidgets('swipe to confirm: short drag springs back, full drag confirms', (
    t,
  ) async {
    var n = 0;
    await t.pumpWidget(
      _host(EdmnSwipeToConfirm(label: 'اسحب', onConfirmed: () => n++)),
    );
    final knob = find.byIcon(Icons.arrow_forward_rounded); // RTL arrow
    await t.drag(knob, const Offset(-40, 0));
    await t.pump(const Duration(milliseconds: 800));
    expect(n, 0);
    await t.drag(knob, const Offset(-400, 0));
    await t.pump(const Duration(milliseconds: 100));
    expect(n, 1);
    await t.pump(const Duration(milliseconds: 2500));
  });

  testWidgets(
    'paper plane send calls onSend once per cycle and ignores taps while done',
    (t) async {
      var n = 0;
      await t.pumpWidget(
        _host(
          EdmnPaperPlaneSend(
            label: 'إرسال',
            doneLabel: 'تم',
            onSend: () => n++,
          ),
        ),
      );
      await t.tap(find.byType(EdmnPaperPlaneSend));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byType(EdmnPaperPlaneSend));
      expect(n, 1);
      expect(find.text('تم'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 2500));
      expect(find.text('إرسال'), findsOneWidget);
    },
  );

  testWidgets(
    'download ring: start, cancel and done states call the right callbacks',
    (t) async {
      var start = 0, cancel = 0;
      var state = EdmnDownloadState.idle;
      await t.pumpWidget(
        StatefulBuilder(
          builder: (c, set) => _host(
            EdmnDownloadRing(
              label: 'تحميل',
              state: state,
              progress: .4,
              onStart: () {
                start++;
                set(() => state = EdmnDownloadState.loading);
              },
              onCancel: () {
                cancel++;
                set(() => state = EdmnDownloadState.idle);
              },
            ),
          ),
        ),
      );
      await t.tap(find.byType(EdmnDownloadRing));
      await t.pump(const Duration(milliseconds: 600));
      await t.tap(find.byType(EdmnDownloadRing));
      await t.pump(const Duration(milliseconds: 600));
      expect((start, cancel), (1, 1));
    },
  );

  testWidgets('bell toggle flips and exposes toggled semantics', (t) async {
    final h = t.ensureSemantics();
    var on = false;
    await t.pumpWidget(
      StatefulBuilder(
        builder: (c, set) => _host(
          EdmnBellToggle(
            on: on,
            badge: 2,
            semanticLabel: 'b',
            onChanged: (v) => set(() => on = v),
          ),
        ),
      ),
    );
    await t.tap(find.byType(EdmnBellToggle));
    await t.pump(const Duration(milliseconds: 900));
    expect(on, isTrue);
    expect(find.text('2'), findsOneWidget);
    h.dispose();
  });

  testWidgets('showcase renders every widget', (t) async {
    t.view.physicalSize = const Size(900, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_host(const EdmnMotionShowcase()));
    await t.pump(const Duration(milliseconds: 100));
    for (final type in [
      EdmnPaperPlaneSend,
      EdmnDownloadRing,
      EdmnBellToggle,
      EdmnPebbleRating,
      EdmnStrengthMeter,
      EdmnSwipeToConfirm,
      EdmnMotionNavigation,
    ]) {
      expect(find.byType(type), findsOneWidget, reason: '$type');
    }
    await t.pumpWidget(const SizedBox());
  });
}
