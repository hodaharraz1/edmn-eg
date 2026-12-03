/// PKG-WEB-PARITY-01: app-side golden captures for the parity pairs. Each test pumps the real app
/// against FakeMobileApi (the widget-test fake that mirrors the server contract) at 390x844 logical
/// (the same viewport as the web captures) and writes `docs/parity/app-<name>.png` next to the
/// `web-<name>.png` of the same screen. Run:
///   `flutter test test/parity_shots_test.dart --update-goldens`
library;

import 'dart:io';

import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_customer/src/app.dart';
import 'package:edmn_customer/src/common/file_pick.dart';
import 'package:edmn_customer/src/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'customer_app_test.dart' show FakeMobileApi;

final _cfg = BuildConfig(environment: AppEnvironment.local, apiBaseUrl: 'http://localhost', appVersion: '1.2.0');

class _SignedIn extends SignedIn {
  @override
  bool build() => true;
  @override
  void set(bool v) {}
}

class _Picker implements FilePickerService {
  @override
  dynamic noSuchMethod(_) => null;
}

class _Saver implements FileSaverService {
  @override
  dynamic noSuchMethod(_) => null;
}


/// Adds the endpoints FakeMobileApi doesn't cover but parity screens need.
class ParityApi extends FakeMobileApi {
  @override
  Future<Store> store(String slug) async => Store.fromJson({
        'name': 'متجر القاهرة', 'slug': slug, 'description': 'إلكترونيات وأجهزة منزلية', 'verified': true,
        'logoUrl': null, 'bannerUrl': null, 'ratingAvg': 4.7, 'ratingCount': 132, 'positivePercent': 96,
        'memberSince': '2025-01-01T00:00:00Z', 'acceptsVoluntaryReturns': true, 'voluntaryReturnDays': 14,
        'productCount': 24,
        'categories': [{'nameAr': 'إلكترونيات', 'slug': 'electronics'}],
        'reviews': [
          {'id': 'r1', 'rating': 5, 'title': 'ممتاز', 'body': 'تعامل محترم ومنتج أصلي.', 'author': 'أحمد', 'sellerResponse': null, 'createdAt': '2030-01-01T10:00:00Z'},
        ],
      });
  @override
  Future<ProductQuestionsPage> productQuestions(String productId, {int page = 1, String? q}) async => ProductQuestionsPage.fromJson({
        'total': 1, 'page': page, 'limit': 10,
        'questions': [
          {'id': 'q1', 'questionText': 'هل البطارية أصلية وتستحمل الاستخدام اليومي؟', 'askerFirstName': 'محمد', 'helpfulCount': 3, 'createdAt': '2030-01-01T10:00:00Z',
            'answers': [
              {'id': 'a1', 'answerText': 'أيوه أصلية وبضمان المتجر.', 'answererType': 'SELLER', 'answererFirstName': 'المتجر', 'helpfulCount': 2, 'createdAt': '2030-01-02T10:00:00Z'},
            ]},
        ],
      });
  @override
  Future<List<Address>> addresses() async => [
        Address.fromJson({'id': 'ad1', 'label': 'المنزل', 'recipientName': 'أحمد علي', 'phone': '01066666666', 'governorateId': 1, 'city': 'القاهرة', 'district': 'مدينة نصر',
          'street': 'شارع عباس العقاد', 'building': '12', 'floor': '3', 'apartment': '7', 'landmark': null, 'isDefault': true}),
      ];
  @override
  Future<NotificationPreferences> notificationPreferences() async => NotificationPreferences.fromJson({
        'messagesInApp': true, 'messagesSound': true, 'messagesPush': true, 'messagesEmail': false, 'pushPreview': true,
        'ordersPush': true, 'dealsPush': true, 'walletPush': true, 'staffPush': false,
      });
  @override
  Future<IdentityStatus> myIdentity() async =>
      IdentityStatus.fromJson({'status': 'VERIFIED', 'legalName': 'أحمد علي محمد', 'last4': '1234', 'hasFront': true, 'hasBack': true, 'reason': null});
  // PKG-CLASSIFIEDS-01: ads, not products. The warning text is the server's own constant, copied here so the shot
  // shows exactly what the API returns.
  static const _warning = 'متدفعش أي عربون أو فلوس قبل ما تعاين بنفسك وتتأكد من الأوراق. أضمن مش طرف في البيع ده.';
  static Map<String, dynamic> _card(String id, {String status = 'ACTIVE'}) => {
        'id': id, 'section': 'vehicles', 'categorySlug': 'cars-for-sale', 'categoryLabel': 'عربيات للبيع',
        'title': 'تويوتا كورولا 2019 أوتوماتيك', 'pricePiasters': 78500000, 'negotiable': true,
        'specLine': '2019 · 85,000 كم · أوتوماتيك', 'area': 'مدينة نصر', 'governorateName': 'القاهرة',
        'imageUrl': null, 'publishedAt': '2026-11-28T10:00:00Z', 'status': status,
      };

