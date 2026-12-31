/// PKG-QA-SELLERSTATS-01 — seller sales dashboard on the seller home: period pills, KPI grid,
/// 14-day sales bars, top products, attention list, condition split, CSV export.
/// Read-only: every number comes from the server; finance numbers reuse finance.view.
library;

import 'dart:convert' show utf8;

import 'package:edmn_api/mobile.dart';
import 'package:edmn_core/edmn_core.dart' show formatEgp;
import 'package:edmn_design/edmn_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../common/share.dart';
import '../../common/ui.dart';
import '../../providers.dart';

const _periods = ['today', '7d', '30d', '90d'];

final sellerDashboardProvider = FutureProvider.family<SellerDashboard, String>((ref, period) => ref.watch(mobileApiProvider).sellerDashboard(period: period));

String _responseDuration(EdmnLocalizations t, double? minutes) {
  if (minutes == null) return '—';
  if (minutes < 60) return t.dashMinutes('${minutes.round()}');
  if (minutes < 1440) return t.dashHours('${(minutes / 60).round()}');
  return t.dashDays('${(minutes / 1440).round()}');
}

String _periodLabel(EdmnLocalizations t, String key) => switch (key) {
      'today' => t.dashToday,
      '7d' => t.dash7d,
      '30d' => t.dash30d,
      _ => t.dash90d,
    };

class SellerDashboardSection extends ConsumerStatefulWidget {
  const SellerDashboardSection({super.key});

  @override
  ConsumerState<SellerDashboardSection> createState() => _SellerDashboardSectionState();
}

class _SellerDashboardSectionState extends ConsumerState<SellerDashboardSection> {
  String _period = '30d';
  bool _exporting = false;

  Future<void> _exportCsv() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final r = await ref.read(mobileApiProvider).sellerOrdersCsv(period: _period);
      await ref.read(shareServiceProvider).shareFile(utf8.encode(r), fileName: 'orders-$_period.csv', mimeType: 'text/csv');
    } catch (e) {
      // FIX-SNACKBARS-01: use the shared message helper so the error looks and lasts like every other one.
      if (mounted) showEdmnMessage(context, apiErrorMessage(context, e), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final d = ref.watch(sellerDashboardProvider(_period));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsetsDirectional.only(start: EdmnSpacing.screen, end: EdmnSpacing.xs, top: EdmnSpacing.md),
        child: Row(children: [
          Expanded(child: Text(t.dashTitle, style: EdmnType.section.copyWith(color: EdmnColors.textPrimary))),
          IconButton(key: const Key('dash-csv'), tooltip: t.dashExportCsv, onPressed: _exporting ? null : _exportCsv, icon: const Icon(Icons.ios_share_outlined)),
        ]),
      ),
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen),
          children: [
            for (final p in _periods)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: EdmnSpacing.sm),
                child: ChoiceChip(
                  key: Key('dash-period-$p'),
                  label: Text(_periodLabel(t, p)),
                  selected: _period == p,
                  onSelected: (_) => setState(() => _period = p),
                ),
              ),
          ],
        ),
      ),
      AsyncView(
        value: d,
        skeleton: true,
        onRetry: () => ref.invalidate(sellerDashboardProvider(_period)),
        data: (r) => _DashboardBody(period: _period, d: r),
      ),
    ]);
  }
}

