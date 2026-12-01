// PKG-PROMO-01 — coupon card (entry / error / applied states) and the flash-deal countdown.
// The app displays server verdicts only: Cart.coupon / Cart.couponErrorAr come from the API,
// the countdown and «اتباع X من Y» labels are pure rendering.
import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_customer/src/features/cart/cart_screen.dart';
import 'package:edmn_customer/src/features/catalog/catalog_home_screen.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget child) => ProviderScope(
      child: MaterialApp(
        localizationsDelegates: EdmnLocalizations.localizationsDelegates,
        supportedLocales: EdmnLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
      ),
    );

Cart cartFixture({CartCoupon? coupon, String? couponErrorAr}) => Cart(
      groups: const [],
      merchandiseTotalPiastres: 10000,
      shippingTotalPiastres: 5000,
      discountTotalPiastres: coupon?.discountPiastres ?? 0,
      buyerFeeTotalPiastres: 729,
      grandTotalPiastres: 15729 - (coupon?.discountPiastres ?? 0),
      itemCount: 1,
      hasIssues: false,
      shippingResolved: true,
      pricingVersionId: 'v1',
      pricingUnavailableAr: null,
      coupon: coupon,
      couponErrorAr: couponErrorAr,
      canCheckout: true,
    );

void main() {
  test('promo l10n: sold-progress, applied coupon, countdown, admin read-only note', () async {
    final ar = await EdmnLocalizations.delegate.load(const Locale('ar'));
    expect(ar.flashSoldOf('3', '10'), 'اتباع 3 من 10');
    expect(ar.couponApplied('SAVE10'), contains('SAVE10'));
    expect(ar.flashEndsIn('2 ساعة'), contains('بيخلص خلال'));
    expect(ar.adminPromotionsReadonlyNote, contains('عرض فقط'));
  });

  testWidgets('coupon card: empty state offers entry with the apply action', (tester) async {
    await tester.pumpWidget(app(buildCartCouponCardForTest(cartFixture())));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cart-coupon')), findsOneWidget);
    expect(find.text('لو معاك كود خصم اكتبه هنا'), findsOneWidget);
    expect(find.byKey(const Key('apply-coupon')), findsOneWidget);
    expect(find.byKey(const Key('remove-coupon')), findsNothing);
  });

  testWidgets('coupon card: a refused code shows the server’s generic message verbatim', (tester) async {
    await tester.pumpWidget(app(buildCartCouponCardForTest(cartFixture(couponErrorAr: 'الكود ده مش صالح للطلب ده'))));
    await tester.pumpAndSettle();
    expect(find.text('الكود ده مش صالح للطلب ده'), findsOneWidget);
    // Entry stays available so the customer can fix the code.
    expect(find.byKey(const Key('apply-coupon')), findsOneWidget);
  });

  testWidgets('coupon card: applied state shows the code, the discount and a remove action', (tester) async {
    const coupon = CartCoupon(code: 'SAVE10', type: 'PERCENT', funder: 'PLATFORM', discountPiastres: 1000, customerValuePiastres: 1000);
    await tester.pumpWidget(app(buildCartCouponCardForTest(cartFixture(coupon: coupon))));
    await tester.pumpAndSettle();
    expect(find.text('الكوبون SAVE10 شغال'), findsOneWidget);
    expect(find.textContaining(formatEgp(1000, languageCode: 'ar')), findsOneWidget);
    expect(find.byKey(const Key('remove-coupon')), findsOneWidget);
    expect(find.byKey(const Key('apply-coupon')), findsNothing);
  });

  testWidgets('flash countdown shows the remaining time and hides once the deal ended', (tester) async {
    await tester.pumpWidget(app(buildFlashCountdownForTest(DateTime.now().add(const Duration(hours: 2)))));
    await tester.pump();
    expect(find.textContaining('بيخلص خلال'), findsOneWidget);

    // An ended deal renders nothing (the rail itself hides empty deals server-side too).
    await tester.pumpWidget(app(buildFlashCountdownForTest(DateTime.now().subtract(const Duration(minutes: 1)))));
    await tester.pump();
    expect(find.textContaining('بيخلص خلال'), findsNothing);

    // Dispose the tree so the 30s refresh timer is cancelled before the test ends.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