  @override
  Future<GetClassifiedTaxonomyResponse> classifiedTaxonomy() async => GetClassifiedTaxonomyResponse.fromJson({
        'sections': [
          {'slug': 'vehicles', 'label': 'سيارات ومركبات', 'categories': [
            {'slug': 'cars-for-sale', 'label': 'عربيات للبيع'},
            {'slug': 'cars-for-rent', 'label': 'عربيات للإيجار'},
            {'slug': 'motorcycles-vehicles', 'label': 'موتوسيكلات وسكوتر'},
          ]},
          {'slug': 'real-estate', 'label': 'عقارات', 'categories': [
            {'slug': 'apartments-sale', 'label': 'شقق للبيع'},
            {'slug': 'villas', 'label': 'فيلات وتاون هاوس'},
          ]},
        ],
        'safetyWarning': _warning,
        'searchWords': const ['عربية', 'شقة'],
      });

  @override
  Future<BrowseClassifiedsResponse> browseClassifieds({
    String? section,
    String? category,
    int? governorateId,
    String? area,
    int? priceMin,
    int? priceMax,
    String? brand,
    String? model,
    int? yearFrom,
    int? yearTo,
    int? mileageMax,
    String? transmission,
    String? fuel,
    String? listingKind,
    String? propertyType,
    int? areaSqmMin,
    int? areaSqmMax,
    int? roomsMin,
    String? finishing,
    String? sort,
    int page = 1,
  }) async =>
      BrowseClassifiedsResponse.fromJson({'items': [_card('l1'), _card('l2'), _card('l3')], 'total': 3, 'page': page, 'limit': 20});

  @override
  Future<GetClassifiedListingResponse> classifiedListing(String listingId) async => GetClassifiedListingResponse.fromJson({
        ..._card(listingId),
        'description': 'عربية حالتها ممتازة، صيانة دورية في التوكيل، رخصة سارية، ومعاينة في مدينة نصر. الجاد بس.',
        'specs': [
          {'label': 'الماركة', 'value': 'تويوتا'},
          {'label': 'الموديل', 'value': 'كورولا'},
          {'label': 'سنة الصنع', 'value': '2019'},
          {'label': 'الكيلومترات', 'value': '85,000 كم'},
          {'label': 'ناقل الحركة', 'value': 'أوتوماتيك'},
          {'label': 'الوقود', 'value': 'بنزين'},
        ],
        'images': const <String>[],
        'advertiser': {'name': 'أحمد ع.', 'memberSince': '2025-03-01T00:00:00Z'},
        'mine': false,
        'phoneRequest': 'NONE',
        'phone': null,
        'saved': false,
        'safetyWarning': _warning,
        'expiresAt': '2027-01-27T10:00:00Z',
      });

  @override
  Future<MyClassifiedListingsResponse> myClassifiedListings() async => MyClassifiedListingsResponse.fromJson({
        'items': [
          {..._card('l1', status: 'ACTIVE'), 'expiresAt': '2027-01-27T10:00:00Z'},
          {..._card('l2', status: 'PENDING'), 'expiresAt': null},
        ],
        'activeCount': 1,
        'max': 5,
      });

  @override
  Future<MyClassifiedFavoritesResponse> myClassifiedFavorites() async => MyClassifiedFavoritesResponse.fromJson({'items': [_card('l1')]});

