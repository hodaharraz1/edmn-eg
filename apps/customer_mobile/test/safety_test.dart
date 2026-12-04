import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_customer/src/features/safety/safety_screens.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// App Store 1.2 in the Customer App: report a listing / store / user, block a store or user, and the blocked list.
class _SafetyApi extends MobileApi {
  _SafetyApi() : super(ApiClient(config: BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://localhost', appVersion: '1.2.0'), store: MemorySessionStore(), refreshPath: '/r', telemetry: Telemetry([])));
  final reports = <Map<String, String?>>[];
  final adds = <Map<String, String?>>[];
  final removes = <String>[];
  final items = <MyBlocksItemsItem>[];

  MyBlocks _view() => MyBlocks(items: List.of(items), sellerIds: [for (final i in items) if (i.type == 'SELLER') i.targetId], userIds: [for (final i in items) if (i.type == 'USER') i.targetId]);

  @override
  Future<List<ListReportReasonsResponseItemsItem>> reportReasons() async => const [
        ListReportReasonsResponseItemsItem(code: 'SCAM', label: 'نصب أو احتيال'),
        ListReportReasonsResponseItemsItem(code: 'COUNTERFEIT', label: 'منتج مقلد'),
      ];
  @override
  Future<void> createReport({required String targetType, String? targetId, String? storeSlug, required String reason, String? note, required String idempotencyKey}) async {
    reports.add({'type': targetType, 'id': targetId, 'slug': storeSlug, 'reason': reason, 'note': note});
  }

  @override
  Future<MyBlocks> myBlocks() async => _view();
  @override
  Future<MyBlocks> addBlock({required String targetType, String? targetId, String? storeSlug, required String idempotencyKey}) async {
    adds.add({'type': targetType, 'id': targetId, 'slug': storeSlug});
    items.add(MyBlocksItemsItem(id: 'b${items.length}', type: targetType, targetId: targetId ?? 'seller-1', name: 'تك زون', storeSlug: storeSlug, createdAt: '2026-11-30T10:00:00Z'));
    return _view();
  }

  @override
  Future<MyBlocks> removeBlock({required String targetType, required String targetId, required String idempotencyKey}) async {
    removes.add('$targetType/$targetId');
    items.removeWhere((i) => i.type == targetType && i.targetId == targetId);
    return _view();
  }
}

class _SignedIn extends SignedIn {
  @override
  bool build() => true;
  @override
  void set(bool v) {}
}

Widget _host(_SafetyApi api, Widget child, {bool signedIn = true}) => ProviderScope(
      overrides: [mobileApiProvider.overrideWithValue(api), if (signedIn) signedInProvider.overrideWith(_SignedIn.new)],
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: EdmnLocalizations.localizationsDelegates,
        supportedLocales: EdmnLocalizations.supportedLocales,
        home: Scaffold(appBar: AppBar(actions: [if (child is SafetyMenuButton) child]), body: child is SafetyMenuButton ? const SizedBox() : child),
      ),
    );

void main() {
  testWidgets('listing menu: report with an Egyptian-Arabic reason sends PRODUCT + reason; block uses the store slug', (t) async {
    final api = _SafetyApi();
    await t.pumpWidget(_host(api, const SafetyMenuButton(target: SafetyTarget(kind: SafetyKind.product, targetId: 'p-1', storeSlug: 'tech-zone', blockType: 'SELLER'))));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(const Key('safety-menu'))).height, greaterThanOrEqualTo(48));
    await t.tap(find.byKey(const Key('safety-menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-report')));
    await t.pumpAndSettle();
    expect(find.text('منتج مقلد'), findsOneWidget);
    await t.tap(find.text('منتج مقلد'));
    await t.pump();
    await t.tap(find.byKey(const Key('report-content-submit')));
    await t.pumpAndSettle();
    expect(api.reports, hasLength(1));
    expect(api.reports.single['type'], 'PRODUCT');
    expect(api.reports.single['id'], 'p-1');
    expect(api.reports.single['reason'], 'COUNTERFEIT');

    await t.tap(find.byKey(const Key('safety-menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-block')));
    await t.pumpAndSettle();
    await t.tap(find.text('حظر المتجر').last);
    await t.pumpAndSettle();
    expect(api.adds.single, {'type': 'SELLER', 'id': null, 'slug': 'tech-zone'});
  });

  testWidgets('store screen target reports by slug (no seller id in the app)', (t) async {
    final api = _SafetyApi();
    await t.pumpWidget(_host(api, const SafetyMenuButton(target: SafetyTarget(kind: SafetyKind.store, targetId: null, storeSlug: 'tech-zone', blockType: 'SELLER'))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-report')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('report-content-submit')));
    await t.pumpAndSettle();
    expect(api.reports.single['type'], 'SELLER');
    expect(api.reports.single['slug'], 'tech-zone');
    expect(api.reports.single['id'], isNull);
  });

  testWidgets('conversation target: a deal party is reported and blocked as a USER', (t) async {
    final api = _SafetyApi();
    await t.pumpWidget(_host(api, const SafetyMenuButton(target: SafetyTarget(kind: SafetyKind.user, targetId: 'u-9', blockType: 'USER', blockId: 'u-9'))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('safety-block')));
    await t.pumpAndSettle();
    await t.tap(find.text('حظر المستخدم').last);
    await t.pumpAndSettle();
    expect(api.adds.single, {'type': 'USER', 'id': 'u-9', 'slug': null});
  });

  testWidgets('signed out: no safety menu is offered', (t) async {
    final api = _SafetyApi();
    await t.pumpWidget(_host(api, const SafetyMenuButton(target: SafetyTarget(kind: SafetyKind.product, targetId: 'p-1', storeSlug: 'x', blockType: 'SELLER')), signedIn: false));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('safety-menu')), findsNothing);
  });

  testWidgets('blocked list shows blocked stores, hides their listings by slug, and unblocks', (t) async {
    final api = _SafetyApi()..items.add(const MyBlocksItemsItem(id: 'b0', type: 'SELLER', targetId: 'seller-1', name: 'تك زون', storeSlug: 'tech-zone', createdAt: '2026-11-30T10:00:00Z'));
    await t.pumpWidget(_host(api, const BlockedScreen()));
    await t.pumpAndSettle();
    expect(find.text('تك زون'), findsOneWidget);
    final container = ProviderScope.containerOf(t.element(find.byType(BlockedScreen)));
    expect(container.read(blockedStoreSlugsProvider), {'tech-zone'});
    await t.tap(find.byKey(const Key('unblock-seller-1')));
    await t.pumpAndSettle();
    expect(api.removes, ['SELLER/seller-1']);
    expect(find.byKey(const Key('blocked-empty')), findsOneWidget);
    expect(container.read(blockedStoreSlugsProvider), isEmpty);
  });
}
