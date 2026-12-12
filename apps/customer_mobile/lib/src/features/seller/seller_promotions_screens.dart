import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart';
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/ui.dart';
import '../../providers.dart';
import 'seller_screens.dart' show sellerProductsProvider;

final _couponsProvider = FutureProvider<List<SellerCoupon>>((ref) => ref.watch(mobileApiProvider).sellerCoupons());
final _flashDealsProvider = FutureProvider<List<SellerFlashDeal>>((ref) => ref.watch(mobileApiProvider).sellerFlashDeals());

String couponStatusLabel(EdmnLocalizations t, String s) => switch (s) {
      'DRAFT' => t.couponStatusDraft,
      'PENDING_APPROVAL' => t.couponStatusPending,
      'ACTIVE' => t.couponStatusActive,
      'PAUSED' => t.couponStatusPaused,
      'EXPIRED' => t.couponStatusExpired,
      _ => s,
    };

String flashStatusLabel(EdmnLocalizations t, String s) => switch (s) {
      'PENDING_APPROVAL' => t.flashStatusPending,
      'ACTIVE' => t.flashStatusActive,
      'REJECTED' => t.flashStatusRejected,
      'ENDED' => t.flashStatusEnded,
      'CANCELLED' => t.flashStatusCancelled,
      _ => s,
    };

/// Board «الكوبونات والعروض» (seller): seller-funded coupons for the OWN store (no staff approval) and flash deal
/// submissions (staff-approved). The server validates and prices everything; the app only collects and displays.
class SellerPromotionsScreen extends ConsumerWidget {
  const SellerPromotionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final coupons = ref.watch(_couponsProvider);
    final deals = ref.watch(_flashDealsProvider);
    return EdmnAppScaffold(
      title: t.sellerPromotions,
      body: RefreshIndicator(
        color: EdmnColors.primary,
        onRefresh: () async {
          ref.invalidate(_couponsProvider);
          ref.invalidate(_flashDealsProvider);
        },
        child: ListView(
          padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
          children: [
            EdmnSectionHeader(title: t.myCoupons, icon: Icons.local_offer_outlined, actionLabel: t.createCoupon, onAction: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => const _CouponFormSheet())),
            AsyncView(
              value: coupons,
              onRetry: () => ref.invalidate(_couponsProvider),
              data: (items) => items.isEmpty
                  ? EdmnEmptyState(icon: Icons.local_offer_outlined, title: t.noCouponsYet)
                  : Column(children: [for (final c in items) _CouponTile(coupon: c)]),
            ),
            const SizedBox(height: EdmnSpacing.lg),
            EdmnSectionHeader(title: t.myFlashDeals, icon: Icons.bolt_outlined),
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
              child: Text(t.flashReviewNote, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
            ),
            EdmnPrimaryButton(
              key: const Key('submit-flash'),
              label: t.submitForReview,
              icon: Icons.add_rounded,
              onPressed: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => const _FlashFormSheet()),
            ),
            const SizedBox(height: EdmnSpacing.sm),
            AsyncView(
              value: deals,
              onRetry: () => ref.invalidate(_flashDealsProvider),
              data: (items) => items.isEmpty
                  ? EdmnEmptyState(icon: Icons.bolt_outlined, title: t.noFlashDealsYet)
                  : Column(children: [for (final d in items) _FlashDealTile(deal: d)]),
            ),
          ],
        ),
      ),
    );
  }
}

class _CouponTile extends ConsumerWidget {
  const _CouponTile({required this.coupon});
  final SellerCoupon coupon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final c = coupon;
    final headline = switch (c.type) {
      'PERCENT' => '${t.discount} ${(c.percentBps ?? 0) / 100}%',
      'FIXED' => '${t.discount} ${formatEgp(c.fixedPiastres, languageCode: languageOf(context))}',
      _ => t.typeFreeShipping,
    };
    return EdmnCard(
      margin: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
      padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.code, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.primaryDark, fontWeight: FontWeight.w800, letterSpacing: 1), textDirection: TextDirection.ltr),
            Text(headline, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
          ]),
        ),
        EdmnStatusChip(label: couponStatusLabel(t, c.status), tone: c.status == 'ACTIVE' ? EdmnTone.success : EdmnTone.neutral),
        if (c.status == 'ACTIVE' || c.status == 'PAUSED')
          TextButton(
            key: Key('toggle-coupon-${c.id}'),
            onPressed: () async {
              await runAction(context, () => ref.read(mobileApiProvider).setSellerCouponPaused(c.id, c.status == 'ACTIVE'));
              ref.invalidate(_couponsProvider);
            },
            child: Text(c.status == 'ACTIVE' ? t.pauseLabel : t.resumeLabel),
          ),
      ]),
    );
  }
}

