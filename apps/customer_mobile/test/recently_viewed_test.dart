// PKG-APP-ESSENTIALS-01 — recently viewed: guest history is device-only, capped at 20, deduped.
import 'package:edmn_customer/src/features/catalog/recently_viewed.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ViewedProduct v(String id, [int price = 10000]) => ViewedProduct(id: id, slug: 'slug-$id', title: 'منتج $id', pricePiastres: price);

ProviderContainer makeContainer({Map<String, String>? prefs}) =>
    ProviderContainer(overrides: [appPrefsProvider.overrideWithValue(MemoryAppPrefs(prefs))]);

void main() {
  test('record puts newest first and dedupes by product id', () async {
    final c = makeContainer();
    addTearDown(c.dispose);
    final n = c.read(guestRecentlyViewedProvider.notifier);
    await n.record(v('1'));
    await n.record(v('2'));
    await n.record(v('1')); // re-view bumps to the front, no duplicate
    final items = c.read(guestRecentlyViewedProvider);
    expect(items.map((e) => e.id), ['1', '2']);
  });

  test('history is capped at the last 20', () async {
    final c = makeContainer();
    addTearDown(c.dispose);
    final n = c.read(guestRecentlyViewedProvider.notifier);
    for (var i = 1; i <= 25; i++) {
      await n.record(v('$i'));
    }
    final items = c.read(guestRecentlyViewedProvider);
    expect(items.length, 20);
    expect(items.first.id, '25');
    expect(items.last.id, '6');
  });

  test('guest history persists to device prefs and reloads', () async {
    final prefs = MemoryAppPrefs();
    final c1 = ProviderContainer(overrides: [appPrefsProvider.overrideWithValue(prefs)]);
    await c1.read(guestRecentlyViewedProvider.notifier).record(v('7', 2500));
    c1.dispose();

    final c2 = ProviderContainer(overrides: [appPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c2.dispose);
    c2.read(guestRecentlyViewedProvider); // triggers the async load
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final items = c2.read(guestRecentlyViewedProvider);
    expect(items.single.id, '7');
    expect(items.single.pricePiastres, 2500);
  });

  test('clear empties the history and the stored value', () async {
    final prefs = MemoryAppPrefs();
    final c = ProviderContainer(overrides: [appPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(guestRecentlyViewedProvider.notifier);
    await n.record(v('1'));
    await n.clear();
    expect(c.read(guestRecentlyViewedProvider), isEmpty);
    expect(prefs.values['recently_viewed_guest'], isNull);
  });

  test('ViewedProduct json round-trips', () {
    final r = ViewedProduct.fromJson(v('9', 999, ).toJson());
    expect(r.id, '9');
    expect(r.slug, 'slug-9');
    expect(r.pricePiastres, 999);
  });
}
