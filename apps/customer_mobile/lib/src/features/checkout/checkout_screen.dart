import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/ui.dart';
import '../../providers.dart';
import '../account/account_screens.dart';
import '../cart/cart_providers.dart';
import '../engage/engage_widgets.dart';
import '../location/quick_location.dart';
import '../location/quick_location_sheet.dart';
import '../orders/order_providers.dart';

/// PKG-LOCATION-03 (owner request 2026-12-05): the checkout quote is keyed by WHERE the buyer delivers —
/// a saved address, or a location picked without any address (governorate only). With a location and no
/// address the server prices shipping for that governorate, so the buyer sees the shipping cost before
/// typing a name or a phone number; the name and the phone are asked at confirmation only.
typedef CheckoutQuoteKey = ({String? addressId, int? governorateId});

final checkoutProvider = FutureProvider.family<Checkout, CheckoutQuoteKey>(
    (ref, key) => ref.watch(mobileApiProvider).checkout(addressId: key.addressId, governorateId: key.governorateId));

/// Board "إتمام الطلب": stepper التوصيل → الدفع → تأكيد, payment methods card, server order summary,
/// "تأكيد الطلب". The order is placed with ONE checkout key per visit (a double tap or retry returns the same order)
/// and the total the buyer saw; if the server's total moved, the order is refused and the new quote is shown.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});
  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  int _step = 0;
  String? _addressId;
  String? _method;
  bool _placing = false;
  Object? _placeError;
  final _checkoutKey = IntentKey();
  final _addressIntent = IntentKey();
  final _formKey = GlobalKey<FormState>();
  late final _c = {
    for (final k in ['recipient', 'phone', 'city', 'street', 'building', 'floor', 'apartment', 'landmark']) k: TextEditingController(),
  };
  bool _prefilled = false;
  bool _moreOpen = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _opt(String k) => _c[k]!.text.trim().isEmpty ? null : _c[k]!.text.trim();

  /// Name, phone and city are prefilled from the profile / the picked location so the confirmation is two
  /// fields in the normal case — and they are still editable, because the recipient is not the account.
  void _prefill(Profile? profile, QuickLocation? quick) {
    if (_prefilled || profile == null) return;
    _prefilled = true;
    _c['recipient']!.text = profile.fullName;
    _c['phone']!.text = profile.phone ?? '';
    if (quick != null && quick.area.isNotEmpty) _c['city']!.text = quick.area;
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final quick = ref.watch(quickLocationProvider);
    final key = (addressId: _addressId, governorateId: _addressId == null ? quick?.governorateId : null);
    final quote = ref.watch(checkoutProvider(key));
    final q = quote.value;
    _prefill(ref.watch(profileProvider).value, quick);
    // A location picked on this device wins over the account's default address; a saved address picked by
    // the buyer wins over both. The same rule the server applies when it prices the quote.
    final savedId = _addressId ?? (quick == null ? q?.selectedAddressId : null);
    final hasPlace = savedId != null || quick != null;
    final canContinue = switch (_step) {
      0 => hasPlace && q?.cart.shippingResolved == true && q?.cart.hasIssues == false,
      1 => _method != null,
      _ => q?.cart.canCheckout == true && _method != null && hasPlace,
    };
    return EdmnAppScaffold(
      title: t.checkoutTitle,
      onBack: _step == 0 ? null : () => setState(() => _step--),
      bottomBar: q == null
          ? null
          : EdmnPrimaryButton(
              key: const Key('checkout-next'),
              label: _step < 2 ? t.continueLabel : t.placeOrder,
              icon: _step < 2 ? null : Icons.check_rounded,
              loading: _placing,
              onPressed: !canContinue
                  ? null
                  : () {
                      if (_step < 2) {
                        setState(() {
                          _step++;
                          _addressId ??= savedId;
                        });
                      } else if (savedId != null) {
                        _place(q, savedId);
                      } else {
                        // No address yet: the recipient details collected here become the delivery address.
                        if (!(_formKey.currentState?.validate() ?? false)) return;
                        _place(q, null);
                      }
                    },
            ),
      body: AsyncView(
        value: quote,
        onRetry: () => ref.invalidate(checkoutProvider(key)),
        data: (q) => ListView(padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen), children: [
          EdmnStepper(labels: [t.stepDelivery, t.stepPayment, t.stepConfirm], current: _step),
          const SizedBox(height: EdmnSpacing.lg),
          if (!q.realMoneyEnabled) ...[EdmnTestMoneyNotice(message: t.testPaymentNotice), const SizedBox(height: EdmnSpacing.md)],
          ...switch (_step) {
            0 => [..._locationStep(q, savedId, quick), const SizedBox(height: EdmnSpacing.lg), ..._deliveryStep(q)],
            1 => _paymentStep(q),
            _ => _confirmStep(q, savedId),
          },
          if (hasPlace) ...[
            const SizedBox(height: EdmnSpacing.lg),
            Text(t.orderSummary, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
            const SizedBox(height: EdmnSpacing.xs),
            EdmnAmountSummary(
              rows: [
                (t.itemsTotal, q.cart.merchandiseTotalPiastres),
                (t.shippingFee, q.cart.shippingResolved ? q.cart.shippingTotalPiastres : null),
                if (q.cart.buyerFeeTotalPiastres > 0) (t.buyerFee, q.cart.buyerFeeTotalPiastres),
                if (q.cart.discountTotalPiastres > 0) (t.discount, -q.cart.discountTotalPiastres),
                // FIX-CODFEE-01: the fee label was written in the code (two literals) instead of the shared
                // localizations; t.codFee already carries the same text in both languages.
                if (_method == 'COD' && q.codFeePiastres > 0) (t.codFee, q.codFeePiastres),
              ],
              totalLabel: t.total,
              totalPiastres: q.cart.grandTotalPiastres + (_method == 'COD' ? q.codFeePiastres : 0),
            ),
            InstallmentLine(amountPiastres: q.cart.grandTotalPiastres),
          ],
          if (_placeError != null) ...[const SizedBox(height: EdmnSpacing.md), EdmnNotice(message: apiErrorMessage(context, _placeError!), tone: EdmnTone.danger)],
        ]),
      ),
    );
  }

  /// «المكان اللي هيوصلك» — the location comes first and prices the shipping. The address book stays as an
  /// optional shortcut below it: picking a saved address switches the quote to that address.
  List<Widget> _locationStep(Checkout q, String? savedId, QuickLocation? quick) {
    final t = EdmnLocalizations.of(context);
    return [
      Text(t.deliveryAddress, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
      const SizedBox(height: EdmnSpacing.xs),
      Container(
        key: const Key('quick-location-card'),
        padding: const EdgeInsets.all(EdmnSpacing.sm),
        decoration: BoxDecoration(color: EdmnColors.primaryLight, borderRadius: BorderRadius.circular(EdmnRadii.card)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // No title when a saved address is picked: the section heading above already says «عنوان التوصيل».
          if (savedId == null) ...[
            Text(t.quickLocationCardTitle, style: EdmnType.secondary.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
            const SizedBox(height: EdmnSpacing.xxs),
          ],
          Text(_placeText(q, savedId, quick), key: const Key('checkout-place'), style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
          const SizedBox(height: EdmnSpacing.xs),
          Text(t.quickLocationBody, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
          const SizedBox(height: EdmnSpacing.xs),
          EdmnSecondaryButton(
            key: const Key('use-quick-location'),
            label: t.checkoutLocationChange,
            icon: Icons.location_on_outlined,
            onPressed: () async {
              await pickQuickLocation(context, ref);
              if (!mounted) return;
              // A freshly picked location is what this order is priced on, so a saved address stops applying.
              setState(() => _addressId = null);
            },
          ),
        ]),
      ),
      if (!q.cart.shippingResolved) ...[
        const SizedBox(height: EdmnSpacing.sm),
        EdmnNotice(message: t.checkoutLocationMissing, tone: EdmnTone.warning),
      ],
      if (q.addresses.isNotEmpty) ...[
        const SizedBox(height: EdmnSpacing.sm),
        Text(t.checkoutSavedAddresses, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary, fontWeight: FontWeight.w700)),
        const SizedBox(height: EdmnSpacing.xxs),
        EdmnRadioCard<String>(
          value: savedId,
          onChanged: (id) {
            setState(() => _addressId = id);
            final a = q.addresses.firstWhere((a) => a.id == id);
            ref.read(governorateProvider.notifier).set(a.governorateId);
          },
          options: [
            for (final a in q.addresses)
              EdmnRadioOption(value: a.id, icon: Icons.location_on_outlined, label: a.label ?? a.recipientName, subtitle: '${a.street}، ${a.city}\n${a.phone}'),
          ],
        ),
      ],
      const SizedBox(height: EdmnSpacing.sm),
      EdmnSecondaryButton(
        key: const Key('add-address'),
        label: t.addAddress,
        icon: Icons.add_location_alt_outlined,
        onPressed: () async {
          final id = await context.push<String>('/account/addresses/new');
          if (id != null) setState(() => _addressId = id);
          ref.invalidate(checkoutProvider);
        },
      ),
    ];
  }

  /// What the order is priced on, in one line: the picked address, the picked location, or the account's
  /// default address — never an invented place.
  String _placeText(Checkout q, String? savedId, QuickLocation? quick) {
    final t = EdmnLocalizations.of(context);
    final en = languageOf(context) == 'en';
    final saved = savedId == null ? null : q.addresses.where((a) => a.id == savedId).firstOrNull;
    if (saved != null) return '${saved.label ?? saved.city} — ${saved.street}';
    if (quick != null) {
      final govs = ref.watch(governoratesProvider).value ?? const [];
      final g = govs.where((g) => g.id == quick.governorateId).firstOrNull;
      return [if (quick.area.isNotEmpty) quick.area, if (g != null) (en ? g.nameEn : g.nameAr)].join('، ');
    }
    return t.selectGovernorate;
  }

  List<Widget> _deliveryStep(Checkout q) {
    final t = EdmnLocalizations.of(context);
    return [
      Text(t.shippingFromStores, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
      const SizedBox(height: EdmnSpacing.xs),
      for (final g in q.cart.groups)
        EdmnCard(
          margin: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
          padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
          child: Row(children: [
            const Icon(Icons.local_shipping_outlined, color: EdmnColors.primary),
            const SizedBox(width: EdmnSpacing.sm),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.store.name, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary, fontWeight: FontWeight.w700)),
                Text(
                  g.shippingFeePiastres == null ? t.noShippingToArea : (g.etaMinDays != null && g.etaMaxDays != null ? t.deliveryEta(g.etaMinDays!, g.etaMaxDays!) : ''),
                  style: EdmnType.secondary.copyWith(color: g.shippingFeePiastres == null ? EdmnColors.error : EdmnColors.textSecondary),
                ),
              ]),
            ),
            g.shippingFeePiastres == 0
                ? Text(t.freeShipping, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.success, fontWeight: FontWeight.w800))
                : EgpText(g.shippingFeePiastres, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary, fontWeight: FontWeight.w700)),
          ]),
        ),
      if (q.cart.hasIssues) EdmnNotice(message: t.priceChangedReview, tone: EdmnTone.warning),
    ];
  }

  List<Widget> _paymentStep(Checkout q) {
    final t = EdmnLocalizations.of(context);
    final en = languageOf(context) == 'en';
    IconData icon(String code) => switch (code) {
          'INSTAPAY' => Icons.bolt_rounded,
          'VODAFONE_CASH' || 'ORANGE_CASH' || 'ETISALAT_CASH' || 'WE_PAY' || 'BM_WALLET' => Icons.phone_iphone_rounded,
          'COD' => Icons.payments_outlined,
          _ => Icons.account_balance_outlined,
        };
    return [
      Text(t.paymentMethod, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
      const SizedBox(height: EdmnSpacing.xs),
      // Only the methods the server enables. COD appears here when the store setting is on.
      EdmnRadioCard<String>(
        value: _method,
        onChanged: (m) => setState(() => _method = m),
        options: [for (final m in q.paymentMethods) EdmnRadioOption(value: m.code, icon: icon(m.code), label: en ? m.nameEn : m.nameAr, subtitle: m.instructionsAr)],
      ),
      const SizedBox(height: EdmnSpacing.sm),
      if (_method == 'COD')
        EdmnNotice(
          // FIX-COD-01: the amount was printed as a raw division (1234.5) instead of the shared money format.
          message: en
              ? 'You pay ${formatEgp(q.cart.grandTotalPiastres + q.codFeePiastres, languageCode: 'en', fixed: true)} in cash to the courier on delivery.'
              : 'هتدفع ${formatEgp(q.cart.grandTotalPiastres + q.codFeePiastres, fixed: true)} نقدًا للمندوب عند الاستلام.',
          icon: Icons.payments_outlined,
        )
      else
        EdmnNotice(message: t.paymentWindow(q.paymentWindowHours), icon: Icons.schedule_rounded),
    ];
  }

  List<Widget> _confirmStep(Checkout q, String? savedId) {
    final t = EdmnLocalizations.of(context);
    final a = q.addresses.where((a) => a.id == savedId).firstOrNull;
    final m = q.paymentMethods.where((m) => m.code == _method).firstOrNull;
    return [
      if (a != null)
        EdmnCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.deliveryAddress, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
            Text('${a.recipientName} — ${a.street}، ${a.city}', style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
            const Divider(height: EdmnSpacing.lg),
            Text(t.paymentMethod, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
            Text(m == null ? '' : (languageOf(context) == 'en' ? m.nameEn : m.nameAr), style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
          ]),
        )
      else ...[
        // PKG-LOCATION-03: the name and the phone are asked HERE, at confirmation — never to see a shipping cost.
        Text(t.recipientDetailsTitle, style: EdmnType.cardTitle.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800)),
        const SizedBox(height: EdmnSpacing.xs),
        EdmnNotice(message: t.recipientDetailsHint, icon: Icons.badge_outlined),
        const SizedBox(height: EdmnSpacing.sm),
        Form(
          key: _formKey,
          child: Column(children: [
            EdmnTextField(
              key: const Key('recipient-name'),
              controller: _c['recipient'],
              hint: t.recipientHint,
              icon: Icons.person_outline_rounded,
              validator: (v) => (v ?? '').trim().length < 3 ? t.nameTooShort : null,
            ),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnTextField(
              key: const Key('recipient-phone'),
              controller: _c['phone'],
              hint: t.phoneOnlyHint,
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              validator: (v) => RegExp(r'^(?:\+?20|0)?1[0125]\d{8}$').hasMatch((v ?? '').trim()) ? null : t.invalidPhone,
            ),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnTextField(
              key: const Key('recipient-street'),
              controller: _c['street'],
              hint: t.streetHint,
              icon: Icons.signpost_outlined,
              validator: (v) => (v ?? '').trim().length < 3 ? t.fieldRequired : null,
            ),
            const SizedBox(height: EdmnSpacing.sm),
            EdmnTextField(
              key: const Key('recipient-city'),
              controller: _c['city'],
              hint: t.cityHint,
              icon: Icons.location_city_outlined,
              validator: (v) => (v ?? '').trim().length < 2 ? t.fieldRequired : null,
            ),
            const SizedBox(height: EdmnSpacing.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('recipient-more'),
                onPressed: () => setState(() => _moreOpen = !_moreOpen),
                icon: Icon(_moreOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: EdmnSizes.iconSm),
                label: Text(_moreOpen ? t.checkoutHideExtra : t.checkoutExtraDetails),
              ),
            ),
            if (_moreOpen) ...[
              Row(children: [
                Expanded(child: EdmnTextField(key: const Key('recipient-building'), controller: _c['building'], hint: t.buildingHint, icon: Icons.domain_outlined)),
                const SizedBox(width: EdmnSpacing.xs),
                Expanded(child: EdmnTextField(key: const Key('recipient-floor'), controller: _c['floor'], hint: t.floorHint, icon: Icons.stairs_outlined)),
                const SizedBox(width: EdmnSpacing.xs),
                Expanded(child: EdmnTextField(key: const Key('recipient-apartment'), controller: _c['apartment'], hint: t.apartmentHint, icon: Icons.door_front_door_outlined)),
              ]),
              const SizedBox(height: EdmnSpacing.sm),
              EdmnTextField(key: const Key('recipient-landmark'), controller: _c['landmark'], hint: t.landmarkHint, icon: Icons.flag_outlined),
            ],
          ]),
        ),
        const SizedBox(height: EdmnSpacing.sm),
        EdmnCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.paymentMethod, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
            Text(m == null ? '' : (languageOf(context) == 'en' ? m.nameEn : m.nameAr), style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
          ]),
        ),
      ],
      const SizedBox(height: EdmnSpacing.sm),
      EdmnNotice(message: q.mandatoryRightsNoticeAr, icon: Icons.gavel_rounded),
    ];
  }

  /// Turns the recipient typed at confirmation into the delivery address of THIS order. An address the buyer
  /// already saved for the same governorate, street and phone is reused instead of saving a duplicate.
  Future<String> _ensureAddress(Checkout q) async {
    final quick = ref.read(quickLocationProvider);
    if (quick == null) throw StateError('checkout-location-missing');
    final name = _c['recipient']!.text.trim();
    final phone = _c['phone']!.text.trim();
    final street = _c['street']!.text.trim();
    final existing = q.addresses.where((a) => a.governorateId == quick.governorateId && a.street.trim() == street && a.phone == phone).firstOrNull;
    if (existing != null) return existing.id;
    final govs = ref.read(governoratesProvider).value ?? const [];
    final gov = govs.where((g) => g.id == quick.governorateId).firstOrNull;
    final city = _c['city']!.text.trim().isNotEmpty ? _c['city']!.text.trim() : (gov?.nameAr ?? '');
    final id = await ref.read(mobileApiProvider).createAddress(
          CreateAddressRequest(
            recipientName: name,
            phone: phone,
            governorateId: quick.governorateId,
            city: city,
            street: street,
            building: _opt('building'),
            floor: _opt('floor'),
            apartment: _opt('apartment'),
            landmark: _opt('landmark'),
            location: quick.lat != null && quick.lng != null ? CreateAddressRequestLocation(lat: quick.lat!, lng: quick.lng!, accuracy: 0) : null,
            isDefault: q.addresses.isEmpty,
          ),
          idempotencyKey: _addressIntent.value,
        );
    ref.invalidate(addressesProvider);
    return id;
  }

  Future<void> _place(Checkout q, String? addressId) async {
    setState(() {
      _placing = true;
      _placeError = null;
    });
    try {
      final id = addressId ?? await _ensureAddress(q);
      final r = await ref.read(mobileApiProvider).placeOrder(PlaceOrderRequest(
            addressId: id,
            paymentMethod: _method!,
            checkoutKey: _checkoutKey.value,
            expectedTotalPiastres: q.cart.grandTotalPiastres + (_method == 'COD' ? q.codFeePiastres : 0),
            expectedPricingVersionId: q.cart.pricingVersionId,
            couponCode: q.cart.coupon?.code,
          ));
      ref.invalidate(cartProvider);
      ref.invalidate(ordersProvider);
      if (mounted) context.go('/orders/${r.orderId}?placed=1');
    } on ApiFailure catch (e) {
      // The total moved (price/stock/fee change): show the fresh quote; the next attempt is a NEW intent.
      if (e.code == ApiErrorCode.conflict || e.code == ApiErrorCode.invalidState) {
        _checkoutKey.reset();
        ref.invalidate(checkoutProvider);
      }
      setState(() => _placeError = e);
    } catch (e) {
      setState(() => _placeError = e);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }
}