class _FlashDealTile extends StatelessWidget {
  const _FlashDealTile({required this.deal});
  final SellerFlashDeal deal;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final d = deal;
    return EdmnCard(
      margin: const EdgeInsetsDirectional.only(bottom: EdmnSpacing.sm),
      padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.productTitleAr, maxLines: 1, overflow: TextOverflow.ellipsis, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary, fontWeight: FontWeight.w700)),
            Text(
              '${formatEgp(d.dealPricePiastres, languageCode: languageOf(context))} — ${t.soldOfLabel('${d.quantitySold}', '${d.quantityTotal}')}',
              style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary),
            ),
            if (d.decisionNote != null) Text(d.decisionNote!, maxLines: 2, overflow: TextOverflow.ellipsis, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
          ]),
        ),
        EdmnStatusChip(
          label: flashStatusLabel(t, d.status),
          tone: d.status == 'ACTIVE' ? EdmnTone.success : (d.status == 'REJECTED' ? EdmnTone.danger : EdmnTone.warning),
        ),
      ]),
    );
  }
}

/// Coupon create form: value fields shown per type; dates via simple «بعد كام ساعة/يوم» pickers would be clumsy,
/// so the form uses datetime text entry is avoided — starts now, duration picked in days.
class _CouponFormSheet extends ConsumerStatefulWidget {
  const _CouponFormSheet();
  @override
  ConsumerState<_CouponFormSheet> createState() => _CouponFormSheetState();
}

class _CouponFormSheetState extends ConsumerState<_CouponFormSheet> {
  final _code = TextEditingController();
  final _percent = TextEditingController();
  final _amount = TextEditingController();
  final _maxDiscount = TextEditingController();
  final _minOrder = TextEditingController();
  final _limitTotal = TextEditingController();
  final _perCustomer = TextEditingController(text: '1');
  final _days = TextEditingController(text: '30');
  String _type = 'PERCENT';
  String _condition = 'NEW_AND_USED';
  bool _firstOrderOnly = false;
  bool _stack = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _percent, _amount, _maxDiscount, _minOrder, _limitTotal, _perCustomer, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Parses an EGP amount the user typed. Null when the field is empty or not a number.
  ///
  /// FIX-COUPON-01: the old `double.tryParse(v.trim())!` threw a null-check error on any non-numeric input
  /// ("12,5", "12.5.5", Arabic-Indic digits), before the try block, so the screen died with no message.
  int? _egp(String v) {
    final s = v.trim();
    if (s.isEmpty) return null;
    final n = double.tryParse(s);
    return n == null ? null : (n * 100).round();
  }

  /// True when the field has text that is not a number, so the form can say so instead of throwing.
  bool _unparsable(String v) => v.trim().isNotEmpty && double.tryParse(v.trim()) == null;