  @override
  Future<MyClassifiedPhoneRequestsResponse> myClassifiedPhoneRequests() async => MyClassifiedPhoneRequestsResponse.fromJson({
        'items': [
          {'id': 'pr1', 'listingId': 'l1', 'listingTitle': 'تويوتا كورولا 2019 أوتوماتيك', 'requesterName': 'محمود', 'createdAt': '2026-12-01T09:00:00Z'},
        ],
      });

  @override
  Future<ListSellerOrdersResponse> sellerOrders({String? status, int page = 1}) async => ListSellerOrdersResponse.fromJson({
        'page': page, 'pageSize': 20,
        'items': [
          {'id': 'so1', 'number': '100001-A', 'status': 'PAID', 'paidAt': '2030-01-01T10:00:00Z', 'itemCount': 2, 'thumbnails': <String>[], 'merchandiseSubtotalPiastres': 125050},
        ],
      });
  @override
  Future<ListSellerProductsResponse> sellerProducts({String? status, int page = 1}) async => ListSellerProductsResponse.fromJson({
        'page': page, 'pageSize': 20,
        'items': [
          {'id': 'sp1', 'slug': 'headphones', 'titleAr': 'سماعة لاسلكية', 'status': 'ACTIVE', 'condition': 'NEW', 'imageUrl': null,
            'variants': [
              {'id': 'v1', 'label': 'أسود', 'pricePiastres': 125050, 'stockOnHand': 8, 'reserved': 1, 'available': 7, 'lowStockThreshold': 0, 'active': true},
            ]},
        ],
      });
  @override
  Future<SellerProductEditor> sellerProduct(String id) async => SellerProductEditor.fromJson({
        'id': id, 'slug': 'headphones', 'status': 'ACTIVE', 'isListed': true, 'categoryId': 'c1', 'titleAr': 'سماعة لاسلكية', 'titleEn': null,
        'description': 'سماعة بلوتوث بعزل ضوضاء وبطارية تدوم ٣٠ ساعة.', 'keyFeatures': <String>['بلوتوث 5.3', 'عزل ضوضاء'], 'condition': 'NEW',
        'usedGrade': null, 'conditionNotes': null, 'defects': null, 'includedAccessories': null, 'warrantyInfo': null, 'processingDays': 1,
        'returnPolicyConfirmed': true, 'returnPolicyOverride': false, 'acceptsVoluntaryReturns': true, 'voluntaryReturnDays': 14,
        'attributes': <String, String>{}, 'images': <Map<String, dynamic>>[], 'pendingRevision': false, 'moderationNote': null, 'submissionProblems': <String>[],
        'variants': [
          {'id': 'v1', 'sku': 'HDPH-BLK', 'options': {'اللون': 'أسود'}, 'pricePiastres': 125050, 'compareAtPricePiastres': null, 'stockOnHand': 8, 'reserved': 1, 'lowStockThreshold': 0, 'isActive': true},
        ],
      });
  @override
  Future<SellerQaInbox> sellerQaInbox({int page = 1}) async => SellerQaInbox.fromJson({
        'page': page, 'limit': 10, 'total': 1, 'pendingCount': 1, 'avgFirstResponseMinutes': 45,
        'questions': [
          {'id': 'q1', 'questionText': 'هل البطارية أصلية؟', 'askerFirstName': 'محمد', 'helpfulCount': 3, 'createdAt': '2030-01-01T10:00:00Z', 'answers': <Map<String, dynamic>>[], 'answered': false, 'productId': 'sp1', 'productTitle': 'سماعة لاسلكية'},
        ],
      });
  @override
  Future<GetSellerShippingRatesResponse> shippingRates() async => GetSellerShippingRatesResponse.fromJson({
        'items': [
          {'governorateId': 1, 'enabled': true, 'feePiastres': 5000, 'etaMinDays': 1, 'etaMaxDays': 3},
        ],
      });
  @override
  Future<List<SellerCoupon>> sellerCoupons() async => const [];
  @override
  Future<List<SellerFlashDeal>> sellerFlashDeals() async => const [];
  @override
  Future<SellerApplication> sellerApplication() async => SellerApplication.fromJson({
        'seller': {'status': 'APPROVED', 'type': 'INDIVIDUAL', 'statusReason': null, 'editable': false, 'legalName': 'أحمد علي محمد', 'mobile': '01066666666', 'email': 'ahmed@demo.edmn.local', 'addressLine': null, 'city': 'القاهرة', 'governorateId': 1, 'hasNationalId': true, 'businessLegalName': null, 'businessAddress': null, 'authorizedRepresentative': null, 'store': {'name': 'متجر القاهرة', 'slug': 'cairo', 'description': null, 'returnAddress': null, 'returnGovernorateId': null, 'supportPhone': null}, 'documents': <String>[], 'payout': null},
        'checklist': [
          {'key': 'identity', 'label': 'التحقق من الهوية', 'ok': true},
          {'key': 'store', 'label': 'بيانات المتجر', 'ok': true},
        ],
        'identity': {'status': 'VERIFIED', 'legalName': 'أحمد علي محمد', 'last4': '1234', 'hasFront': true, 'hasBack': true, 'reason': null},
      });
  @override
  Future<RecentlyViewed> recentlyViewed() async => RecentlyViewed(items: [
        ProductCard(id: 'p1', slug: 'headphones', titleAr: 'سماعة لاسلكية', condition: 'NEW', usedGrade: null, minPricePiastres: 125050, compareAtPricePiastres: null,
            inStock: true, ratingAvg: 4.5, ratingCount: 3, store: const ProductCardStore(name: 'متجر القاهرة', slug: 'cairo', verified: true), imageUrl: null, defaultVariantId: 'v1', variantCount: 1),
      ], productIds: ['p1']);
  @override
  Future<MyQuestionsPage> myQuestions({int page = 1}) async => MyQuestionsPage.fromJson({
        'page': page, 'limit': 10,
        'questions': [
          {'id': 'q1', 'questionText': 'هل البطارية أصلية وتستحمل الاستخدام اليومي؟', 'status': 'ANSWERED', 'holdReason': null, 'helpfulCount': 3, 'createdAt': '2030-01-01T10:00:00Z', 'productId': 'p1', 'productTitle': 'سماعة لاسلكية', 'slug': 'headphones'},
        ],
      });
  @override
  Future<ListReceivingAccountsResponse> receivingAccounts() async => ListReceivingAccountsResponse.fromJson({
        'items': [
          {'id': 'ra1', 'type': 'INSTAPAY', 'label': 'إنستاباي ••••ab', 'holderName': 'أحمد علي محمد', 'status': 'APPROVED', 'reviewNote': null, 'createdAt': '2030-01-01T10:00:00Z'},
        ],
      });
  @override
  Future<GetSellerStatementResponse> sellerStatement() async => GetSellerStatementResponse.fromJson({
        'totals': {'grossSalesPiastres': 500000, 'edmnFeesPiastres': 25000, 'refundsPiastres': 0, 'pendingPiastres': 100000, 'ledgerAvailablePiastres': 375000, 'reservedPiastres': 0, 'debtPiastres': 0},
        'rows': [
          {'id': 'st1', 'date': '2030-01-01T10:00:00Z', 'type': 'SALE', 'description': 'مبيعات الطلب #100001-A', 'reference': '#100001-A', 'orderRef': '#100001-A', 'netEffectPiastres': 118800, 'pendingDeltaPiastres': 0, 'availableDeltaPiastres': 118800, 'reservedDeltaPiastres': 0, 'payoutCostPiastres': 0},
        ],
      });
}

