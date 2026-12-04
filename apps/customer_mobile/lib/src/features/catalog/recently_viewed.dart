/// PKG-APP-ESSENTIALS-01 — recently viewed: last 20 products.
/// Signed-in users sync through the server API; a guest's history never leaves the device.
library;

import 'dart:convert';

import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart' show formatEgp;
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/ui.dart';
import '../../providers.dart';

/// One viewed product, with just what a tile needs to render.
class ViewedProduct {
  const ViewedProduct({required this.id, required this.slug, required this.title, required this.pricePiastres, this.imageUrl});
  final String id;
  final String slug;
  final String title;
  final int pricePiastres;
  final String? imageUrl;

  factory ViewedProduct.fromJson(Map<String, dynamic> j) =>
      ViewedProduct(id: j['id'] as String, slug: j['slug'] as String, title: j['title'] as String, pricePiastres: (j['pricePiastres'] as num).toInt(), imageUrl: j['imageUrl'] as String?);
  Map<String, dynamic> toJson() => {'id': id, 'slug': slug, 'title': title, 'pricePiastres': pricePiastres, if (imageUrl != null) 'imageUrl': imageUrl};

  static ViewedProduct fromCard(ProductCard c) => ViewedProduct(
      id: c.id, slug: c.slug, title: c.titleAr, pricePiastres: c.minPricePiastres ?? 0, imageUrl: c.imageUrl);
}

const _kGuestKey = 'recently_viewed_guest';
const _kMax = 20;

/// Guest history: device-only, newest first, capped at 20.
class GuestRecentlyViewed extends Notifier<List<ViewedProduct>> {
  @override
  List<ViewedProduct> build() {
    _load();
    return const [];
  }

  Future<void> _load() async {
    final raw = await ref.read(appPrefsProvider).read(_kGuestKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = (jsonDecode(raw) as List).map((e) => ViewedProduct.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      if (list.isNotEmpty) state = list.take(_kMax).toList();
    } catch (_) {}
  }

  Future<void> _persist() => ref.read(appPrefsProvider).write(_kGuestKey, jsonEncode([for (final v in state) v.toJson()]));

  Future<void> record(ViewedProduct v) async {
    state = [v, for (final o in state) if (o.id != v.id) o].take(_kMax).toList();
    await _persist();
  }

  Future<void> clear() async {
    state = const [];
    await ref.read(appPrefsProvider).write(_kGuestKey, null);
  }
}

final guestRecentlyViewedProvider = NotifierProvider<GuestRecentlyViewed, List<ViewedProduct>>(GuestRecentlyViewed.new);

final serverRecentlyViewedProvider = FutureProvider<List<ViewedProduct>>((ref) async {
  final r = await ref.read(mobileApiProvider).recentlyViewed();
  return [for (final c in r.items) ViewedProduct.fromCard(c)];
});

/// Record a product view. Signed-in → server (idempotent upsert); guest → device-only.
Future<void> recordProductView(WidgetRef ref, ViewedProduct v) async {
  if (ref.read(signedInProvider)) {
    try {
      await ref.read(mobileApiProvider).recordRecentlyViewed(v.id);
      ref.invalidate(serverRecentlyViewedProvider);
    } catch (_) {} // a failed history write must never break browsing
  } else {
    await ref.read(guestRecentlyViewedProvider.notifier).record(v);
  }
}

/// «مسح السجل» — clears whichever history the current user actually has.
Future<void> clearRecentlyViewed(WidgetRef ref) async {
  if (ref.read(signedInProvider)) {
    await ref.read(mobileApiProvider).clearRecentlyViewed();
    ref.invalidate(serverRecentlyViewedProvider);
  } else {
    await ref.read(guestRecentlyViewedProvider.notifier).clear();
  }
}

class ViewedProductTile extends StatelessWidget {
  const ViewedProductTile({super.key, required this.item});
  final ViewedProduct item;

  @override
  Widget build(BuildContext context) {
    final en = languageOf(context) == 'en';
    return SizedBox(
      width: 160,
      child: EdmnCard(
        onTap: () => context.push('/products/${item.slug}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: 128,
            width: double.infinity,
            child: EdmnNetworkImage(url: item.imageUrl, radius: EdmnRadii.small),
          ),
          const SizedBox(height: EdmnSpacing.xs),
          Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: EdmnType.body.copyWith(color: EdmnColors.textPrimary)),
          Text(formatEgp(item.pricePiastres, languageCode: en ? 'en' : 'ar'), style: EdmnType.bodyStrong.copyWith(color: EdmnColors.primary)),
        ]),
      ),
    );
  }
}

/// Home rail: hidden until there is history.
class RecentlyViewedRail extends ConsumerWidget {
  const RecentlyViewedRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final signedIn = ref.watch(signedInProvider);
    final items = signedIn ? (ref.watch(serverRecentlyViewedProvider).value ?? const <ViewedProduct>[]) : ref.watch(guestRecentlyViewedProvider);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EdmnSectionHeader(
        title: t.recentlyViewedTitle,
        icon: Icons.history_rounded,
        actionLabel: t.seeAll,
        onAction: () => context.push('/account/recently-viewed'),
      ),
      SizedBox(
        height: 210,
        child: ListView.separated(
          key: const Key('recently-viewed-rail'),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen),
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: EdmnSpacing.sm),
          itemBuilder: (_, i) => ViewedProductTile(item: items[i]),
        ),
      ),
    ]);
  }
}

/// Account page: full history + «مسح السجل».
class RecentlyViewedScreen extends ConsumerWidget {
  const RecentlyViewedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final signedIn = ref.watch(signedInProvider);
    final asyncItems = signedIn ? ref.watch(serverRecentlyViewedProvider) : AsyncData(ref.watch(guestRecentlyViewedProvider));
    return EdmnAppScaffold(
      title: t.recentlyViewedTitle,
      body: AsyncView(
        value: asyncItems,
        onRetry: () => ref.invalidate(serverRecentlyViewedProvider),
        data: (items) => items.isEmpty
            ? EdmnEmptyState(icon: Icons.history_rounded, title: t.emptyRecentlyViewed)
            : ListView.separated(
                padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
                itemCount: items.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: EdmnSpacing.sm),
                itemBuilder: (_, i) {
                  if (i == items.length) {
                    return EdmnSecondaryButton(
                      key: const Key('clear-history'),
                      label: t.clearHistory,
                      icon: Icons.delete_outline_rounded,
                      onPressed: () async {
                        await clearRecentlyViewed(ref);
                        if (context.mounted) showEdmnMessage(context, t.historyCleared);
                      },
                    );
                  }
                  final v = items[i];
                  return EdmnCard(
                    onTap: () => context.push('/products/${v.slug}'),
                    child: Row(children: [
                      if (v.imageUrl != null) SizedBox(width: 56, height: 56, child: EdmnNetworkImage(url: v.imageUrl, radius: EdmnRadii.small)),
                      const SizedBox(width: EdmnSpacing.sm),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
                          Text(formatEgp(v.pricePiastres, languageCode: languageOf(context)), style: EdmnType.body.copyWith(color: EdmnColors.primary)),
                        ]),
                      ),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
