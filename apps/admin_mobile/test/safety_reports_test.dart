import 'package:edmn_admin/src/features/safety/safety_reports_screen.dart';
import 'package:edmn_admin/src/providers.dart';
import 'package:edmn_api/admin.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart' show EdmnLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reports queue: states new / under review / removed / rejected; a decision needs a written reason.
class _QueueApi extends AdminApi {
  _QueueApi() : super(ApiClient(config: BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://localhost', appVersion: '1.2.0'), store: MemorySessionStore(), refreshPath: '/r', telemetry: Telemetry([])));
  String status = 'NEW';
  final calls = <String>[];
  final notes = <String>[];

  AdminListSafetyReportsResponseItemsItem _item() => AdminListSafetyReportsResponseItemsItem(
      id: 'r1', targetType: 'PRODUCT', targetLabel: 'سماعة مقلدة', productId: 'p1', sellerId: null, targetUserId: null, reason: 'COUNTERFEIT', note: 'شكلها مش أصلي', status: status, reporterName: 'أحمد', resolutionNote: null, createdAt: '2026-11-30T10:00:00Z', handledAt: null);

  @override
  Future<AdminListSafetyReportsResponse> safetyReports({String? status}) async => AdminListSafetyReportsResponse(
        items: status == this.status ? [_item()] : const [],
        counts: AdminListSafetyReportsResponseCounts(NEW: this.status == 'NEW' ? 1 : 0, UNDER_REVIEW: this.status == 'UNDER_REVIEW' ? 1 : 0, REMOVED: this.status == 'REMOVED' ? 1 : 0, REJECTED: 0),
      );

  @override
  Future<void> startSafetyReview(String reportId, {required String idempotencyKey}) async {
    calls.add('review:$reportId');
    status = 'UNDER_REVIEW';
  }

  @override
  Future<void> decideSafetyReport(String reportId, {required String decision, required String note, required String idempotencyKey}) async {
    calls.add('$decision:$reportId');
    notes.add(note);
    status = decision;
  }
}

void main() {
  testWidgets('review then remove: every step goes through the API with a written reason', (t) async {
    final api = _QueueApi();
    await t.pumpWidget(ProviderScope(
      overrides: [adminApiProvider.overrideWithValue(api)],
      child: MaterialApp(locale: const Locale('ar'), localizationsDelegates: EdmnLocalizations.localizationsDelegates, supportedLocales: EdmnLocalizations.supportedLocales, home: const SafetyReportsScreen()),
    ));
    await t.pumpAndSettle();
    expect(find.text('سماعة مقلدة'), findsOneWidget);
    expect(find.byKey(const Key('remove-r1')), findsNothing); // not under review yet
    await t.tap(find.byKey(const Key('review-r1')));
    await t.pumpAndSettle();
    expect(api.calls, ['review:r1']);
    await t.tap(find.byKey(const Key('tab-UNDER_REVIEW')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('remove-r1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('decision-confirm'))); // empty reason: refused client-side, nothing sent
    await t.pumpAndSettle();
    expect(api.calls, ['review:r1']);
    await t.tap(find.byKey(const Key('remove-r1')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('decision-note')), 'منتج مقلد مؤكد');
    await t.tap(find.byKey(const Key('decision-confirm')));
    await t.pumpAndSettle();
    expect(api.calls, ['review:r1', 'REMOVED:r1']);
    expect(api.notes.single, 'منتج مقلد مؤكد');
  });

  testWidgets('empty tab shows the empty state', (t) async {
    final api = _QueueApi()..status = 'REMOVED';
    await t.pumpWidget(ProviderScope(
      overrides: [adminApiProvider.overrideWithValue(api)],
      child: MaterialApp(locale: const Locale('ar'), localizationsDelegates: EdmnLocalizations.localizationsDelegates, supportedLocales: EdmnLocalizations.supportedLocales, home: const SafetyReportsScreen()),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('safety-empty')), findsOneWidget);
  });
}