class _DeltaText extends StatelessWidget {
  const _DeltaText({required this.pct});
  final double? pct;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    if (pct == null) return Text(t.dashNoCompare, style: EdmnType.caption.copyWith(color: EdmnColors.disabled));
    final up = pct! >= 0;
    return Text(
      '${up ? '↑' : '↓'} ${pct!.abs().toStringAsFixed(1)}%',
      key: Key('dash-delta-${pct!.toStringAsFixed(1)}'),
      style: EdmnType.caption.copyWith(color: up ? EdmnColors.success : EdmnColors.error),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.period, required this.d});
  final String period;
  final SellerDashboard d;

  double? _delta(String key) => d.deltas[key];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = EdmnLocalizations.of(context);
    final maxDay = d.daily.fold<int>(0, (m, day) => day.grossSales > m ? day.grossSales : m);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
        mainAxisSpacing: EdmnSpacing.sm,
        crossAxisSpacing: EdmnSpacing.sm,
        childAspectRatio: 2.0,
        children: [
          _KpiTile(tileKey: const Key('dash-net-payable'), label: t.dashNetPayable, icon: Icons.account_balance_wallet_outlined, value: EgpText(d.kpis.netPayable), delta: _delta('netPayable')),
          _KpiTile(tileKey: const Key('dash-gross'), label: t.dashGross, icon: Icons.payments_outlined, value: EgpText(d.kpis.grossSales), delta: _delta('grossSales')),
          _KpiTile(tileKey: const Key('dash-orders'), label: t.dashOrders, icon: Icons.receipt_long_outlined, value: Text('${d.kpis.orderCount}'), delta: _delta('orderCount')),
          _KpiTile(tileKey: const Key('dash-views'), label: t.dashViews, icon: Icons.visibility_outlined, value: Text('${d.kpis.views}'), delta: _delta('views')),
        ],
      ),
      Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: EdmnSpacing.screen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t.dashConversion}: ${(d.kpis.conversionRate * 100).toStringAsFixed(1)}% · ${t.dashAov}: ${formatEgp(d.kpis.avgOrderValue, languageCode: t.localeName)}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
          if (d.kpis.awaitingShipping > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
              child: Text(t.dashAttentionAwaiting('${d.kpis.awaitingShipping}'), style: EdmnType.caption.copyWith(color: EdmnColors.warning)),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
            child: Text('${t.dashFirstResponse}: ${_responseDuration(t, d.kpis.avgFirstResponseMinutes)}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
          ),
        ]),
      ),
      if (d.daily.isNotEmpty)
        EdmnCard(
          key: const Key('dash-chart'),
          margin: const EdgeInsetsDirectional.all(EdmnSpacing.screen),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.dashDaily, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
            const SizedBox(height: EdmnSpacing.sm),
            SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final day in d.daily)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(horizontal: 1),
                        child: Container(
                          height: maxDay == 0 ? 2 : (day.grossSales / maxDay * 116).clamp(2.0, 116.0),
                          decoration: BoxDecoration(color: EdmnColors.primary.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      if (d.topProducts.isNotEmpty)
        EdmnCard(
          key: const Key('dash-top-products'),
          margin: const EdgeInsetsDirectional.only(start: EdmnSpacing.screen, end: EdmnSpacing.screen, bottom: EdmnSpacing.screen),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.dashTopProducts, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
            for (final p in d.topProducts)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.sm),
                child: Row(children: [
                  Expanded(child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: EdmnType.body.copyWith(color: EdmnColors.textPrimary))),
                  Text('${p.quantity} · ', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
                  EgpText(p.revenue, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
                ]),
              ),
          ]),
        ),
      if (d.attention.viewsNoSales.isNotEmpty || d.attention.lowStock.isNotEmpty || d.attention.staleQuestions.isNotEmpty)
        EdmnCard(
          key: const Key('dash-attention'),
          margin: const EdgeInsetsDirectional.only(start: EdmnSpacing.screen, end: EdmnSpacing.screen, bottom: EdmnSpacing.screen),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.dashAttention, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.warning)),
            for (final p in d.attention.viewsNoSales)
              _AttentionRow(text: t.dashAttentionNoSales(p.title)),
            for (final p in d.attention.lowStock)
              _AttentionRow(text: t.dashAttentionLowStock(p.title, '${p.available}')),
            for (final q in d.attention.staleQuestions)
              _AttentionRow(
                text: t.dashAttentionQuestion(q.productTitle),
                // FIX-DASHQA-01: the row and the button below only invalidated a provider and never moved
                // the seller to the inbox, so they looked like navigation and did nothing visible.
                onTap: () => context.push('/seller/questions'),
              ),
            Padding(
              padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
              child: TextButton(
                key: const Key('dash-attention-open'),
                onPressed: () => context.push('/seller/questions'),
                child: Text(t.sellerQaTitle),
              ),
            ),
          ]),
        ),
      Padding(
        padding: const EdgeInsetsDirectional.only(start: EdmnSpacing.screen, end: EdmnSpacing.screen, bottom: EdmnSpacing.screen),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.dashCondition, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
          const SizedBox(height: EdmnSpacing.xs),
          Row(children: [
            Expanded(child: _ConditionCard(label: t.conditionNew, d: _byCondition(d, 'NEW'))),
            const SizedBox(width: EdmnSpacing.sm),
            Expanded(child: _ConditionCard(label: t.conditionUsed, d: _byCondition(d, 'USED'))),
          ]),
        ]),
      ),
    ]);
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(top: EdmnSpacing.xs),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, size: EdmnSizes.iconSm, color: EdmnColors.warning),
            const SizedBox(width: EdmnSpacing.xs),
            Expanded(child: Text(text, style: EdmnType.caption.copyWith(color: EdmnColors.textPrimary))),
          ]),
        ),
      );
}

SellerDashboardByConditionItem? _byCondition(SellerDashboard d, String condition) {
  for (final c in d.byCondition) {
    if (c.condition == condition) return c;
  }
  return null;
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.tileKey, required this.label, required this.icon, required this.value, required this.delta});
  final Key tileKey;
  final String label;
  final IconData icon;
  final Widget value;
  final double? delta;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        EdmnStatTile(key: tileKey, label: label, icon: icon, value: value),
        Padding(padding: const EdgeInsetsDirectional.only(start: EdmnSpacing.sm), child: _DeltaText(pct: delta)),
      ]);
}

class _ConditionCard extends StatelessWidget {
  const _ConditionCard({required this.label, required this.d});
  final String label;
  final SellerDashboardByConditionItem? d;

  @override
  Widget build(BuildContext context) {
    final t = EdmnLocalizations.of(context);
    final v = d;
    return Container(
      padding: const EdgeInsetsDirectional.all(EdmnSpacing.sm),
      decoration: BoxDecoration(color: EdmnColors.surface, borderRadius: BorderRadius.circular(EdmnRadii.card)),
      child: v == null
          ? Text('$label: —', style: EdmnType.caption.copyWith(color: EdmnColors.disabled))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
              EgpText(v.grossSales, style: EdmnType.bodyStrong.copyWith(color: EdmnColors.textPrimary)),
              Text('${t.dashOrders}: ${v.quantity}', style: EdmnType.caption.copyWith(color: EdmnColors.textSecondary)),
            ]),
    );
  }
}
