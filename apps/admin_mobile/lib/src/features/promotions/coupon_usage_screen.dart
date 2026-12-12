import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';

import '../monitoring/detail_screens.dart';

/// PKG-PROMO-01: per-coupon usage & cost report (read-only). Creation/approval stay on the web console.
class CouponUsageScreen extends StatelessWidget {
  const CouponUsageScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    return DetailScaffold(
      title: t.adminUsageReport,
      load: (api) => api.adminCouponUsage(id),
      build: (context, u, reload) {
        final coupon = u.coupon;
        return [
          Field(t.couponCode, '${coupon['code'] ?? ''}'),
          Field('${coupon['type'] ?? ''} · ${coupon['funder'] ?? ''}', '${coupon['status'] ?? ''}'),
          Field(t.adminAppliedCount, '${u.applied.count}', valueWidget: EgpText(u.applied.discountPiastres)),
          Field(t.adminReservedCount, '${u.reserved.count}', valueWidget: EgpText(u.reserved.discountPiastres)),
          Field(t.adminReleasedCount, '${u.released.count}'),
          Field(t.adminDiscountCost, null, valueWidget: EgpText(u.applied.discountPiastres + u.reserved.discountPiastres, style: EdmnType.bodyStrong)),
          if (u.budgetCapPiastres == null) Field(t.adminBudgetCap, t.adminNoBudgetCap) else Field(t.adminBudgetRemaining, null, valueWidget: EgpText(u.remainingBudgetPiastres)),
          // FIX-COUPONNOTE-01: Field hides an empty value, so the read-only note never rendered. A notice
          // shows it with the same text and no label.
          EdmnNotice(message: t.adminPromotionsReadonlyNote),
        ];
      },
    );
  }
}
