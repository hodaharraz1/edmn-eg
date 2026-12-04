import 'package:edmn_api/mobile.dart';
import 'package:edmn_customer/src/features/location/map_picker_screen.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';

/// PKG-LOCATION-01 (owner request 2026-11-30, iMessage): the «📍 حدد موقعي على الخريطة» picker.
/// Behaviour only: the pin predicts the address, confirm returns the pin, outside-Egypt is
/// blocked, a denied permission never breaks the manual flow, and search moves the map.
/// Network and platform plugins are faked through the injectable functions; tiles are swapped out.

GeoReverse _fakeAddress() => const GeoReverse(
      governorateId: 1,
      city: 'القاهرة',
      district: 'مدينة نصر',
      street: 'شارع عباس العقاد',
      landmark: null,
      formatted: 'شارع عباس العقاد، مدينة نصر، القاهرة',
      precision: 'exact',
    );

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: EdmnLocalizations.localizationsDelegates,
      supportedLocales: EdmnLocalizations.supportedLocales,
      home: home,
    );

MapPickerScreen _picker({
  ReverseFn? reverseFn,
  SearchFn? searchFn,
  LocateFn? locateFn,
  LatLng? initial,
}) =>
    MapPickerScreen(
      reverseFn: reverseFn ?? (lat, lng) async => _fakeAddress(),
      searchFn: searchFn ?? (q) async => const [],
      locateFn: locateFn ?? () async => (lat: 30.05, lng: 31.24, accuracy: 12.0),
      initial: initial,
      tileLayerOverride: Container(key: const Key('fake-tiles')),
    );

void main() {
  testWidgets('the pin predicts the address and confirm returns it', (t) async {
    MapPickResult? picked;
    await t.pumpWidget(_app(Builder(
      builder: (c) => ElevatedButton(
        onPressed: () async => picked = await Navigator.of(c).push<MapPickResult>(MaterialPageRoute(builder: (_) => _picker())),
        child: const Text('go'),
      ),
    )));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700)); // the post-open reverse lookup
    expect(find.byKey(const Key('map-pin')), findsOneWidget);
    expect(find.byKey(const Key('map-address-card')), findsOneWidget);
    expect(find.byKey(const Key('map-address-line')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('map-address-line'))).data, contains('شارع عباس العقاد'));
    await t.tap(find.byKey(const Key('map-confirm')));
    await t.pump();
    expect(picked, isNotNull);
    expect(picked!.lat, closeTo(30.0444, 0.001));
    expect(picked!.address, isNotNull);
    expect(picked!.address!.governorateId, 1);
  });

  testWidgets('a pin outside Egypt blocks confirm with «التوصيل داخل مصر بس»', (t) async {
    await t.pumpWidget(_app(_picker(initial: const LatLng(32.20, 26.00)))); // inside the camera lock, outside the delivery area
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.byKey(const Key('map-outside-egypt')), findsOneWidget);
    final btn = t.widget<EdmnPrimaryButton>(find.byKey(const Key('map-confirm')));
    expect(btn.onPressed, isNull);
  });

  testWidgets('a denied permission shows a notice and the manual map keeps working', (t) async {
    await t.pumpWidget(_app(_picker(locateFn: () async => throw const LocationDeniedException())));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.tap(find.byKey(const Key('map-my-location')));
    await t.pump();
    expect(find.byKey(const Key('map-notice')), findsOneWidget);
    // The address card still resolves from the pin, nothing else breaks.
    expect(find.byKey(const Key('map-address-line')), findsOneWidget);
    final btn = t.widget<EdmnPrimaryButton>(find.byKey(const Key('map-confirm')));
    expect(btn.onPressed, isNotNull);
  });

  testWidgets('search results list and move the map, triggering a fresh reverse lookup', (t) async {
    final reverseCalls = <(double, double)>[];
    await t.pumpWidget(_app(_picker(
      reverseFn: (lat, lng) async {
        reverseCalls.add((lat, lng));
        return _fakeAddress();
      },
      searchFn: (q) async => [(label: 'المنصورة — الدقهلية', lat: 31.0409, lng: 31.3785)],
    )));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(reverseCalls, hasLength(1)); // the opening lookup at the default centre
    await t.enterText(find.byKey(const Key('map-search')), 'المنصورة');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(find.byKey(const Key('map-search-results')), findsOneWidget);
    expect(find.textContaining('المنصورة'), findsWidgets);
    await t.tap(find.descendant(of: find.byKey(const Key('map-search-results')), matching: find.byType(ListTile)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700)); // debounce, then the fresh lookup
    expect(reverseCalls.length, greaterThanOrEqualTo(2));
    expect(reverseCalls.last.$1, closeTo(31.0409, 0.01));
    expect(reverseCalls.last.$2, closeTo(31.3785, 0.01));
  });
}
