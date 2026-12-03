import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_customer/src/features/account/account_screens.dart';
import 'package:edmn_customer/src/features/location/map_picker_screen.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// PKG-LOCATION-01 (owner request 2026-11-30, iMessage): the address form after a map pick.
/// The server fields land in the right boxes, the coordinates ride along on save (never shown),
/// and building/floor/apartment stay manual (PKG-ADDRESS-01: building required, floor/apartment «لو موجود»).

final _config = BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://localhost', appVersion: '1.2.0');

class _FakeApi extends MobileApi {
  _FakeApi() : super(ApiClient(config: _config, store: MemorySessionStore(), refreshPath: '/r', telemetry: Telemetry([])));

  CreateAddressRequest? saved;

  @override
  Future<List<ListGovernoratesResponseItemsItem>> governorates() async =>
      const [ListGovernoratesResponseItemsItem(id: 1, code: 'CAI', nameAr: 'القاهرة', nameEn: 'Cairo')];

  @override
  Future<String> createAddress(CreateAddressRequest a, {required String idempotencyKey}) async {
    saved = a;
    return 'a9';
  }

  @override
  Future<List<Address>> addresses() async => const [];
}

void main() {
  // A tall surface so the lazy form ListView builds every field.
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('a map pick fills the form and the pin is saved with the address', (t) async {
    final api = _FakeApi();
    const pick = MapPickResult(
      lat: 30.0511,
      lng: 31.3467,
      accuracy: 14,
      address: GeoReverse(
        governorateId: 1,
        city: 'القاهرة',
        district: 'مدينة نصر',
        street: 'شارع عباس العقاد',
        landmark: 'جنب مترو السينما',
        formatted: 'شارع عباس العقاد، مدينة نصر، القاهرة',
        precision: 'exact',
      ),
    );
    await t.pumpWidget(ProviderScope(
      overrides: [mobileApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        locale: const Locale('ar'),
        localizationsDelegates: EdmnLocalizations.localizationsDelegates,
        supportedLocales: EdmnLocalizations.supportedLocales,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
          GoRoute(path: '/new', builder: (_, _) => const AddressFormScreen(prefill: pick)),
        ]),
      ),
    ));
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pump();
    final nav = t.element(find.text('home'));
    nav.push('/new');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));

    String textOf(String key) => t.widget<EdmnTextField>(find.byKey(Key('addr-$key'))).controller!.text;
    expect(textOf('city'), 'القاهرة');
    expect(textOf('district'), 'مدينة نصر');
    expect(textOf('street'), 'شارع عباس العقاد');
    expect(textOf('landmark'), 'جنب مترو السينما');
    expect(find.byKey(const Key('map-fill-note')), findsOneWidget);
    // Building/floor/apartment stay empty. Owner decision 2026-12-01 (overrides ADDRESS-01):
    // building is optional like floor/apartment — all three are labelled «(لو موجود)».
    expect(textOf('building'), isEmpty);
    expect(t.widget<EdmnTextField>(find.byKey(const Key('addr-building'))).hint, contains('لو موجود'));
    expect(t.widget<EdmnTextField>(find.byKey(const Key('addr-building'))).hint, isNot(contains('*')));
    expect(t.widget<EdmnTextField>(find.byKey(const Key('addr-floor'))).hint, contains('لو موجود'));
    expect(t.widget<EdmnTextField>(find.byKey(const Key('addr-apartment'))).hint, contains('لو موجود'));

    await t.enterText(find.byKey(const Key('addr-recipient')), 'منى السيد');
    await t.enterText(find.byKey(const Key('addr-phone')), '01012345678');
    await t.enterText(find.byKey(const Key('addr-building')), '12');
    await t.tap(find.byKey(const Key('save-address')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));

    expect(api.saved, isNotNull);
    expect(api.saved!.governorateId, 1);
    expect(api.saved!.city, 'القاهرة');
    expect(api.saved!.building, '12');
    expect(api.saved!.location, isNotNull);
    expect(api.saved!.location!.lat, closeTo(30.0511, 0.0001));
    expect(api.saved!.location!.lng, closeTo(31.3467, 0.0001));
  });

  testWidgets('without a map pick the form behaves exactly as before (no note, no pin)', (t) async {
    final api = _FakeApi();
    await t.pumpWidget(ProviderScope(
      overrides: [mobileApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        locale: const Locale('ar'),
        localizationsDelegates: EdmnLocalizations.localizationsDelegates,
        supportedLocales: EdmnLocalizations.supportedLocales,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
          GoRoute(path: '/new', builder: (_, _) => const AddressFormScreen()),
        ]),
      ),
    ));
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pump();
    t.element(find.text('home')).push('/new');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('map-fill-note')), findsNothing);
    expect(find.byKey(const Key('pick-on-map')), findsOneWidget);
    await t.enterText(find.byKey(const Key('addr-recipient')), 'منى السيد');
    await t.enterText(find.byKey(const Key('addr-phone')), '01012345678');
    await t.enterText(find.byKey(const Key('addr-city')), 'القاهرة');
    await t.enterText(find.byKey(const Key('addr-street')), 'شارع التحرير');
    await t.enterText(find.byKey(const Key('addr-building')), '12');
    await t.tap(find.byKey(const Key('addr-governorate')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('القاهرة').last);
    await t.pump();
    await t.tap(find.byKey(const Key('save-address')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(api.saved, isNotNull);
    expect(api.saved!.location, isNull);
  });
}