/// PKG-QA-FIXES-04: the parity shots are documentation captures taken on a developer machine, and glyph
/// rasterisation is not byte-identical across machines — the CI ubuntu runner drifts by 0.04%-0.42% of
/// pixels on 23 of these images while the layout itself is unchanged. This comparator is installed for
/// this file only: it keeps every shot in the suite and allows that much rendering drift, nothing more.
/// A real visual change (a moved element, a different colour, a missing label) is far above 1% of pixels.
class ParityToleranceComparator extends LocalFileComparator {
  ParityToleranceComparator(super.testFile);

  /// 1% of pixels, roughly three times the worst drift seen on CI.
  static const double tolerance = 0.01;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final ComparisonResult result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final String error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

Future<void> _loadFonts() async {
  final cairo = FontLoader('packages/edmn_design/Cairo');
  cairo.addFont(Future.value(ByteData.view(File('../../packages/edmn_design/fonts/Cairo-Regular.ttf').readAsBytesSync().buffer)));
  await cairo.load();
  final icons = FontLoader('MaterialIcons');
  icons.addFont(Future.value(ByteData.view(File(_materialIconsPath()).readAsBytesSync().buffer)));
  await icons.load();
}

/// Locates the Material Icons font that ships with the Flutter SDK. The path must not be
/// hard-coded: CI and other machines keep the SDK somewhere else. FLUTTER_ROOT wins, then the
/// `flutter` executable on PATH tells us where the SDK lives.
String _materialIconsPath() {
  const rel = 'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  if (fromEnv != null && fromEnv.isNotEmpty) {
    final candidate = File('$fromEnv/$rel');
    if (candidate.existsSync()) return candidate.path;
  }
  final which = Process.runSync('which', ['flutter']);
  if (which.exitCode == 0) {
    final bin = (which.stdout as String).trim();
    if (bin.isNotEmpty) {
      final root = Directory(bin).parent.parent.path;
      final candidate = File('$root/$rel');
      if (candidate.existsSync()) return candidate.path;
    }
  }
  throw StateError(
    'Cannot find MaterialIcons-Regular.otf: set FLUTTER_ROOT or put `flutter` on PATH.',
  );
}

