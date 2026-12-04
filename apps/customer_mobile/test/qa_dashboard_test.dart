import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:edmn_customer/src/features/catalog/qa_section.dart';
import 'package:edmn_customer/src/features/qa/my_questions.dart';
import 'package:edmn_customer/src/features/seller/seller_dashboard.dart';
import 'package:edmn_customer/src/features/seller/seller_questions.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _QaApi extends MobileApi {
  _QaApi()
      : super(ApiClient(
            config: BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://localhost', appVersion: '1.2.0'),
            store: MemorySessionStore(),
            refreshPath: '/r',
            telemetry: Telemetry([])));

  final question = const ProductQuestionsPageQuestionsItem(
    id: 'q1',
    questionText: 'المقاس بيطلع مظبوط؟',
    askerFirstName: 'محمود',
    helpfulCount: 2,
    createdAt: '2026-11-30T10:00:00Z',
    answers: [
      ProductQuestionsPageQuestionsItemAnswersItem(
          id: 'a1', answerText: 'أيوه مظبوط تمامًا', answererType: 'SELLER', answererFirstName: 'متجر التست', helpfulCount: 1, createdAt: '2026-11-30T12:00:00Z'),
    ],
  );
  int helpfulCalls = 0;
  int askCalls = 0;

  @override
  Future<ProductQuestionsPage> productQuestions(String productId, {int? page, String? q}) async =>
      ProductQuestionsPage(total: 1, page: 1, limit: 10, questions: [question]);

  @override
  Future<QaHelpfulResult> voteQaHelpful(String kind, String id, {required String idempotencyKey}) async {
    helpfulCalls++;
    return const QaHelpfulResult(helpfulCount: 3);
  }

  @override
  Future<QaWriteResult> askProductQuestion(String productId, String questionText, {String? idempotencyKey}) async {
    askCalls++;
    return const QaWriteResult(id: 'q2', status: 'PUBLISHED', heldMessage: null);
  }

  int answerCalls = 0;
  @override
  Future<SellerQaInbox> sellerQaInbox({int? page}) async => SellerQaInbox(
        page: 1,
        limit: 10,
        total: 1,
        pendingCount: 1,
        avgFirstResponseMinutes: 95,
        questions: [
          SellerQaInboxQuestionsItem(
            id: 'q1',
            questionText: 'فيه ضمان؟',
            askerFirstName: 'أحمد',
            helpfulCount: 0,
            createdAt: '2026-11-30T10:00:00Z',
            answers: const [],
            answered: false,
            productId: 'p1',
            productTitle: 'ساعة يد',
          ),
        ],
      );

  @override
  Future<QaWriteResult> answerProductQuestion(String questionId, String answerText, {String? idempotencyKey}) async {
    answerCalls++;
    return const QaWriteResult(id: 'a2', status: 'PUBLISHED', heldMessage: null);
  }

  @override
  Future<MyQuestionsPage> myQuestions({int? page}) async => MyQuestionsPage(
        page: 1,
        limit: 10,
        questions: [
          MyQuestionsPageQuestionsItem(
            id: 'q9',
            questionText: 'متى يتوفر تاني؟',
            status: 'PENDING',
            holdReason: null,
            helpfulCount: 0,
            createdAt: '2026-11-30T10:00:00Z',
            productId: 'p1',
            productTitle: 'ساعة يد',
            slug: 'sa3a',
          ),
        ],
      );

  final periods = <String>[];
  @override
  Future<SellerDashboard> sellerDashboard({String period = '30d', String? from, String? to}) async {
    periods.add(period);
    return SellerDashboard(
      period: const SellerDashboardPeriod(key: '30d', from: '2026-11-01', to: '2026-11-30'),
      previous: const SellerDashboardPrevious(from: '2026-10-02', to: '2026-10-31'),
      kpis: const SellerDashboardKpis(
        grossSales: 1250000, orderCount: 14, avgOrderValue: 89285, netPayable: 1100000, awaitingShipping: 2,
        returnRate: 0.02, cancelRate: 0.01, ratingAvg: 4.6, ratingCount: 9, avgFirstResponseMinutes: 95, views: 480, conversionRate: 0.029,
      ),
      deltas: const {'netPayable': 12.5, 'grossSales': -3.0, 'orderCount': null, 'views': 4.0},
      daily: const [SellerDashboardDailyItem(day: '2026-11-30', grossSales: 90000, orders: 1)],
      topProducts: const [
        SellerDashboardTopProductsItem(productId: 'p1', title: 'ساعة يد', imageUrl: null, quantity: 5, revenue: 400000, views: 120, conversionRate: 0.04),
      ],
      attention: const SellerDashboardAttention(
        viewsNoSales: [],
        lowStock: [],
        staleQuestions: [SellerDashboardAttentionStaleQuestionsItem(questionId: 'q1', productTitle: 'ساعة يد', questionText: 'فيه ضمان؟', waitingHours: 30)],
      ),
      byCondition: const [
        SellerDashboardByConditionItem(condition: 'NEW', grossSales: 800000, quantity: 9),
        SellerDashboardByConditionItem(condition: 'USED', grossSales: 450000, quantity: 5),
      ],
    );
  }

  @override
  Future<String> sellerOrdersCsv({String period = '30d', String? from, String? to}) async => 'number,total\n1,100\n';
}

