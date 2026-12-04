import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart' show formatEgp, newIdempotencyKey;
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers.dart';

/// PKG-ENGAGE-01: active price / stock alerts for one product (signed-in only; signed out = no alerts).
final priceAlertsProvider = FutureProvider.autoDispose.family<PriceAlerts?, String>((ref, productId) async {
  if (!ref.watch(signedInProvider)) return null;
  return ref.watch(mobileApiProvider).priceAlerts(productId: productId);
});

/// «نبّهني لو السعر نزل» always; «نبّهني لما يرجع» only while the product is out of stock.
class PriceAlertButtons extends ConsumerWidget {
  const PriceAlertButtons({super.key, required this.productId, required this.inStock});
  final String productId;
  final bool inStock;

  Future<void> _toggle(BuildContext context, WidgetRef ref, String kind, bool on) async {
    final t = EdmnLocalizations.of(context);
    if (!ref.read(signedInProvider)) {
      final here = GoRouterState.of(context).uri.toString();
      context.push('/sign-in?next=${Uri.encodeComponent(here)}');
      return;
    }
    try {
      final api = ref.read(mobileApiProvider);
      final key = newIdempotencyKey();
      if (on) {
        await api.cancelPriceAlert(productId, kind, idempotencyKey: key);
      } else {
        await api.setPriceAlert(productId, kind, idempotencyKey: key);
      }
      ref.invalidate(priceAlertsProvider(productId));
      if (context.mounted) showEdmnMessage(context, on ? t.alertCancelledDone : t.alertSetDone);
    } catch (e) {
      if (context.mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final active = ref.watch(priceAlertsProvider(productId)).value?.items.map((i) => i.kind).toSet() ?? const <String>{};
    Widget chip(String kind, String label) {
      final on = active.contains(kind);
      return EdmnSecondaryButton(
        key: Key('alert-$kind'),
        compact: true,
        icon: on ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
        label: on ? '${t.alertOn}: $label' : label,
        onPressed: () => _toggle(context, ref, kind, on),
      );
    }

    return Wrap(spacing: EdmnSpacing.xs, runSpacing: EdmnSpacing.xs, children: [
      chip('PRICE_DROP', t.alertPriceDrop),
      if (!inStock) chip('BACK_IN_STOCK', t.alertBackInStock),
    ]);
  }
}

final installmentQuoteProvider = FutureProvider.autoDispose.family<InstallmentQuote?, int>((ref, amount) async {
  if (!ref.watch(signedInProvider) || amount <= 0) return null;
  try {
    return await ref.watch(mobileApiProvider).installmentQuote(amount);
  } catch (_) {
    return null; // display only: any failure hides the line
  }
});

/// «قسّطها على X شهر». Renders nothing unless the server says installments are enabled (OFF by default everywhere).
class InstallmentLine extends ConsumerWidget {
  const InstallmentLine({super.key, required this.amountPiastres});
  final int amountPiastres;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(installmentQuoteProvider(amountPiastres)).value;
    if (q == null || !q.enabled || q.plans.isEmpty) return const SizedBox.shrink();
    final t = EdmnLocalizations.of(context);
    final p = q.plans.last;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
      child: EdmnNotice(
        key: const Key('installment-line'),
        title: t.installmentLine(p.months, formatEgp(p.monthlyPiastres, languageCode: t.localeName)),
        message: '${q.providerNameAr ?? ''} · ${t.installmentMockNote}',
        tone: EdmnTone.info,
      ),
    );
  }
}