  Future<void> _submit() async {
    final t = EdmnLocalizations.of(context);
    final days = int.tryParse(_days.text.trim()) ?? 0;
    if (_unparsable(_percent.text) || _unparsable(_amount.text) || _unparsable(_maxDiscount.text) || _unparsable(_minOrder.text)) {
      showEdmnMessage(context, t.errorValidation, error: true);
      return;
    }
    // FIX-SILENTVALID-01: these four checks returned silently, so the save button looked dead. Each one
    // now says what is missing before it returns.
    if (_code.text.trim().length < 3) {
      showEdmnMessage(context, t.couponCode, error: true);
      return;
    }
    if (days < 1) {
      showEdmnMessage(context, t.fieldRequired, error: true);
      return;
    }
    if (_type == 'PERCENT' && (double.tryParse(_percent.text.trim()) ?? 0) <= 0) {
      showEdmnMessage(context, t.errorValidation, error: true);
      return;
    }
    if (_type == 'FIXED' && (_egp(_amount.text) ?? 0) <= 0) {
      showEdmnMessage(context, t.errorValidation, error: true);
      return;
    }
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      await ref.read(mobileApiProvider).createSellerCoupon(
            CreateSellerCouponRequest(
              code: _code.text.trim(),
              type: _type,
              percentBps: _type == 'PERCENT' ? ((double.tryParse(_percent.text.trim()) ?? 0) * 100).round() : null,
              fixedPiastres: _type == 'FIXED' ? _egp(_amount.text) : null,
              maxDiscountPiastres: _egp(_maxDiscount.text),
              minOrderPiastres: _egp(_minOrder.text) ?? 0,
              startsAt: now.toIso8601String(),
              endsAt: now.add(Duration(days: days)).toIso8601String(),
              usageLimitTotal: int.tryParse(_limitTotal.text.trim()),
              usageLimitPerCustomer: int.tryParse(_perCustomer.text.trim()) ?? 1,
              firstOrderOnly: _firstOrderOnly,
              condition: _condition,
              allowStackWithFlash: _stack,
            ),
            idempotencyKey: newIdempotencyKey(),
          );
      ref.invalidate(_couponsProvider);
      if (mounted) {
        Navigator.of(context).pop();
        showEdmnMessage(context, t.couponCreated);
      }
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.createCoupon, style: EdmnType.section.copyWith(color: EdmnColors.textPrimary)),
          const SizedBox(height: EdmnSpacing.sm),
          EdmnTextField(controller: _code, hint: t.couponCode, textDirection: TextDirection.ltr, onChanged: (_) => setState(() {})),
          const SizedBox(height: EdmnSpacing.xs),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: InputDecoration(labelText: t.couponType),
            items: [
              DropdownMenuItem(value: 'PERCENT', child: Text(t.typePercent)),
              DropdownMenuItem(value: 'FIXED', child: Text(t.typeFixed)),
              DropdownMenuItem(value: 'FREE_SHIPPING', child: Text(t.typeFreeShipping)),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'PERCENT'),
          ),
          if (_type == 'PERCENT') ...[
            const SizedBox(height: EdmnSpacing.xs),
            EdmnTextField(controller: _percent, hint: t.percentLabel, keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr),
          ],
          if (_type == 'FIXED') ...[
            const SizedBox(height: EdmnSpacing.xs),
            EdmnTextField(controller: _amount, hint: t.amountLabel, keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr),
          ],
          if (_type != 'FREE_SHIPPING') ...[
            const SizedBox(height: EdmnSpacing.xs),
            EdmnTextField(controller: _maxDiscount, hint: t.maxDiscountLabel, keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr),
          ],
          const SizedBox(height: EdmnSpacing.xs),
          EdmnTextField(controller: _minOrder, hint: t.minOrderLabel, keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr),
          const SizedBox(height: EdmnSpacing.xs),
          Row(children: [
            Expanded(child: EdmnTextField(controller: _limitTotal, hint: t.usageLimitLabel, keyboardType: TextInputType.number, textDirection: TextDirection.ltr)),
            const SizedBox(width: EdmnSpacing.xs),
            Expanded(child: EdmnTextField(controller: _perCustomer, hint: t.perCustomerLimitLabel, keyboardType: TextInputType.number, textDirection: TextDirection.ltr)),
          ]),
          const SizedBox(height: EdmnSpacing.xs),
          EdmnTextField(controller: _days, hint: '${t.endsAtLabel} (${t.daysShort} ×)', keyboardType: TextInputType.number, textDirection: TextDirection.ltr),
          const SizedBox(height: EdmnSpacing.xs),
          DropdownButtonFormField<String>(
            initialValue: _condition,
            decoration: InputDecoration(labelText: t.conditionLabel),
            items: [
              DropdownMenuItem(value: 'NEW_AND_USED', child: Text(t.conditionNewAndUsed)),
              DropdownMenuItem(value: 'NEW_ONLY', child: Text(t.conditionNewOnly)),
            ],
            onChanged: (v) => setState(() => _condition = v ?? 'NEW_AND_USED'),
          ),
          EdmnInkSwitchListTile(
            contentPadding: EdgeInsetsDirectional.zero,
            title: Text(t.firstOrderOnlyLabel, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
            value: _firstOrderOnly,
            onChanged: (v) => setState(() => _firstOrderOnly = v),
          ),
          EdmnInkSwitchListTile(
            contentPadding: EdgeInsetsDirectional.zero,
            title: Text(t.stackWithFlashLabel, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
            value: _stack,
            onChanged: (v) => setState(() => _stack = v),
          ),
          const SizedBox(height: EdmnSpacing.sm),
          EdmnPrimaryButton(key: const Key('create-coupon-submit'), label: t.createCoupon, loading: _busy, onPressed: _busy ? null : _submit),
        ]),
      ),
    );
  }
}