Future<void> _start(WidgetTester t, FakeMobileApi api, {bool signedIn = true}) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(overrides: [
    buildConfigProvider.overrideWithValue(_cfg),
    sessionStoreProvider.overrideWithValue(MemorySessionStore()),
    appPrefsProvider.overrideWithValue(MemoryAppPrefs({'onboarded': '1'})),
    mobileApiProvider.overrideWithValue(api),
    filePickerProvider.overrideWithValue(_Picker()),
    fileSaverProvider.overrideWithValue(_Saver()),
    if (signedIn) signedInProvider.overrideWith(_SignedIn.new),
  ], child: const CustomerApp()));
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String location, String name, {List<String> precache = const []}) async {
  final ctx = t.element(find.byType(Navigator).first);
  GoRouterHelper(ctx).go(location);
  await t.pumpAndSettle();
  // PKG-QA-FIXES-04: asset photos decode asynchronously. Without this the shot can capture the card before
  // the image lands, which is why the classifieds hub was left out of the suite before.
  for (final asset in precache) {
    await t.runAsync(() => precacheImage(AssetImage(asset), ctx));
  }
  if (precache.isNotEmpty) await t.pumpAndSettle();
  if (find.text('حصلت مشكلة').evaluate().isNotEmpty) debugPrint('PARITY-ERROR-STATE: $name');
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../../docs/parity/app-$name.png'));
}