Widget _host(MobileApi api, Widget home) => ProviderScope(
      overrides: [mobileApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: EdmnLocalizations.localizationsDelegates,
        supportedLocales: EdmnLocalizations.supportedLocales,
        home: Scaffold(body: home),
      ),
    );

void main() {
  testWidgets('product Q&A section shows the question, seller answer and helpful vote', (t) async {
    final api = _QaApi();
    await t.pumpWidget(_host(api, const SingleChildScrollView(child: ProductQaSection(productId: 'p1', slug: 'sa3a', isUsed: false))));
    await t.pumpAndSettle();
    expect(find.text('المقاس بيطلع مظبوط؟'), findsOneWidget);
    expect(find.text('أيوه مظبوط تمامًا'), findsOneWidget);
    await t.tap(find.byKey(const Key('qa-helpful-question-q1')));
    await t.pumpAndSettle();
    expect(api.helpfulCalls, 1);
  });

  testWidgets('ask sheet submits through the api and reports the result', (t) async {
    final api = _QaApi();
    await t.pumpWidget(_host(api, const SingleChildScrollView(child: ProductQaSection(productId: 'p1', slug: 'sa3a', isUsed: false))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('qa-ask')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('qa-question-text')), 'فيه خصم لو خدت اتنين؟');
    await t.tap(find.byKey(const Key('qa-submit')));
    await t.pumpAndSettle();
    expect(api.askCalls, 1);
  });

  testWidgets('seller inbox lists the pending question and answers inline', (t) async {
    final api = _QaApi();
    await t.pumpWidget(_host(api, const SellerQuestionsScreen()));
    await t.pumpAndSettle();
    expect(find.text('فيه ضمان؟'), findsOneWidget);
    expect(find.byKey(const Key('qa-pending-badge')), findsOneWidget);
    await t.tap(find.byKey(const Key('seller-answer-q1')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('seller-answer-text')), 'أيوه ضمان سنة');
    await t.tap(find.byKey(const Key('seller-answer-submit')));
    await t.pumpAndSettle();
    expect(api.answerCalls, 1);
  });

  testWidgets('my questions shows moderation state', (t) async {
    final api = _QaApi();
    await t.pumpWidget(_host(api, const MyQuestionsScreen()));
    await t.pumpAndSettle();
    expect(find.text('متى يتوفر تاني؟'), findsOneWidget);
    expect(find.text('قيد المراجعة'), findsOneWidget);
  });

  testWidgets('seller dashboard renders KPIs, switches period and exports CSV', (t) async {
    final api = _QaApi();
    await t.pumpWidget(_host(api, const SingleChildScrollView(child: SellerDashboardSection())));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dash-net-payable')), findsOneWidget);
    expect(find.byKey(const Key('dash-delta-12.5')), findsOneWidget);
    expect(find.byKey(const Key('dash-csv')), findsOneWidget);
    await t.tap(find.byKey(const Key('dash-period-7d')));
    await t.pumpAndSettle();
    expect(api.periods, contains('7d'));
  });
}