class _FlashFormSheet extends ConsumerStatefulWidget {
  const _FlashFormSheet();
  @override
  ConsumerState<_FlashFormSheet> createState() => _FlashFormSheetState();
}

class _FlashFormSheetState extends ConsumerState<_FlashFormSheet> {
  final _price = TextEditingController();
  final _qty = TextEditingController();
  final _days = TextEditingController(text: '2');
  String? _productId;
  String? _variantId;
  bool _busy = false;

  @override
  void dispose() {
    _price.dispose();
    _qty.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = EdmnLocalizations.of(context);
    // FIX-FLASHSALE-01: a non-numeric price used to throw FormatException before the try block, so the
    // button did nothing and no message appeared. Parse safely and say what is wrong.
    final typedPrice = _price.text.trim();
    final parsedPrice = typedPrice.isEmpty ? null : double.tryParse(typedPrice);
    if (typedPrice.isNotEmpty && parsedPrice == null) {
      showEdmnMessage(context, t.errorValidation, error: true);
      return;
    }
    final price = parsedPrice == null ? 0 : (parsedPrice * 100).round();
    final qty = int.tryParse(_qty.text.trim()) ?? 0;
    final days = int.tryParse(_days.text.trim()) ?? 0;
    // FIX-SILENTVALID-01: same silent return as the coupon sheet.
    if (_productId == null) {
      showEdmnMessage(context, t.fieldRequired, error: true);
      return;
    }
    if (price <= 0 || qty <= 0 || days < 1) {
      showEdmnMessage(context, t.errorValidation, error: true);
      return;
    }
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      await ref.read(mobileApiProvider).submitSellerFlashDeal(
            SubmitSellerFlashDealRequest(
              productId: _productId!,
              variantId: _variantId,
              dealPricePiastres: price,
              quantityTotal: qty,
              startsAt: now.toIso8601String(),
              endsAt: now.add(Duration(days: days)).toIso8601String(),
            ),
            idempotencyKey: newIdempotencyKey(),
          );
      ref.invalidate(_flashDealsProvider);
      if (mounted) {
        Navigator.of(context).pop();
        showEdmnMessage(context, t.flashSubmitted);
      }
    } catch (e) {
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final products = ref.watch(sellerProductsProvider).value?.items ?? const <ListSellerProductsResponseItemsItem>[];
    final product = products.where((p) => p.id == _productId).firstOrNull;
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t.flashDeal, style: EdmnType.section.copyWith(color: EdmnColors.textPrimary)),
          const SizedBox(height: EdmnSpacing.xs),
          Text(t.flashReviewNote, style: EdmnType.secondary.copyWith(color: EdmnColors.textSecondary)),
          const SizedBox(height: EdmnSpacing.sm),
          DropdownButtonFormField<String>(
            initialValue: _productId,
            decoration: InputDecoration(labelText: t.pickProduct),
            items: [for (final p in products) DropdownMenuItem(value: p.id, child: Text(p.titleAr, maxLines: 1, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() {
              _productId = v;
              _variantId = null;
            }),
          ),
          if (product != null && product.variants.isNotEmpty) ...[
            const SizedBox(height: EdmnSpacing.xs),
            DropdownButtonFormField<String?>(
              initialValue: _variantId,
              decoration: InputDecoration(labelText: t.pickVariantOptional),
              items: [
                DropdownMenuItem(value: null, child: Text(t.allVariants)),
                for (final v in product.variants) DropdownMenuItem(value: v.id, child: Text(v.label.isEmpty ? v.id : v.label)),
              ],
              onChanged: (v) => setState(() => _variantId = v),
            ),
          ],
          const SizedBox(height: EdmnSpacing.xs),
          EdmnTextField(controller: _price, hint: t.dealPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), textDirection: TextDirection.ltr),
          const SizedBox(height: EdmnSpacing.xs),
          Row(children: [
            Expanded(child: EdmnTextField(controller: _qty, hint: t.dealQuantity, keyboardType: TextInputType.number, textDirection: TextDirection.ltr)),
            const SizedBox(width: EdmnSpacing.xs),
            Expanded(child: EdmnTextField(controller: _days, hint: '${t.endsAtLabel} (${t.daysShort} ×)', keyboardType: TextInputType.number, textDirection: TextDirection.ltr)),
          ]),
          const SizedBox(height: EdmnSpacing.sm),
          EdmnPrimaryButton(key: const Key('submit-flash-deal'), label: t.submitForReview, loading: _busy, onPressed: _busy ? null : _submit),
        ]),
      ),
    );
  }
}
