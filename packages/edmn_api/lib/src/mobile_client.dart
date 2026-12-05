import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:edmn_core/edmn_core.dart';

import 'generated/mobile_api.dart';
import 'http.dart';

/// Typed calls for the Customer App. Paths come from the generated contract; every failure surfaces as [ApiFailure].
class MobileApi {
  MobileApi(this.client);
  final ApiClient client;

  // ── Public, read-only ───────────────────────────────────────────────────────────────────────────────────────
  Future<AppConfig> appConfig() async => AppConfig.fromJson(await client.getJson(MobileApiPaths.getAppConfig.path));
  Future<ListCategoriesResponse> categories() async => ListCategoriesResponse.fromJson(await client.getJson(MobileApiPaths.listCategories.path));
  Future<SearchProductsResponse> searchProducts({String? q, String? categoryId, String? sort, String? condition, String? storeSlug, bool? inStock, int page = 1, int pageSize = 24}) async =>
      SearchProductsResponse.fromJson(await client.getJson(MobileApiPaths.searchProducts.path, query: {
        if (q != null && q.isNotEmpty) 'q': q,
        'categoryId': ?categoryId,
        'sort': ?sort,
        'condition': ?condition,
        'storeSlug': ?storeSlug,
        if (inStock != null) 'inStock': '$inStock',
        'page': page,
        'pageSize': pageSize,
      }));
  Future<List<ListGovernoratesResponseItemsItem>> governorates() async => ListGovernoratesResponse.fromJson(await client.getJson(MobileApiPaths.listGovernorates.path)).items;
  /// Help / FAQ page authored in the admin CMS (404 when not published).
  Future<GetContentPageResponse> contentPage(String slug) async =>
      GetContentPageResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getContentPage.path, {'slug': slug})));
  Future<LegalDocument> legalDocument(String slug) async => LegalDocument.fromJson(await client.getJson(fillPath(MobileApiPaths.getLegalDocument.path, {'slug': slug})));
  Future<ProductDetail> product(String slug) async => ProductDetail.fromJson(await client.getJson(fillPath(MobileApiPaths.getProduct.path, {'slug': slug})));
  Future<ListProductReviewsResponse> productReviews(String slug) async =>
      ListProductReviewsResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.listProductReviews.path, {'slug': slug})));
  Future<Store> store(String slug) async => Store.fromJson(await client.getJson(fillPath(MobileApiPaths.getStore.path, {'slug': slug})));

  // ── Auth (credential responses are adopted by the client; never cached or logged) ──────────────────────────
  Future<SessionResult> login({required String identifier, required String password, required DeviceInfo device, String? captchaToken}) async {
    final r = SessionResult.fromJson(
        await client.sendJson('POST', MobileApiPaths.login.path, body: LoginRequest(identifier: identifier, password: password, device: device, captchaToken: captchaToken).toJson(), skipAuth: true));
    await client.adoptTokens(SessionTokens.fromJson(r.tokens.toJson()));
    return r;
  }

  Future<void> logout() async {
    try {
      await client.sendJson('POST', MobileApiPaths.logout.path);
    } finally {
      await client.clearSession();
    }
  }

  Future<Profile> me() async => Profile.fromJson(await client.getJson(MobileApiPaths.getMe.path));
  Future<ListMySessionsResponse> mySessions() async => ListMySessionsResponse.fromJson(await client.getJson(MobileApiPaths.listMySessions.path));
  Future<void> revokeSession(String sessionId, {required String idempotencyKey}) =>
      client.sendJson('DELETE', fillPath(MobileApiPaths.revokeMySession.path, {'sessionId': sessionId}), idempotencyKey: idempotencyKey);
  Future<int> revokeOtherSessions({required String idempotencyKey}) async =>
      RevokeMyOtherSessionsResponse.fromJson(await client.sendJson('POST', MobileApiPaths.revokeMyOtherSessions.path, idempotencyKey: idempotencyKey)).revoked;

  Future<SessionResult> register({required String fullName, required String phone, required String email, required String password, bool marketingConsent = false, required DeviceInfo device}) async {
    final r = SessionResult.fromJson(await client.sendJson('POST', MobileApiPaths.register.path,
        body: RegisterRequest(fullName: fullName, email: email, phone: phone, password: password, marketingConsent: marketingConsent, device: device).toJson(), skipAuth: true));
    await client.adoptTokens(SessionTokens.fromJson(r.tokens.toJson()));
    return r;
  }

  // ── PKG-ENGAGE-01: Google / Apple sign-in (the server verifies the provider's signed token) ────────────────
  Future<AuthProviders> authProviders() async => AuthProviders.fromJson(await client.getJson(MobileApiPaths.authProviders.path));

  /// Signs in (or creates an account) with an ID token minted by the provider's native SDK.
  Future<SocialSignInResult> socialSignIn({required String provider, required String idToken, required DeviceInfo device, String? nonce, String? fullName}) async {
    final r = SocialSignInResult.fromJson(await client.sendJson('POST', MobileApiPaths.socialSignIn.path, skipAuth: true, body: {
      'provider': provider,
      'idToken': idToken,
      'device': device.toJson(),
      'nonce': ?nonce,
      'fullName': ?fullName,
    }));
    await _adoptIfSignedIn(r);
    return r;
  }

  /// Links a provider identity to an EXISTING account, confirmed by that account's password.
  Future<SocialSignInResult> socialLink({required String linkToken, required String password, required DeviceInfo device}) async {
    final r = SocialSignInResult.fromJson(await client.sendJson('POST', MobileApiPaths.socialLink.path, skipAuth: true,
        body: {'linkToken': linkToken, 'password': password, 'device': device.toJson()}));
    await _adoptIfSignedIn(r);
    return r;
  }

  /// Adds a mobile number to my own account (asked once after a first social sign-in). Stored unverified.
  Future<void> setMyPhone(String phone) => client.sendJson('POST', MobileApiPaths.setMyPhone.path, body: {'phone': phone});

  Future<void> _adoptIfSignedIn(SocialSignInResult r) async {
    final s = r.session;
    if (r.status == 'SIGNED_IN' && s != null) await client.adoptTokens(SessionTokens.fromJson(s.tokens.toJson()));
  }

  /// Always answers OK (the server never reveals whether the account exists).
  Future<void> forgotPassword(String identifier) => client.sendJson('POST', MobileApiPaths.forgotPassword.path, body: {'identifier': identifier}, skipAuth: true);

  // ── Account ────────────────────────────────────────────────────────────────────────────────────────────────
  /// Marketing consent is OFF by default; changeable anytime here (a dated consent event is logged server-side).
  Future<Profile> updateMe({required String fullName, bool? marketingOptIn}) async =>
      Profile.fromJson(await client.sendJson('PATCH', MobileApiPaths.updateMe.path, body: {'fullName': fullName, 'marketingOptIn': ?marketingOptIn}));

  /// Every other device is signed out; this device receives new tokens.
  Future<void> changePassword({required String current, required String next}) async {
    final tokens = await client.sendJson('POST', MobileApiPaths.changePassword.path, body: {'current': current, 'next': next});
    await client.adoptTokens(SessionTokens.fromJson(tokens));
  }

  // ── Account deletion request (C30) ───────────────────────────────────────────────────────────────────────────
  /// Asks EDMN to close the account. While anything is open (orders, deals, disputes, wallet balance, payouts) the
  /// server refuses with validation_failed; the Arabic reasons are in the failure's fieldErrors['blockers'].
  Future<RequestAccountDeletionResponse> requestAccountDeletion({String? reason, required String idempotencyKey}) async => RequestAccountDeletionResponse.fromJson(
      await client.sendJson('POST', MobileApiPaths.requestAccountDeletion.path, body: RequestAccountDeletionRequest(reason: reason).toJson(), idempotencyKey: idempotencyKey));
  Future<GetAccountDeletionRequestResponse> accountDeletionRequest() async =>
      GetAccountDeletionRequestResponse.fromJson(await client.getJson(MobileApiPaths.getAccountDeletionRequest.path));
  Future<CancelAccountDeletionRequestResponse> cancelAccountDeletionRequest({required String idempotencyKey}) async =>
      CancelAccountDeletionRequestResponse.fromJson(await client.sendJson('POST', MobileApiPaths.cancelAccountDeletionRequest.path, idempotencyKey: idempotencyKey));

  // ── Device push token (PKG-PUSH-01): registration only; the server sends nothing while the flag is OFF ──────
  /// [provider] tells the server which SDK issued the token (firebase_messaging = FCM on both platforms — the default).
  Future<SaveMyPushTokenResponse> registerPushToken({required String token, String? provider, required String idempotencyKey}) async =>
      SaveMyPushTokenResponse.fromJson(await client.sendJson('POST', MobileApiPaths.saveMyPushToken.path, body: SaveMyPushTokenRequest(token: token, provider: provider).toJson(), idempotencyKey: idempotencyKey));
  Future<DeleteMyPushTokenResponse> unregisterPushToken({required String idempotencyKey}) async =>
      DeleteMyPushTokenResponse.fromJson(await client.sendJson('DELETE', MobileApiPaths.deleteMyPushToken.path, idempotencyKey: idempotencyKey));
  Future<MyPushTokenStatusResponse> pushTokenStatus() async => MyPushTokenStatusResponse.fromJson(await client.getJson(MobileApiPaths.myPushTokenStatus.path));

  Future<void> sendVerificationCode(String channel) => client.sendJson('POST', MobileApiPaths.sendVerificationCode.path, body: {'channel': channel});
  Future<Profile> confirmVerificationCode(String channel, String code) async =>
      Profile.fromJson(await client.sendJson('POST', MobileApiPaths.confirmVerificationCode.path, body: {'channel': channel, 'code': code}));

  // ── Addresses ──────────────────────────────────────────────────────────────────────────────────────────────
  Future<List<Address>> addresses() async => ListAddressesResponse.fromJson(await client.getJson(MobileApiPaths.listAddresses.path)).items;
  Future<String> createAddress(CreateAddressRequest a, {required String idempotencyKey}) async =>
      CreateAddressResponse.fromJson(await client.sendJson('POST', MobileApiPaths.createAddress.path, body: a.toJson(), idempotencyKey: idempotencyKey)).id;
  Future<void> updateAddress(String id, CreateAddressRequest a) => client.sendJson('PUT', fillPath(MobileApiPaths.updateAddress.path, {'addressId': id}), body: a.toJson());
  Future<void> deleteAddress(String id, {required String idempotencyKey}) =>
      client.sendJson('DELETE', fillPath(MobileApiPaths.deleteAddress.path, {'addressId': id}), idempotencyKey: idempotencyKey);

  // ── Geo (map address picker) ────────────────────────────────────────────────────────────────────────────────
  Future<GeoReverse> geoReverse(double lat, double lng) async =>
      GeoReverse.fromJson(await client.sendJson('POST', MobileApiPaths.geoReverse.path, body: {'lat': lat, 'lng': lng}));
  Future<List<GeoSearchResponseItemsItem>> geoSearch(String q) async =>
      GeoSearchResponse.fromJson(await client.getJson(MobileApiPaths.geoSearch.path, query: {'q': q})).items;

  // ── Cart (server-priced) ───────────────────────────────────────────────────────────────────────────────────
  Future<Cart> cart({int? governorateId}) async => Cart.fromJson(await client.getJson(MobileApiPaths.getCart.path, query: {'governorateId': ?governorateId}));
  Future<int> addToCart(String variantId, int quantity, {required String idempotencyKey}) async => AddCartItemResponse.fromJson(await client
          .sendJson('POST', MobileApiPaths.addCartItem.path, body: {'variantId': variantId, 'quantity': quantity}, idempotencyKey: idempotencyKey))
      .quantity;
  Future<void> setCartQuantity(String variantId, int quantity) =>
      client.sendJson('PUT', fillPath(MobileApiPaths.setCartItemQuantity.path, {'variantId': variantId}), body: {'quantity': quantity});
  Future<void> acknowledgeCartPrices() => client.sendJson('POST', MobileApiPaths.acknowledgeCartPrices.path);
  /// PKG-CLEARCART-01: empties the whole cart (items + coupon). Naturally idempotent.
  Future<void> clearCart({required String idempotencyKey}) => client.sendJson('DELETE', MobileApiPaths.clearCart.path, idempotencyKey: idempotencyKey);

  // ── Cart coupon (PKG-PROMO-01) ─────────────────────────────────────────────────────────────────────────────
  /// Attaches a coupon code; the server validates and computes the discount on every cart view.
  /// Attempts are rate limited and failures are generic — the app displays [Cart.couponErrorAr] as returned.
  Future<void> setCartCoupon(String code, {int? governorateId}) =>
      client.sendJson('PUT', MobileApiPaths.setCartCoupon.path, body: {'code': code, 'governorateId': ?governorateId});
  Future<void> clearCartCoupon() => client.sendJson('DELETE', MobileApiPaths.clearCartCoupon.path);

  // ── Flash deals & public coupons (PKG-PROMO-01) ────────────────────────────────────────────────────────────
  Future<List<FlashDealCard>> flashDeals() async => ListFlashDealsResponse.fromJson(await client.getJson(MobileApiPaths.listFlashDeals.path)).items;
  Future<List<PublicCoupon>> publicCoupons() async => ListPublicCouponsResponse.fromJson(await client.getJson(MobileApiPaths.listPublicCoupons.path)).items;

  // ── Seller Center: coupons & flash deals (PKG-PROMO-01; own store only, enforced server-side) ───────────────
  Future<List<SellerCoupon>> sellerCoupons() async => ListSellerCouponsResponse.fromJson(await client.getJson(MobileApiPaths.listSellerCoupons.path)).items;
  Future<SellerCoupon> createSellerCoupon(CreateSellerCouponRequest r, {required String idempotencyKey}) async =>
      SellerCoupon.fromJson(await client.sendJson('POST', MobileApiPaths.createSellerCoupon.path, body: r.toJson(), idempotencyKey: idempotencyKey));
  Future<SellerCoupon> setSellerCouponPaused(String couponId, bool paused) async =>
      SellerCoupon.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.setSellerCouponPaused.path, {'couponId': couponId}), body: {'paused': paused}));
  Future<List<SellerFlashDeal>> sellerFlashDeals() async => ListSellerFlashDealsResponse.fromJson(await client.getJson(MobileApiPaths.listSellerFlashDeals.path)).items;
  Future<void> submitSellerFlashDeal(SubmitSellerFlashDealRequest r, {required String idempotencyKey}) =>
      client.sendJson('POST', MobileApiPaths.submitSellerFlashDeal.path, body: r.toJson(), idempotencyKey: idempotencyKey);

  // ── Checkout and orders ────────────────────────────────────────────────────────────────────────────────────
  /// PKG-LOCATION-03: [governorateId] prices the quote for a location picked WITHOUT an address (the buyer sees
  /// the shipping cost before typing a name or a phone); it is ignored when [addressId] is sent.
  Future<Checkout> checkout({String? addressId, int? governorateId}) async =>
      Checkout.fromJson(await client.getJson(MobileApiPaths.getCheckout.path, query: {'addressId': ?addressId, 'governorateId': ?governorateId}));

  /// [checkoutKey] identifies THIS checkout: retries with the same key return the same order (never a second one).
  Future<PlaceOrderResponse> placeOrder(PlaceOrderRequest r) async => PlaceOrderResponse.fromJson(await client.sendJson('POST', MobileApiPaths.placeOrder.path, body: r.toJson()));
  Future<ListOrdersResponse> orders({int page = 1}) async => ListOrdersResponse.fromJson(await client.getJson(MobileApiPaths.listOrders.path, query: {'page': page}));
  Future<Order> order(String id) async => Order.fromJson(await client.getJson(fillPath(MobileApiPaths.getOrder.path, {'orderId': id})));

  /// PKG-SHIPPING-01: the order's «إيصال طلب» PDF bytes (generated once, cached server-side; owner only).
  Future<Uint8List> orderReceipt(String orderId) async {
    final r = await client.getJson(fillPath(MobileApiPaths.getOrderReceipt.path, {'orderId': orderId}));
    return file(r['fileId'] as String);
  }
  Future<void> cancelUnpaidOrder(String id, {required String idempotencyKey}) =>
      client.sendJson('POST', fillPath(MobileApiPaths.cancelUnpaidOrder.path, {'orderId': id}), idempotencyKey: idempotencyKey);
  Future<void> confirmReceipt(String sellerOrderId, {required String idempotencyKey}) =>
      client.sendJson('POST', fillPath(MobileApiPaths.confirmReceipt.path, {'sellerOrderId': sellerOrderId}), idempotencyKey: idempotencyKey);
  Future<String> requestCancellation(String sellerOrderId, String note, {required String idempotencyKey}) async => RequestCancellationResponse.fromJson(await client.sendJson(
          'POST', fillPath(MobileApiPaths.requestCancellation.path, {'sellerOrderId': sellerOrderId}),
          body: {'note': note}, idempotencyKey: idempotencyKey))
      .status;
  Future<void> reportOrderProblem(String sellerOrderId, String kind, String description, {required String idempotencyKey}) => client.sendJson(
      'POST', fillPath(MobileApiPaths.reportOrderProblem.path, {'sellerOrderId': sellerOrderId}),
      body: {'kind': kind, 'description': description}, idempotencyKey: idempotencyKey);

  // ── Manual payment ─────────────────────────────────────────────────────────────────────────────────────────
  Future<GetPaymentResponse> payment(String id) async => GetPaymentResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getPayment.path, {'paymentId': id})));

  /// Uploads the receipt (multipart). The server only QUEUES it for staff review; it never marks the payment paid.
  /// [clientKey] is this submission's idempotency key: reuse it when retrying the same upload.
  Future<void> submitPaymentProof(String paymentId,
          {required Uint8List bytes, required String fileName, required String claimedAmount, String? reference, String? payerName, required String clientKey}) =>
      client.guard((d) => d.post<dynamic>(fillPath(MobileApiPaths.submitPaymentProof.path, {'paymentId': paymentId}),
          data: FormData.fromMap({
            'claimedAmount': claimedAmount,
            if (reference != null && reference.isNotEmpty) 'reference': reference,
            if (payerName != null && payerName.isNotEmpty) 'payerName': payerName,
            'clientKey': clientKey,
            'proof': MultipartFile.fromBytes(bytes, filename: fileName),
          }),
          options: Options(contentType: 'multipart/form-data')));

  /// Private file bytes (receipts, evidence) the signed-in user may read. Never cached to disk by the client.
  Future<Uint8List> file(String fileId) => client.guard((d) async =>
      Uint8List.fromList((await d.get<List<int>>(fillPath(MobileApiPaths.getFile.path, {'fileId': fileId}), options: Options(responseType: ResponseType.bytes))).data!));

  // ── Seller Center (same app; the store is the session user's membership) ─────────────────────────────────
  Future<GetMySellerMembershipResponse> sellerMembership() async => GetMySellerMembershipResponse.fromJson(await client.getJson(MobileApiPaths.getMySellerMembership.path));
  Future<GetSellerHomeResponse> sellerHome() async => GetSellerHomeResponse.fromJson(await client.getJson(MobileApiPaths.getSellerHome.path));
  Future<ListSellerOrdersResponse> sellerOrders({String? status, int page = 1}) async =>
      ListSellerOrdersResponse.fromJson(await client.getJson(MobileApiPaths.listSellerOrders.path, query: {'status': ?status, 'page': page}));
  Future<SellerOrder> sellerOrder(String id) async => SellerOrder.fromJson(await client.getJson(fillPath(MobileApiPaths.getSellerOrder.path, {'sellerOrderId': id})));

  /// One fulfilment step; the server refuses a step that is not in the order's allowedActions.
  Future<SellerOrder> sellerOrderStep(String id, String step, {String? note, required String idempotencyKey}) async => SellerOrder.fromJson(await client.sendJson(
      'POST', fillPath(MobileApiPaths.runSellerOrderStep.path, {'sellerOrderId': id}),
      body: {'step': step, if (note != null && note.isNotEmpty) 'note': note}, idempotencyKey: idempotencyKey));

  Future<SellerOrder> saveSellerShipment(String id,
          {required String carrierName, String? trackingNumber, required DateTime shippedAt, Uint8List? waybill, String? waybillName, required String idempotencyKey}) async =>
      SellerOrder.fromJson(await client.guard((d) async => (await d.post<Map<String, dynamic>>(fillPath(MobileApiPaths.saveSellerShipment.path, {'sellerOrderId': id}),
              data: FormData.fromMap({
                'carrierName': carrierName,
                if (trackingNumber != null && trackingNumber.isNotEmpty) 'trackingNumber': trackingNumber,
                'shippedAt': shippedAt.toUtc().toIso8601String(),
                if (waybill != null) 'waybill': MultipartFile.fromBytes(waybill, filename: waybillName ?? 'waybill.jpg'),
              }),
              options: Options(contentType: 'multipart/form-data', headers: {'idempotency-key': idempotencyKey})))
          .data!));

  Future<ListSellerProductsResponse> sellerProducts({String? status, int page = 1}) async =>
      ListSellerProductsResponse.fromJson(await client.getJson(MobileApiPaths.listSellerProducts.path, query: {'status': ?status, 'page': page}));
  Future<SetSellerVariantStockResponse> setVariantStock(String variantId, int stockOnHand) async => SetSellerVariantStockResponse.fromJson(
      await client.sendJson('PUT', fillPath(MobileApiPaths.setSellerVariantStock.path, {'variantId': variantId}), body: {'stockOnHand': stockOnHand}));

  /// Read-only funds position (finance.view).
  Future<GetSellerFundsResponse> sellerFunds() async => GetSellerFundsResponse.fromJson(await client.getJson(MobileApiPaths.getSellerFunds.path));

  // ── Seller setup: identity, application, products, shipping, store, payout REQUESTS ─────────────────────────
  Future<Map<String, dynamic>> _multipart(String path, {required Map<String, String> fields, Map<String, List<(Uint8List, String)>> files = const {}, required String? idempotencyKey}) =>
      client.guard((d) async {
        final form = FormData.fromMap(fields);
        for (final e in files.entries) {
          for (final (bytes, name) in e.value) {
            form.files.add(MapEntry(e.key, MultipartFile.fromBytes(bytes, filename: name)));
          }
        }
        return (await d.post<Map<String, dynamic>>(path, data: form, options: Options(contentType: 'multipart/form-data', headers: {'idempotency-key': ?idempotencyKey}))).data!;
      });

  Future<IdentityStatus> myIdentity() async => IdentityStatus.fromJson(await client.getJson(MobileApiPaths.getMyIdentity.path));
  Future<IdentityStatus> submitIdentity({required String legalName, required String nationalId, (Uint8List, String)? front, (Uint8List, String)? back, required String idempotencyKey}) async =>
      IdentityStatus.fromJson(await _multipart(MobileApiPaths.submitMyIdentity.path,
          fields: {'legalName': legalName, 'nationalId': nationalId}, files: {'front': [?front], 'back': [?back]}, idempotencyKey: idempotencyKey));

  Future<SellerApplication> sellerApplication() async => SellerApplication.fromJson(await client.getJson(MobileApiPaths.getSellerApplication.path));
  Future<SellerApplication> startSellerApplication(String type) async =>
      SellerApplication.fromJson(await client.sendJson('POST', MobileApiPaths.startSellerApplication.path, body: {'type': type}));
  Future<SellerApplication> saveApplicationIdentity(Map<String, dynamic> body) async =>
      SellerApplication.fromJson(await client.sendJson('PUT', MobileApiPaths.saveSellerApplicationIdentity.path, body: body));
  Future<SellerApplication> saveApplicationBusiness(Map<String, dynamic> body) async =>
      SellerApplication.fromJson(await client.sendJson('PUT', MobileApiPaths.saveSellerApplicationBusiness.path, body: body));
  Future<SellerApplication> saveApplicationStore(Map<String, String> fields, {(Uint8List, String)? logo, required String idempotencyKey}) async =>
      SellerApplication.fromJson(await _multipart(MobileApiPaths.saveSellerApplicationStore.path, fields: fields, files: {'logo': [?logo]}, idempotencyKey: idempotencyKey));
  Future<SellerApplication> uploadApplicationDocument(String kind, (Uint8List, String) file, {required String idempotencyKey}) async =>
      SellerApplication.fromJson(await _multipart(MobileApiPaths.uploadSellerApplicationDocument.path, fields: {'kind': kind}, files: {'file': [file]}, idempotencyKey: idempotencyKey));
  Future<SellerApplication> addPayoutAccount(Map<String, dynamic> body, {required String idempotencyKey}) async =>
      SellerApplication.fromJson(await client.sendJson('POST', MobileApiPaths.addSellerPayoutAccount.path, body: body, idempotencyKey: idempotencyKey));
  Future<SellerApplication> submitSellerApplication({required String idempotencyKey}) async =>
      SellerApplication.fromJson(await client.sendJson('POST', MobileApiPaths.submitSellerApplication.path, body: {'acceptAgreement': true}, idempotencyKey: idempotencyKey));

  Future<GetCategoryAttributesResponse> categoryAttributes(String categoryId) async =>
      GetCategoryAttributesResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getCategoryAttributes.path, {'categoryId': categoryId})));
  Future<SellerProductEditor> sellerProduct(String id) async => SellerProductEditor.fromJson(await client.getJson(fillPath(MobileApiPaths.getSellerProduct.path, {'productId': id})));
  Future<SellerProductEditor> createSellerProduct({required String categoryId, required String titleAr, required String condition, required String idempotencyKey}) async =>
      SellerProductEditor.fromJson(await client.sendJson('POST', MobileApiPaths.createSellerProduct.path,
          body: {'categoryId': categoryId, 'titleAr': titleAr, 'condition': condition}, idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> saveProductDetails(String id, Map<String, dynamic> body) async =>
      SellerProductEditor.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.saveSellerProductDetails.path, {'productId': id}), body: body));
  Future<SellerProductEditor> saveProductLogistics(String id, Map<String, dynamic> body) async =>
      SellerProductEditor.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.saveSellerProductLogistics.path, {'productId': id}), body: body));
  Future<SellerProductEditor> addProductImages(String id, List<(Uint8List, String)> images, {bool actualItem = false, required String idempotencyKey}) async =>
      SellerProductEditor.fromJson(await _multipart(fillPath(MobileApiPaths.addSellerProductImages.path, {'productId': id}),
          fields: {'isActualItem': '$actualItem'}, files: {'images': images}, idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> deleteProductImage(String id, String fileId, {required String idempotencyKey}) async => SellerProductEditor.fromJson(await client
      .sendJson('DELETE', fillPath(MobileApiPaths.deleteSellerProductImage.path, {'productId': id, 'fileId': fileId}), idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> saveProductVariants(String id, List<Map<String, dynamic>> variants) async =>
      SellerProductEditor.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.saveSellerProductVariants.path, {'productId': id}), body: {'variants': variants}));
  Future<SellerProductEditor> submitProduct(String id, {required String idempotencyKey}) async =>
      SellerProductEditor.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.submitSellerProduct.path, {'productId': id}), idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> setProductListed(String id, bool listed, {required String idempotencyKey}) async => SellerProductEditor.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.setSellerProductVisibility.path, {'productId': id}), body: {'listed': listed}, idempotencyKey: idempotencyKey));

  Future<GetSellerShippingRatesResponse> shippingRates() async => GetSellerShippingRatesResponse.fromJson(await client.getJson(MobileApiPaths.getSellerShippingRates.path));
  Future<GetSellerShippingRatesResponse> saveShippingRates(List<Map<String, dynamic>> items) async =>
      GetSellerShippingRatesResponse.fromJson(await client.sendJson('PUT', MobileApiPaths.saveSellerShippingRates.path, body: {'items': items}));
  Future<SellerStoreSettings> storeSettings() async => SellerStoreSettings.fromJson(await client.getJson(MobileApiPaths.getSellerStoreSettings.path));
  /// Logo and/or banner (images; validated, re-encoded and malware-gated by the server). One key per intent.
  Future<SellerStoreSettings> saveStoreMedia({(Uint8List, String)? logo, (Uint8List, String)? banner, required String idempotencyKey}) async => SellerStoreSettings.fromJson(await _multipart(
      MobileApiPaths.saveSellerStoreMedia.path,
      fields: const {},
      files: {'logo': ?(logo == null ? null : [logo]), 'banner': ?(banner == null ? null : [banner])},
      idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> archiveProduct(String id, {required String idempotencyKey}) async =>
      SellerProductEditor.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.archiveSellerProduct.path, {'productId': id}), idempotencyKey: idempotencyKey));
  Future<SellerProductEditor> markProductOutOfStock(String id, {required String idempotencyKey}) async =>
      SellerProductEditor.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.markSellerProductOutOfStock.path, {'productId': id}), idempotencyKey: idempotencyKey));
  Future<SellerStoreSettings> saveStoreSettings(Map<String, dynamic> body) async =>
      SellerStoreSettings.fromJson(await client.sendJson('PUT', MobileApiPaths.saveSellerStoreSettings.path, body: body));

  /// Payout REQUESTS only — EDMN staff review (two people) and transfer; the app never moves money.
  Future<ListSellerPayoutRequestsResponse> payoutRequests() async => ListSellerPayoutRequestsResponse.fromJson(await client.getJson(MobileApiPaths.listSellerPayoutRequests.path));
  Future<PreviewSellerPayoutRequestResponse> previewPayout(int amountPiastres) async =>
      PreviewSellerPayoutRequestResponse.fromJson(await client.sendJson('POST', MobileApiPaths.previewSellerPayoutRequest.path, body: {'amountPiastres': amountPiastres}));
  Future<CreateSellerPayoutRequestResponse> requestPayout(int amountPiastres, {required String clientKey}) async => CreateSellerPayoutRequestResponse.fromJson(
      await client.sendJson('POST', MobileApiPaths.createSellerPayoutRequest.path, body: {'amountPiastres': amountPiastres, 'clientKey': clientKey}));
  Future<ListSellerPayoutRequestsResponse> cancelPayoutRequest(String id, {required String idempotencyKey}) async => ListSellerPayoutRequestsResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.cancelSellerPayoutRequest.path, {'requestId': id}), idempotencyKey: idempotencyKey));

  // ── Protected Deal (أضمن صفقة) ───────────────────────────────────────────────────────────────────────────────
  String _deal(String p, String id) => fillPath(p, {'dealId': id});
  Future<ListDealsResponse> deals() async => ListDealsResponse.fromJson(await client.getJson(MobileApiPaths.listDeals.path));
  Future<ProtectedDeal> deal(String id) async => ProtectedDeal.fromJson(await client.getJson(_deal(MobileApiPaths.getDeal.path, id)));
  Future<ProtectedDeal> createDeal(Map<String, dynamic> step1, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', MobileApiPaths.createDeal.path, body: step1, idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> saveDealStep(String id, int step, Map<String, dynamic> body) async =>
      ProtectedDeal.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.saveDealStep.path, {'dealId': id, 'step': '$step'}), body: body));
  Future<ProtectedDeal> addDealPhotos(String id, List<(Uint8List, String)> photos, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await _multipart(_deal(MobileApiPaths.addDealPhotos.path, id), fields: {}, files: {'photos': photos}, idempotencyKey: idempotencyKey));
  /// Returns the bearer invitation link (share it; never log it).
  Future<InviteDealSellerResponse> inviteDealSeller(String id) async =>
      InviteDealSellerResponse.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.inviteDealSeller.path, id), body: {'acceptTerms': true}));
  Future<RefreshDealInvitationResponse> refreshDealInvitation(String id) async =>
      RefreshDealInvitationResponse.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.refreshDealInvitation.path, id)));
  Future<ProtectedDeal> revokeDealInvitation(String id, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.revokeDealInvitation.path, id), idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> claimDealInvitation(String token) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', MobileApiPaths.claimDealInvitation.path, body: {'token': token}));
  Future<void> declineDeal(String id, String reason, {required String idempotencyKey}) =>
      client.sendJson('POST', _deal(MobileApiPaths.declineDealInvitation.path, id), body: {'reason': reason}, idempotencyKey: idempotencyKey);
  Future<ProtectedDeal> submitDealOffer(String id, Map<String, dynamic> body, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.submitDealOffer.path, id), body: {...body, 'acceptTerms': true}, idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> respondDealOffer(String id, int version, String decision, {Map<String, dynamic>? change, required String idempotencyKey}) async => ProtectedDeal.fromJson(
      await client.sendJson('POST', _deal(MobileApiPaths.respondDealOffer.path, id), body: {'version': version, 'decision': decision, 'change': ?change}, idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> respondDealChange(String id, int version, String decision, {required String idempotencyKey}) async => ProtectedDeal.fromJson(
      await client.sendJson('POST', _deal(MobileApiPaths.respondDealChangeRequest.path, id), body: {'version': version, 'decision': decision}, idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> cancelDeal(String id, String reason, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.cancelDeal.path, id), body: {'reason': reason}, idempotencyKey: idempotencyKey));
  Future<StartDealPaymentResponse> startDealPayment(String id, String method, {required String idempotencyKey}) async => StartDealPaymentResponse.fromJson(
      await client.sendJson('POST', _deal(MobileApiPaths.startDealPayment.path, id), body: {'method': method}, idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> markDealShipped(String id, String note, List<(Uint8List, String)> proof, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await _multipart(_deal(MobileApiPaths.markDealShipped.path, id), fields: {'note': note}, files: {'proof': proof}, idempotencyKey: idempotencyKey));
  Future<GetDealDeliveryCodeResponse> dealDeliveryCode(String id) async => GetDealDeliveryCodeResponse.fromJson(await client.getJson(_deal(MobileApiPaths.getDealDeliveryCode.path, id)));
  Future<ProtectedDeal> regenerateDealDeliveryCode(String id, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.regenerateDealDeliveryCode.path, id), idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> verifyDealDeliveryCode(String id, String code) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.verifyDealDeliveryCode.path, id), body: {'code': code}));
  Future<ProtectedDeal> confirmDealReceipt(String id, {required String idempotencyKey}) async =>
      ProtectedDeal.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.confirmDealReceipt.path, id), idempotencyKey: idempotencyKey));
  Future<ProtectedDeal> reportDealNotReceived(String id, String description, {required String idempotencyKey}) async => ProtectedDeal.fromJson(
      await client.sendJson('POST', _deal(MobileApiPaths.reportDealNotReceived.path, id), body: {'description': description}, idempotencyKey: idempotencyKey));

  // ── Messaging (buyer ↔ store, deal parties) and support ─────────────────────────────────────────────────────────
  // `store: true` uses the store-side routes (session user's store membership with orders.communicate).
  String _cv(bool store, String p) => store ? p.replaceFirst('/api/v1/conversations', '/api/v1/seller/conversations') : p;
  Future<ListConversationsResponse> conversations({bool store = false, String? filter, String? q}) async => ListConversationsResponse.fromJson(
      await client.getJson(_cv(store, MobileApiPaths.listConversations.path), query: {'filter': ?filter, if (q != null && q.isNotEmpty) 'q': q}));
  Future<int> unreadMessages({bool store = false}) async =>
      GetUnreadMessagesResponse.fromJson(await client.getJson(_cv(store, MobileApiPaths.getUnreadMessages.path))).unread;
  Future<GetConversationResponse> conversation(String id, {bool store = false}) async =>
      GetConversationResponse.fromJson(await client.getJson(_cv(store, fillPath(MobileApiPaths.getConversation.path, {'conversationId': id}))));
  /// [clientKey] is reused when the same message is retried: the server then returns the original, never a duplicate.
  Future<SendMessageResponse> sendMessage(String id, String body, String clientKey, {List<(Uint8List, String)> attachments = const [], bool store = false}) async =>
      SendMessageResponse.fromJson(await _multipart(_cv(store, fillPath(MobileApiPaths.sendMessage.path, {'conversationId': id})),
          fields: {'body': body, 'clientKey': clientKey}, files: {'attachments': attachments}, idempotencyKey: null));
  /// Only this marks messages read: call it with the newest message that was actually on screen.
  Future<int> markConversationSeen(String id, {String? upToMessageId, bool store = false}) async => MarkConversationSeenResponse.fromJson(await client.sendJson(
          'POST', _cv(store, fillPath(MobileApiPaths.markConversationSeen.path, {'conversationId': id})), body: {'upToMessageId': ?upToMessageId}))
      .unread;
  // ── Safety: report and block (App Store 1.2) ────────────────────────────────────────────────────────────────
  Future<List<ListReportReasonsResponseItemsItem>> reportReasons() async =>
      ListReportReasonsResponse.fromJson(await client.getJson(MobileApiPaths.listReportReasons.path)).items;
  Future<void> createReport({required String targetType, String? targetId, String? storeSlug, required String reason, String? note, required String idempotencyKey}) async => client.sendJson(
      'POST', MobileApiPaths.createReport.path, body: {'targetType': targetType, 'targetId': ?targetId, 'storeSlug': ?storeSlug, 'reason': reason, if (note != null && note.isNotEmpty) 'note': note}, idempotencyKey: idempotencyKey);
  Future<MyBlocks> myBlocks() async => MyBlocks.fromJson(await client.getJson(MobileApiPaths.getMyBlocks.path));
  /// Block a store by its public slug (`SELLER`) or by id (`SELLER` / `USER`).
  Future<MyBlocks> addBlock({required String targetType, String? targetId, String? storeSlug, required String idempotencyKey}) async =>
      MyBlocks.fromJson(await client.sendJson('POST', MobileApiPaths.addBlock.path, body: AddBlockRequest(targetType: targetType, targetId: targetId, storeSlug: storeSlug).toJson(), idempotencyKey: idempotencyKey));
  Future<MyBlocks> removeBlock({required String targetType, required String targetId, required String idempotencyKey}) async => MyBlocks.fromJson(
      await client.sendJson('DELETE', fillPath(MobileApiPaths.removeBlock.path, {'targetType': targetType, 'targetId': targetId}), idempotencyKey: idempotencyKey));
  Future<void> reportMessage(String messageId, String reason, {String? note, bool store = false}) async => client.sendJson(
      'POST', _cv(store, fillPath(MobileApiPaths.reportMessage.path, {'messageId': messageId})), body: {'reason': reason, if (note != null && note.isNotEmpty) 'note': note});
  Future<String> openOrderConversation(String sellerOrderId, {bool store = false}) async => OpenOrderConversationResponse.fromJson(await client.sendJson('POST',
          fillPath(store ? MobileApiPaths.openStoreOrderConversation.path : MobileApiPaths.openOrderConversation.path, {'sellerOrderId': sellerOrderId})))
      .conversationId;
  Future<String> openDealConversation(String dealId) async =>
      OpenOrderConversationResponse.fromJson(await client.sendJson('POST', _deal(MobileApiPaths.openDealConversation.path, dealId))).conversationId;

  Future<ListSupportTicketsResponse> supportTickets() async => ListSupportTicketsResponse.fromJson(await client.getJson(MobileApiPaths.listSupportTickets.path));
  Future<GetSupportTicketResponse> supportTicket(String id) async =>
      GetSupportTicketResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getSupportTicket.path, {'ticketId': id})));
  Future<GetSupportTicketResponse> openSupportTicket(Map<String, String> fields, {(Uint8List, String)? attachment, required String idempotencyKey}) async =>
      GetSupportTicketResponse.fromJson(await _multipart(MobileApiPaths.openSupportTicket.path, fields: fields, files: {'attachment': [?attachment]}, idempotencyKey: idempotencyKey));
  Future<GetSupportTicketResponse> replySupportTicket(String id, String body, {(Uint8List, String)? attachment, required String idempotencyKey}) async =>
      GetSupportTicketResponse.fromJson(await _multipart(fillPath(MobileApiPaths.replySupportTicket.path, {'ticketId': id}),
          fields: {'body': body}, files: {'attachment': [?attachment]}, idempotencyKey: idempotencyKey));
  Future<GetSupportTicketResponse> reopenSupportTicket(String id, String reason, {required String idempotencyKey}) async => GetSupportTicketResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.reopenSupportTicket.path, {'ticketId': id}), body: {'reason': reason}, idempotencyKey: idempotencyKey));
  Future<GetSupportTicketResponse> rateSupportTicket(String id, int rating, {String? comment, required String idempotencyKey}) async => GetSupportTicketResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.rateSupportTicket.path, {'ticketId': id}),
          body: {'rating': rating, if (comment != null && comment.isNotEmpty) 'comment': comment}, idempotencyKey: idempotencyKey));

  // ── Wallet: earnings, activity, payout REQUESTS, receiving accounts; store statement ──────────────────────────
  // Every amount is computed by the server from the ledger. A payout request moves nothing; EDMN approves, reserves
  // and transfers in the admin console.
  Future<GetWalletResponse> wallet() async => GetWalletResponse.fromJson(await client.getJson(MobileApiPaths.getWallet.path));
  Future<ListWalletActivityResponse> walletActivity({String? kind, String? q, int page = 1}) async => ListWalletActivityResponse.fromJson(
      await client.getJson(MobileApiPaths.listWalletActivity.path, query: {'kind': ?kind, if (q != null && q.isNotEmpty) 'q': q, 'page': page}));
  Future<GetWalletActivityResponse> walletActivityDetail(String id) async => GetWalletActivityResponse.fromJson(
      await client.getJson(fillPath(MobileApiPaths.getWalletActivity.path, {'activityId': id})));
  Future<ListAccountPayoutRequestsResponse> accountPayoutRequests() async =>
      ListAccountPayoutRequestsResponse.fromJson(await client.getJson(MobileApiPaths.listAccountPayoutRequests.path));
  Future<PreviewAccountPayoutRequestResponse> previewAccountPayout(int amountPiastres, String destination) async => PreviewAccountPayoutRequestResponse.fromJson(
      await client.sendJson('POST', MobileApiPaths.previewAccountPayoutRequest.path, body: {'amountPiastres': amountPiastres, 'destination': destination}));
  /// [clientKey] identifies this one request: a retry with the same key returns the original (created=false).
  Future<CreateAccountPayoutRequestResponse> requestAccountPayout(int amountPiastres, String destination, String clientKey) async =>
      CreateAccountPayoutRequestResponse.fromJson(await client.sendJson('POST', MobileApiPaths.createAccountPayoutRequest.path,
          body: {'amountPiastres': amountPiastres, 'destination': destination, 'clientKey': clientKey}));
  Future<CancelAccountPayoutRequestResponse> cancelAccountPayout(String id, {required String idempotencyKey}) async => CancelAccountPayoutRequestResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.cancelAccountPayoutRequest.path, {'requestId': id}), idempotencyKey: idempotencyKey));
  /// PKG-WALLET-01: my wallet deposits + where to transfer + today's remaining limit. `feature_disabled` while the flag is off.
  Future<ListWalletTopupsResponse> walletTopups() async => ListWalletTopupsResponse.fromJson(await client.getJson(MobileApiPaths.listWalletTopups.path));

  /// Uploads the transfer receipt of a deposit. It is queued for two-person staff review and NEVER credits by itself.
  /// [clientKey] is this deposit's idempotency key: reuse it when retrying the same upload.
  Future<CreateWalletTopupResponse> createWalletTopup(
          {required Uint8List bytes, required String fileName, required String amount, required String method, String? payerReference, required String clientKey}) async =>
      CreateWalletTopupResponse.fromJson(await client.guard((d) async => (await d.post<dynamic>(MobileApiPaths.createWalletTopup.path,
          data: FormData.fromMap({
            'amount': amount,
            'method': method,
            if (payerReference != null && payerReference.isNotEmpty) 'payerReference': payerReference,
            'clientKey': clientKey,
            'proof': MultipartFile.fromBytes(bytes, filename: fileName),
          }),
          options: Options(contentType: 'multipart/form-data'))).data as Map<String, dynamic>));
  Future<CancelWalletTopupResponse> cancelWalletTopup(String id, {required String idempotencyKey}) async => CancelWalletTopupResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.cancelWalletTopup.path, {'topupId': id}), idempotencyKey: idempotencyKey));
  Future<ListReceivingAccountsResponse> receivingAccounts() async => ListReceivingAccountsResponse.fromJson(await client.getJson(MobileApiPaths.listReceivingAccounts.path));
  Future<AddReceivingAccountResponse> addReceivingAccount(Map<String, dynamic> account, {String? replacesId, required String idempotencyKey}) async =>
      AddReceivingAccountResponse.fromJson(await client.sendJson('POST', MobileApiPaths.addReceivingAccount.path,
          body: {'account': account, 'replacesId': ?replacesId}, idempotencyKey: idempotencyKey));
  Future<ArchiveReceivingAccountResponse> archiveReceivingAccount(String id, {required String idempotencyKey}) async => ArchiveReceivingAccountResponse.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.archiveReceivingAccount.path, {'accountId': id}), idempotencyKey: idempotencyKey));
  Future<GetSellerStatementResponse> sellerStatement() async => GetSellerStatementResponse.fromJson(await client.getJson(MobileApiPaths.getSellerStatement.path));
  Future<GetSellerPayoutAccountResponse> sellerPayoutAccount() async =>
      GetSellerPayoutAccountResponse.fromJson(await client.getJson(MobileApiPaths.getSellerPayoutAccount.path));

  // ── Returns, disputes, reviews ──────────────────────────────────────────────────────────────────────────────
  // `store: true` = Seller Center side (returns.manage / orders.manage). Refunds are only REQUESTED; EDMN approves.
  Future<GetReturnOptionsResponse> returnOptions(String sellerOrderId) async =>
      GetReturnOptionsResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getReturnOptions.path, {'sellerOrderId': sellerOrderId})));
  Future<ReturnCase> createReturn({required String sellerOrderId, required String reason, required String description, required List<Map<String, Object>> items, List<(Uint8List, String)> evidence = const [], required String idempotencyKey}) async =>
      ReturnCase.fromJson(await _multipart(MobileApiPaths.createReturn.path,
          fields: {'sellerOrderId': sellerOrderId, 'reason': reason, 'description': description, 'items': jsonEncode(items)}, files: {'evidence': evidence}, idempotencyKey: idempotencyKey));
  Future<List<ReturnSummary>> returns({bool store = false}) async => (store
          ? ListStoreReturnsResponse.fromJson(await client.getJson(MobileApiPaths.listStoreReturns.path)).items
          : ListMyReturnsResponse.fromJson(await client.getJson(MobileApiPaths.listMyReturns.path)).items);
  Future<ReturnCase> returnCase(String id, {bool store = false}) async => ReturnCase.fromJson(
      await client.getJson(fillPath(store ? MobileApiPaths.getStoreReturn.path : MobileApiPaths.getMyReturn.path, {'returnId': id})));
  Future<ReturnCase> shipBackReturn(String id, String carrier, String tracking, {required String idempotencyKey}) async => ReturnCase.fromJson(await client.sendJson(
      'POST', fillPath(MobileApiPaths.shipBackReturn.path, {'returnId': id}), body: {'carrier': carrier, 'tracking': tracking}, idempotencyKey: idempotencyKey));
  Future<String> escalateReturn(String id, String description, {bool store = false, required String idempotencyKey}) async => EscalatedReturn.fromJson(await client.sendJson('POST',
          fillPath(store ? MobileApiPaths.escalateStoreReturn.path : MobileApiPaths.escalateMyReturn.path, {'returnId': id}),
          body: {'description': description}, idempotencyKey: idempotencyKey))
      .disputeId;
  Future<ReturnCase> storeReturnStep(String id, String step, {String? note, String? reason, bool? includeShipping, bool? restock, required String idempotencyKey}) async =>
      ReturnCase.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.runStoreReturnStep.path, {'returnId': id}),
          body: {'step': step, 'note': ?note, 'reason': ?reason, 'includeShipping': ?includeShipping, 'restock': ?restock}, idempotencyKey: idempotencyKey));

  Future<DisputeCase> openDispute({String? sellerOrderId, String? dealId, required String reasonCode, required String description, int? claimedAmountPiastres, List<(Uint8List, String)> evidence = const [], required String idempotencyKey}) async =>
      DisputeCase.fromJson(await _multipart(MobileApiPaths.openDispute.path,
          fields: {'sellerOrderId': ?sellerOrderId, 'dealId': ?dealId, 'reasonCode': reasonCode, 'description': description, if (claimedAmountPiastres != null) 'claimedAmountPiastres': '$claimedAmountPiastres'},
          files: {'evidence': evidence}, idempotencyKey: idempotencyKey));
  Future<List<DisputeSummary>> disputes({bool store = false}) async => (store
          ? ListStoreDisputesResponse.fromJson(await client.getJson(MobileApiPaths.listStoreDisputes.path)).items
          : ListMyDisputesResponse.fromJson(await client.getJson(MobileApiPaths.listMyDisputes.path)).items);
  Future<DisputeCase> dispute(String id, {bool store = false}) async => DisputeCase.fromJson(
      await client.getJson(fillPath(store ? MobileApiPaths.getStoreDispute.path : MobileApiPaths.getMyDispute.path, {'disputeId': id})));
  Future<DisputeCase> replyDispute(String id, String body, {(Uint8List, String)? attachment, bool store = false, required String idempotencyKey}) async => DisputeCase.fromJson(await _multipart(
      fillPath(store ? MobileApiPaths.replyStoreDispute.path : MobileApiPaths.replyDispute.path, {'disputeId': id}),
      fields: {'body': body}, files: {'attachment': [?attachment]}, idempotencyKey: idempotencyKey));

  Future<ReviewOptions> reviewOptions(String sellerOrderId) async =>
      ReviewOptions.fromJson(await client.getJson(fillPath(MobileApiPaths.getReviewOptions.path, {'sellerOrderId': sellerOrderId})));
  Future<ReviewOptions> reviewProduct(String orderItemId, int rating, {String? title, String? body, List<(Uint8List, String)> photos = const [], required String idempotencyKey}) async =>
      ReviewOptions.fromJson(await _multipart(MobileApiPaths.reviewProduct.path,
          fields: {'orderItemId': orderItemId, 'rating': '$rating', if (title != null && title.isNotEmpty) 'title': title, if (body != null && body.isNotEmpty) 'body': body},
          files: {'photos': photos}, idempotencyKey: idempotencyKey));
  Future<ReviewOptions> reviewSeller(String sellerOrderId, int rating, {String? body, required String idempotencyKey}) async => ReviewOptions.fromJson(await client.sendJson(
      'POST', MobileApiPaths.reviewSeller.path, body: {'sellerOrderId': sellerOrderId, 'rating': rating, if (body != null && body.isNotEmpty) 'body': body}, idempotencyKey: idempotencyKey));

  // ── Phase 6: notification center and password reset ──────────────────────────────────────────────────────────
  Future<ListNotificationsResponse> notifications({bool unreadOnly = false, String? before}) async => ListNotificationsResponse.fromJson(
      await client.getJson(MobileApiPaths.listNotifications.path, query: {if (unreadOnly) 'unread': '1', 'before': ?before}));
  Future<int> unreadNotifications() async => GetUnreadNotificationsResponse.fromJson(await client.getJson(MobileApiPaths.getUnreadNotifications.path)).unread;
  /// Marks the given notifications read, or all of mine when [ids] is null. Returns the new unread count.
  Future<int> markNotificationsRead({List<String>? ids}) async =>
      MarkNotificationsReadResponse.fromJson(await client.sendJson('POST', MobileApiPaths.markNotificationsRead.path, body: {'ids': ?ids})).unread;
  Future<NotificationPreferences> notificationPreferences() async =>
      NotificationPreferences.fromJson(await client.getJson(MobileApiPaths.getNotificationPreferences.path));
  Future<NotificationPreferences> saveNotificationPreferences(Map<String, bool> changes) async =>
      NotificationPreferences.fromJson(await client.sendJson('PUT', MobileApiPaths.saveNotificationPreferences.path, body: changes));
  /// Sets a new password with the token from the reset link. Every session is signed out; no tokens are returned.
  Future<void> resetPassword(String token, String newPassword) =>
      client.sendJson('POST', MobileApiPaths.resetPassword.path, body: {'token': token, 'newPassword': newPassword}, skipAuth: true);

  // ── PKG-ENGAGE-01: price / stock alerts + installment quote ────────────────────────────────────────────────────
  Future<PriceAlerts> priceAlerts({String? productId}) async => PriceAlerts.fromJson(await client.getJson(MobileApiPaths.listPriceAlerts.path, query: {'productId': ?productId}));
  Future<PriceAlerts> setPriceAlert(String productId, String kind, {required String idempotencyKey}) async => PriceAlerts.fromJson(
      await client.sendJson('PUT', fillPath(MobileApiPaths.setPriceAlert.path, {'productId': productId, 'kind': kind}), idempotencyKey: idempotencyKey));
  Future<PriceAlerts> cancelPriceAlert(String productId, String kind, {required String idempotencyKey}) async => PriceAlerts.fromJson(
      await client.sendJson('DELETE', fillPath(MobileApiPaths.cancelPriceAlert.path, {'productId': productId, 'kind': kind}), idempotencyKey: idempotencyKey));
  Future<InstallmentQuote> installmentQuote(int amountPiastres) async =>
      InstallmentQuote.fromJson(await client.getJson(MobileApiPaths.getInstallmentQuote.path, query: {'amountPiastres': amountPiastres}));

  // ── Wishlist (add/remove are idempotent: a retry never flips the state) ────────────────────────────────────────
  Future<Wishlist> wishlist() async => Wishlist.fromJson(await client.getJson(MobileApiPaths.getWishlist.path));
  Future<Wishlist> addToWishlist(String productId, {required String idempotencyKey}) async => Wishlist.fromJson(
      await client.sendJson('PUT', fillPath(MobileApiPaths.addWishlistItem.path, {'productId': productId}), idempotencyKey: idempotencyKey));
  Future<Wishlist> removeFromWishlist(String productId, {required String idempotencyKey}) async => Wishlist.fromJson(
      await client.sendJson('DELETE', fillPath(MobileApiPaths.removeWishlistItem.path, {'productId': productId}), idempotencyKey: idempotencyKey));

  // ── Recently viewed (PKG-APP-ESSENTIALS-01: per-user last 20; upsert is idempotent, the server prunes) ──────
  Future<RecentlyViewed> recentlyViewed() async => RecentlyViewed.fromJson(await client.getJson(MobileApiPaths.getRecentlyViewed.path));
  Future<RecentlyViewed> recordRecentlyViewed(String productId) async =>
      RecentlyViewed.fromJson(await client.sendJson('PUT', fillPath(MobileApiPaths.recordRecentlyViewed.path, {'productId': productId})));
  Future<RecentlyViewed> clearRecentlyViewed() async => RecentlyViewed.fromJson(await client.sendJson('DELETE', MobileApiPaths.clearRecentlyViewed.path));

  // ── Product Q&A + seller dashboard (PKG-QA-SELLERSTATS-01) ────────────────────────────────────────────────
  /// PUBLISHED questions only; the server hides askers with a block either way and returns first names only.
  Future<ProductQuestionsPage> productQuestions(String productId, {int page = 1, String? q}) async => ProductQuestionsPage.fromJson(
      await client.getJson(fillPath(MobileApiPaths.listProductQuestions.path, {'productId': productId}), query: {'page': page, if (q != null && q.isNotEmpty) 'q': q}));

  /// The result carries `status`: PENDING means the filter held it (phone/link/off-platform) and
  /// `heldMessage` is the owner-approved Arabic notice to show.
  Future<QaWriteResult> askProductQuestion(String productId, String questionText, {required String idempotencyKey}) async =>
      QaWriteResult.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.askProductQuestion.path, {'productId': productId}), body: {'questionText': questionText}, idempotencyKey: idempotencyKey));

  /// Seller (owner/staff) or a verified buyer with a delivered order of the product; the server re-checks.
  Future<QaWriteResult> answerProductQuestion(String questionId, String answerText, {required String idempotencyKey}) async =>
      QaWriteResult.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.answerProductQuestion.path, {'questionId': questionId}), body: {'answerText': answerText}, idempotencyKey: idempotencyKey));

  Future<QaHelpfulResult> voteQaHelpful(String kind, String id, {required String idempotencyKey}) async =>
      QaHelpfulResult.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.voteQaHelpful.path, {'kind': kind, 'id': id}), idempotencyKey: idempotencyKey));

  /// «أسئلتي» — the customer's own questions with moderation state and answers.
  Future<MyQuestionsPage> myQuestions({int page = 1}) async => MyQuestionsPage.fromJson(await client.getJson(MobileApiPaths.listMyQuestions.path, query: {'page': page}));

  /// Aggregate view ping: one per device per 30 minutes, nothing about the visitor is stored.
  Future<ProductViewResult> recordProductViewPing(String productId, String installationKey) async => ProductViewResult.fromJson(
      await client.sendJson('POST', fillPath(MobileApiPaths.recordProductView.path, {'productId': productId}), body: {'installationKey': installationKey}, skipAuth: true));

  /// Seller Q&A inbox: unanswered first, pending count and average first response time.
  Future<SellerQaInbox> sellerQaInbox({int page = 1}) async => SellerQaInbox.fromJson(await client.getJson(MobileApiPaths.sellerQaInbox.path, query: {'page': page}));

  /// Seller's own store dashboard (read-only; net payable comes from the same accounts as the statement).
  Future<SellerDashboard> sellerDashboard({String period = '30d', String? from, String? to}) async => SellerDashboard.fromJson(
      await client.getJson(MobileApiPaths.getSellerDashboard.path, query: {'period': period, 'from': ?from, 'to': ?to}));

  /// Period orders as CSV text (no buyer personal data).
  Future<String> sellerOrdersCsv({String period = '30d', String? from, String? to}) async =>
      SellerOrdersCsv.fromJson(await client.getJson(MobileApiPaths.exportSellerOrdersCsv.path, query: {'period': period, 'from': ?from, 'to': ?to})).csv;

  // ── PKG-CLASSIFIEDS-01: classified ads (vehicles + real estate) ────────────────────────────────────────────────
  // Ads, not products: there is no cart, no checkout and no payment call here, and the app never asks for money.
  // The two sections, their categories and the fixed safety warning come from the server so the app cannot drift.
  Future<GetClassifiedTaxonomyResponse> classifiedTaxonomy() async =>
      GetClassifiedTaxonomyResponse.fromJson(await client.getJson(MobileApiPaths.getClassifiedTaxonomy.path));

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
      BrowseClassifiedsResponse.fromJson(await client.getJson(MobileApiPaths.browseClassifieds.path, query: {
        'section': ?section,
        'category': ?category,
        if (governorateId != null) 'governorateId': '$governorateId',
        'area': ?area,
        if (priceMin != null) 'priceMin': '$priceMin',
        if (priceMax != null) 'priceMax': '$priceMax',
        'brand': ?brand,
        'model': ?model,
        if (yearFrom != null) 'yearFrom': '$yearFrom',
        if (yearTo != null) 'yearTo': '$yearTo',
        if (mileageMax != null) 'mileageMax': '$mileageMax',
        'transmission': ?transmission,
        'fuel': ?fuel,
        'listingKind': ?listingKind,
        'propertyType': ?propertyType,
        if (areaSqmMin != null) 'areaSqmMin': '$areaSqmMin',
        if (areaSqmMax != null) 'areaSqmMax': '$areaSqmMax',
        if (roomsMin != null) 'roomsMin': '$roomsMin',
        'finishing': ?finishing,
        'sort': ?sort,
        'page': page,
      }));

  Future<GetClassifiedListingResponse> classifiedListing(String listingId) async =>
      GetClassifiedListingResponse.fromJson(await client.getJson(fillPath(MobileApiPaths.getClassifiedListing.path, {'listingId': listingId})));
  Future<MyClassifiedListingsResponse> myClassifiedListings() async =>
      MyClassifiedListingsResponse.fromJson(await client.getJson(MobileApiPaths.myClassifiedListings.path));
  Future<MyClassifiedFavoritesResponse> myClassifiedFavorites() async =>
      MyClassifiedFavoritesResponse.fromJson(await client.getJson(MobileApiPaths.myClassifiedFavorites.path));

  /// Draft + photos in one multipart request (`specs` is the category's own JSON object as a string field).
  /// Saving a draft is free: nothing is charged and nothing goes to a cart.
  Future<CreateClassifiedListingResponse> createClassifiedListing({required Map<String, String> fields, required List<(Uint8List, String)> photos, required String idempotencyKey}) async =>
      CreateClassifiedListingResponse.fromJson(await _multipart(MobileApiPaths.createClassifiedListing.path, fields: fields, files: {'photos': photos}, idempotencyKey: idempotencyKey));

  Future<UpdateClassifiedListingResponse> updateClassifiedListing(String listingId, {required Map<String, String> fields, required List<(Uint8List, String)> photos, required String idempotencyKey}) async =>
      UpdateClassifiedListingResponse.fromJson(await _multipart(fillPath(MobileApiPaths.updateClassifiedListing.path, {'listingId': listingId}), fields: fields, files: {'photos': photos}, idempotencyKey: idempotencyKey));

  /// Sends the ad for publication. `reviewRequired` means the first ad of this user waits for a staff review.
  Future<PublishClassifiedListingResponse> publishClassifiedListing(String listingId, {required String idempotencyKey}) async =>
      PublishClassifiedListingResponse.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.publishClassifiedListing.path, {'listingId': listingId}), idempotencyKey: idempotencyKey));
  Future<RenewClassifiedListingResponse> renewClassifiedListing(String listingId, {required String idempotencyKey}) async =>
      RenewClassifiedListingResponse.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.renewClassifiedListing.path, {'listingId': listingId}), idempotencyKey: idempotencyKey));

  /// SOLD / RENTED / REMOVED on my own ad.
  Future<SetClassifiedListingStatusResponse> setClassifiedListingStatus(String listingId, String status, {required String idempotencyKey}) async =>
      SetClassifiedListingStatusResponse.fromJson(
          await client.sendJson('POST', fillPath(MobileApiPaths.setClassifiedListingStatus.path, {'listingId': listingId}), body: {'status': status}, idempotencyKey: idempotencyKey));

  Future<FavoriteClassifiedListingResponse> favoriteClassifiedListing(String listingId, bool saved, {required String idempotencyKey}) async =>
      FavoriteClassifiedListingResponse.fromJson(
          await client.sendJson('POST', fillPath(MobileApiPaths.favoriteClassifiedListing.path, {'listingId': listingId}), body: {'saved': saved}, idempotencyKey: idempotencyKey));

  /// Opens (or reopens) the one conversation with this ad's advertiser and returns its id; messages then go through
  /// [sendMessage] like every other conversation.
  Future<MessageClassifiedAdvertiserResponse> messageClassifiedAdvertiser(String listingId, {required String idempotencyKey}) async =>
      MessageClassifiedAdvertiserResponse.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.messageClassifiedAdvertiser.path, {'listingId': listingId}), idempotencyKey: idempotencyKey));

  /// Asks the advertiser for the number. The number is never public: it appears only after the advertiser approves.
  Future<RequestClassifiedPhoneResponse> requestClassifiedPhone(String listingId, {required String idempotencyKey}) async =>
      RequestClassifiedPhoneResponse.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.requestClassifiedPhone.path, {'listingId': listingId}), idempotencyKey: idempotencyKey));

  /// My own ads' waiting number requests.
  Future<MyClassifiedPhoneRequestsResponse> myClassifiedPhoneRequests() async =>
      MyClassifiedPhoneRequestsResponse.fromJson(await client.getJson(MobileApiPaths.myClassifiedPhoneRequests.path));
  Future<DecideClassifiedPhoneRequestResponse> decideClassifiedPhoneRequest(String revealId, String decision, {required String idempotencyKey}) async =>
      DecideClassifiedPhoneRequestResponse.fromJson(
          await client.sendJson('POST', fillPath(MobileApiPaths.decideClassifiedPhoneRequest.path, {'revealId': revealId}), body: {'decision': decision}, idempotencyKey: idempotencyKey));

  Future<ReportClassifiedListingResponse> reportClassifiedListing(String listingId, {required String reason, String? note, required String idempotencyKey}) async =>
      ReportClassifiedListingResponse.fromJson(await client.sendJson('POST', fillPath(MobileApiPaths.reportClassifiedListing.path, {'listingId': listingId}),
          body: {'reason': reason, if (note != null && note.isNotEmpty) 'note': note}, idempotencyKey: idempotencyKey));
}