void main() {
  setUpAll(() async {
    goldenFileComparator = ParityToleranceComparator(Uri.parse('test/parity_shots_test.dart'));
    await _loadFonts();
  });

  // name pairs with docs/parity/web-<name>.png. App routes from lib/src/router.dart.
  const screens = <(String, String)>[
    ('/', 'home'),
    ('/categories', 'categories'),
    ('/categories/c1', 'category'),
    ('/products/headphones', 'product'),
    ('/products/headphones/questions', 'product-questions'),
    ('/stores/cairo', 'store'),
    ('/search?q=سماعة', 'search'),
    ('/cart', 'cart'),
    ('/checkout', 'checkout'),
    ('/orders', 'account-orders'),
    ('/orders/o1', 'account-order'),
    ('/payments/pay1', 'account-order-pay'),
    ('/account', 'account'),
    ('/account/profile', 'account-profile'),
    ('/account/security', 'account-security'),
    ('/account/addresses', 'account-addresses'),
    ('/account/addresses/new', 'account-addresses-form'),
    ('/wallet', 'account-wallet'),
    ('/account/wishlist', 'account-wishlist'),
    ('/notifications', 'account-notifications'),
    ('/notifications/settings', 'account-notifications-settings'),
    ('/messages', 'account-messages'),
    ('/messages/c1', 'account-message'),
    ('/deals', 'account-deals'),
    ('/deals/new', 'account-deal-new'),
    ('/deals/d1', 'account-deal'),
    ('/returns', 'account-returns'),
    ('/returns/new', 'account-return-new'),
    ('/returns/r1', 'account-return'),
    ('/disputes', 'account-disputes'),
    ('/disputes/new', 'account-dispute-new'),
    ('/disputes/d1', 'account-dispute'),
    ('/deals/join', 'account-deal-join'),
    ('/account/identity', 'account-identity'),
    ('/account/blocked', 'account-blocked'),
    ('/support', 'account-support-list'),
    ('/support/new', 'account-support-new'),
    ('/support/t1', 'account-support'),
    ('/sign-in', 'login'),
    ('/register', 'register'),
    ('/forgot-password', 'forgot-password'),
    ('/reset-password?token=parity-token', 'reset-password'),
    ('/account/payment-methods', 'account-payments'),
    ('/legal/terms', 'legal'),
    ('/wallet/accounts', 'wallet-accounts'),
    ('/pages/about', 'pages'),
    ('/seller', 'seller-dash'),
    ('/seller/orders', 'seller-orders'),
    ('/seller/orders/so1', 'seller-order'),
    ('/seller/products', 'seller-products'),
    ('/seller/products/new', 'seller-product-new'),
    ('/seller/products/sp1/edit', 'seller-product'),
    ('/seller/messages', 'seller-messages'),
    ('/seller/messages/c1', 'seller-message'),
    ('/seller/returns', 'seller-returns'),
    ('/seller/returns/ret1', 'seller-return'),
    ('/seller/questions', 'seller-questions'),
    ('/seller/shipping', 'seller-shipping'),
    ('/seller/store', 'seller-store'),
    ('/seller/funds', 'seller-balance'),
    ('/seller/promotions', 'seller-promotions'),
    ('/seller/payouts', 'seller-withdrawals'),
    ('/seller/apply', 'seller-onboarding'),
    ('/seller/disputes', 'seller-disputes'),
    ('/seller/disputes/d1', 'seller-dispute'),
    ('/account/recently-viewed', 'account-recently-viewed'),
    ('/reorder', 'account-reorder'),
    ('/account/devices', 'account-devices'),
    ('/account/deletion', 'account-deletion'),
    ('/account/questions', 'account-questions'),
    ('/reviews/new?so=so1', 'account-review-new'),
    ('/wallet/activity', 'account-wallet-activity'),
    ('/wallet/activity/act1', 'account-wallet-activity-detail'),
    ('/wallet/deposit', 'account-wallet-deposit'),
    ('/wallet/payout', 'account-wallet-payout'),
    ('/seller/statement', 'seller-statement'),
    // PKG-CLASSIFIEDS-01
    ('/classifieds/vehicles', 'classifieds-vehicles'),
    ('/classifieds/listing/l1', 'classifieds-listing'),
    ('/classifieds/mine', 'classifieds-mine'),
    ('/classifieds/new', 'classifieds-new'),
  ];
  for (final (location, name) in screens) {
    testWidgets('shot $name ($location)', (t) async {
      final api = ParityApi();
      await _start(t, api, signedIn: !const {'login', 'register', 'forgot-password'}.contains(name));
      await _shot(t, location, name);
    });
  }

  // PKG-QA-FIXES-04: the classifieds hub renders two section photos; both are precached so the capture is
  // deterministic instead of racing the image decode.
  testWidgets('shot classifieds-hub (/classifieds)', (t) async {
    final api = ParityApi();
    await _start(t, api);
    await _shot(t, '/classifieds', 'classifieds-hub', precache: const [
      'assets/categories/vehicles.jpg',
      'assets/categories/real-estate.jpg',
    ]);
  });
  test('ZZ seller fakes parse', () async {
    final api = ParityApi();
    final failures = <String>[];
    for (final f in <String, Future Function()>{
      'sellerProducts': () => api.sellerProducts(),
      'sellerProduct': () => api.sellerProduct('sp1'),
      'sellerQaInbox': () => api.sellerQaInbox(),
      'sellerApplication': () => api.sellerApplication(),
    }.entries) {
      try { await f.value(); } catch (e) { failures.add('${f.key}: ${e.toString()}'); }
    }
    expect(failures, isEmpty);
  });
}
