import { and, eq, inArray, sql } from 'drizzle-orm';
import { hasPermission, requireSeller, requireUser, type Actor } from '@/server/core/actor';
import { forbidden, notFound, validation } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { files, productImages, sellers } from '@/server/db/schema';
import { publicMediaUrl } from '@/server/modules/catalog/public-read';
import { sellerAvgResponseMinutes } from '@/server/modules/qa/service';
import { sellerViewsBetween } from '@/server/modules/qa/views';

/**
 * PKG-QA-SELLERSTATS-01: the seller sales dashboard («لوحة مبيعات البائع»).
 * READ-ONLY on real data — never moves money, never invents numbers. «صافي المستحق ليك» comes from the
 * same ledger source as the seller statement and matches it to the piastre. Day boundaries are Cairo days.
 */

const CAIRO = 'Africa/Cairo';
export type DashboardPeriod = { key: 'today' | '7d' | '30d' | '90d' | 'custom'; from: string; to: string };

/** Cairo ISO day (yyyy-mm-dd) offset from a Cairo day by n days. */
function cairoDay(offsetDays = 0, base?: Date): string {
  const d = base ?? new Date();
  const cairo = new Date(d.getTime() + offsetDays * 86_400_000);
  // en-CA gives yyyy-mm-dd
  return cairo.toLocaleDateString('en-CA', { timeZone: CAIRO });
}

export function resolvePeriod(key: string, from?: string | null, to?: string | null): DashboardPeriod {
  const today = cairoDay();
  if (key === 'today') return { key: 'today', from: today, to: today };
  if (key === '7d' || key === '30d' || key === '90d') {
    const n = Number.parseInt(key, 10);
    return { key, from: cairoDay(-(n - 1)), to: today };
  }
  if (key === 'custom') {
    const f = (from ?? '').trim();
    const t = (to ?? '').trim();
    if (!/^\d{4}-\d{2}-\d{2}$/.test(f) || !/^\d{4}-\d{2}-\d{2}$/.test(t)) throw validation('حدد فترة صحيحة (yyyy-mm-dd)');
    if (f > t) throw validation('بداية الفترة لازم تكون قبل نهايتها');
    const span = (Date.parse(t) - Date.parse(f)) / 86_400_000;
    if (span > 366) throw validation('الفترة أطول من سنة');
    return { key: 'custom', from: f, to: t };
  }
  throw validation('فترة غير معروفة');
}

/** The window of the same length immediately before [from]. */
function previousPeriod(p: DashboardPeriod): { from: string; to: string } {
  const span = Math.round((Date.parse(p.to) - Date.parse(p.from)) / 86_400_000) + 1;
  const prevTo = new Date(Date.parse(p.from) - 86_400_000).toISOString().slice(0, 10);
  const prevFrom = new Date(Date.parse(p.from) - span * 86_400_000).toISOString().slice(0, 10);
  return { from: prevFrom, to: prevTo };
}

/** Seller dashboard: own store only. Admin read-only with sellers.view. Anything else is refused (IDOR). */
export function authorizeDashboard(actor: Actor, requestedSellerId?: string | null): string {
  if (actor.type === 'SELLER') {
    const own = requireSeller(actor);
    if (requestedSellerId && requestedSellerId !== own) throw forbidden('بيانات متجرك أنت بس');
    return own;
  }
  if (actor.type === 'ADMIN' && hasPermission(actor, 'sellers.view')) {
    if (!requestedSellerId) throw validation('حدد المتجر');
    return requestedSellerId;
  }
  throw forbidden();
}

interface Kpis {
  grossSales: number;
  orderCount: number;
  avgOrderValue: number;
  netPayable: number;
  awaitingShipping: number;
  returnRate: number;
  cancelRate: number;
  ratingAvg: number;
  ratingCount: number;
  avgFirstResponseMinutes: number | null;
  views: number;
  conversionRate: number;
}

async function computeKpis(sellerId: string, from: string, to: string): Promise<Kpis> {
  const r = await db.execute<{
    gross: string; orders: string; delivered: string; returned: string; cancelled: string; placed: string;
  }>(sql`
    with paid as (
      select * from seller_orders so
      where so.seller_id = ${sellerId} and so.paid_at is not null
        and (so.paid_at at time zone ${CAIRO})::date between ${from} and ${to}
    ), deliv as (
      select count(*)::int n from seller_orders so
      where so.seller_id = ${sellerId} and so.delivered_at is not null
        and (so.delivered_at at time zone ${CAIRO})::date between ${from} and ${to}
    ), rets as (
      select count(*)::int n from returns r
      where r.seller_id = ${sellerId} and r.status not in ('REJECTED','CANCELLED')
        and (r.created_at at time zone ${CAIRO})::date between ${from} and ${to}
    ), canc as (
      select count(*)::int n from seller_orders so
      where so.seller_id = ${sellerId} and so.cancelled_at is not null
        and (so.cancelled_at at time zone ${CAIRO})::date between ${from} and ${to}
    ), placed as (
      select count(*)::int n from seller_orders so
      where so.seller_id = ${sellerId}
        and (so.created_at at time zone ${CAIRO})::date between ${from} and ${to}
    )
    select
      coalesce((select sum(p.merchandise_subtotal - (p.discount_total - p.platform_discount_total)) from paid p), 0)::text gross,
      (select count(*)::int from paid)::text orders,
      (select n from deliv)::text delivered,
      (select n from rets)::text returned,
      (select n from canc)::text cancelled,
      (select n from placed)::text placed
  `);
  const row = r.rows[0];
  const gross = Number(row.gross);
  const orderCount = Number(row.orders);
  const delivered = Number(row.delivered);
  const returned = Number(row.returned);
  const cancelled = Number(row.cancelled);
  const placed = Number(row.placed);

  // «صافي المستحق ليك» — the SAME ledger accounts the seller statement reconciles against.
  const net = await db.execute<{ net: string }>(sql`
    select coalesce(sum(l.credit - l.debit), 0)::text net
    from journal_entries e
    join journal_lines l on l.entry_id = e.id
    join ledger_accounts a on a.id = l.account_id and a.seller_id = ${sellerId}
    where a.code in ('SELLER_PENDING','SELLER_AVAILABLE','SELLER_WITHDRAWAL_RESERVED')
      and (e.created_at at time zone ${CAIRO})::date between ${from} and ${to}
  `);

  const [{ awaiting }] = (
    await db.execute<{ awaiting: number }>(sql`
      select count(*)::int awaiting from seller_orders so
      where so.seller_id = ${sellerId} and so.status in ('PAID','SELLER_CONFIRMED','PROCESSING','READY_TO_SHIP')
    `)
  ).rows;

  const [s] = await db.select({ ratingAvg: sellers.ratingAvg, ratingCount: sellers.ratingCount }).from(sellers).where(eq(sellers.id, sellerId));
  if (!s) throw notFound('المتجر');
  const views = await sellerViewsBetween(sellerId, from, to);
  const avgResponse = await sellerAvgResponseMinutes(sellerId);

  return {
    grossSales: gross,
    orderCount,
    avgOrderValue: orderCount > 0 ? Math.round(gross / orderCount) : 0,
    netPayable: Number(net.rows[0].net),
    awaitingShipping: awaiting,
    returnRate: delivered > 0 ? returned / delivered : 0,
    cancelRate: placed > 0 ? cancelled / placed : 0,
    ratingAvg: Number(s.ratingAvg),
    ratingCount: s.ratingCount,
    avgFirstResponseMinutes: avgResponse,
    views,
    conversionRate: views > 0 ? orderCount / views : 0,
  };
}

function deltaPct(cur: number, prev: number): number | null {
  if (prev === 0) return cur === 0 ? 0 : null; // null = «مفيش مقارنة» (the period before had nothing)
  return (cur - prev) / prev;
}

export interface DashboardData {
  period: DashboardPeriod;
  previous: { from: string; to: string };
  kpis: Kpis;
  deltas: Record<keyof Omit<Kpis, 'ratingAvg' | 'ratingCount' | 'avgFirstResponseMinutes' | 'awaitingShipping'>, number | null>;
  daily: { day: string; grossSales: number; orders: number }[];
  topProducts: { productId: string; title: string; imageUrl: string | null; quantity: number; revenue: number; views: number; conversionRate: number }[];
  attention: {
    viewsNoSales: { productId: string; title: string; views: number }[];
    lowStock: { productId: string; title: string; available: number }[];
    staleQuestions: { questionId: string; productTitle: string; questionText: string; waitingHours: number }[];
  };
  byCondition: { condition: 'NEW' | 'USED'; grossSales: number; quantity: number }[];
}

/* Five-minute cache for the long periods; «النهاردة» is always fresh (owner spec). */
const cache = new Map<string, { at: number; data: DashboardData }>();
const CACHE_TTL_MS = 5 * 60_000;

export async function sellerDashboard(actor: Actor, requestedSellerId: string | null, period: DashboardPeriod): Promise<DashboardData> {
  requireUser(actor);
  const sellerId = authorizeDashboard(actor, requestedSellerId);
  const cacheKey = `${sellerId}|${period.from}|${period.to}`;
  if (period.key !== 'today') {
    const hit = cache.get(cacheKey);
    if (hit && Date.now() - hit.at < CACHE_TTL_MS) return hit.data;
  }
  const prev = previousPeriod(period);
  const [kpis, prevKpis] = await Promise.all([computeKpis(sellerId, period.from, period.to), computeKpis(sellerId, prev.from, prev.to)]);

  const daily = (
    await db.execute<{ day: string; gross: string; orders: string }>(sql`
      select (so.paid_at at time zone ${CAIRO})::date::text as "day",
        coalesce(sum(so.merchandise_subtotal - (so.discount_total - so.platform_discount_total)), 0)::text gross,
        count(*)::int orders
      from seller_orders so
      where so.seller_id = ${sellerId} and so.paid_at is not null
        and (so.paid_at at time zone ${CAIRO})::date between ${period.from} and ${period.to}
      group by 1 order by 1
    `)
  ).rows.map((x) => ({ day: x.day, grossSales: Number(x.gross), orders: Number(x.orders) }));

  const top = (
    await db.execute<{ product_id: string; title: string; qty: string; revenue: string; views: string }>(sql`
      with sold as (
        select oi.product_id, max(oi.title_snapshot) title, sum(oi.quantity)::int qty, sum(oi.line_total) revenue
        from order_items oi
        join seller_orders so on so.id = oi.seller_order_id
        where so.seller_id = ${sellerId} and so.paid_at is not null
          and (so.paid_at at time zone ${CAIRO})::date between ${period.from} and ${period.to}
        group by oi.product_id
        order by qty desc, revenue desc
        limit 10
      )
      select s.product_id, s.title, s.qty::text, s.revenue::text,
        coalesce((select sum(v.views) from product_view_daily v where v.product_id = s.product_id and v.day between ${period.from} and ${period.to}), 0)::text views
      from sold s
    `)
  ).rows;
  const topIds = top.map((t) => t.product_id);
  const imageRows = topIds.length
    ? await db
        .select({ productId: productImages.productId, key: files.storageKey })
        .from(productImages)
        .innerJoin(files, eq(productImages.fileId, files.id))
        .where(and(inArray(productImages.productId, topIds), eq(productImages.sortOrder, 0)))
    : [];
  const imageById = new Map(imageRows.map((r) => [r.productId, r.key]));

  const viewsNoSales = (
    await db.execute<{ product_id: string; title: string; views: string }>(sql`
      select v.product_id, max(p.title_ar) title, sum(v.views)::text views
      from product_view_daily v
      join products p on p.id = v.product_id
      where p.seller_id = ${sellerId} and v.day between ${period.from} and ${period.to}
        and not exists (
          select 1 from order_items oi
          join seller_orders so on so.id = oi.seller_order_id
          where oi.product_id = v.product_id and so.paid_at is not null
            and (so.paid_at at time zone ${CAIRO})::date between ${period.from} and ${period.to}
        )
      group by v.product_id
      having sum(v.views) >= 20
      order by views desc
      limit 10
    `)
  ).rows;

  const lowStock = (
    await db.execute<{ product_id: string; title: string; available: string }>(sql`
      select pv.product_id, max(p.title_ar) title, sum(pv.stock_on_hand - pv.reserved)::int available
      from product_variants pv
      join products p on p.id = pv.product_id
      where p.seller_id = ${sellerId} and p.status = 'LIVE'
      group by pv.product_id
      having sum(pv.stock_on_hand - pv.reserved) < 3
      order by available asc
      limit 10
    `)
  ).rows;

  const staleQuestions = (
    await db.execute<{ id: string; title: string; text: string; waiting: string }>(sql`
      select q.id, p.title_ar title, q.question_text text,
        round(extract(epoch from (now() - q.created_at)) / 3600)::int::text waiting
      from product_questions q
      join products p on p.id = q.product_id
      where p.seller_id = ${sellerId} and q.status = 'PUBLISHED' and q.first_answered_at is null
        and q.created_at < now() - interval '24 hours'
      order by q.created_at asc
      limit 10
    `)
  ).rows;

  const byCondition = (
    await db.execute<{ condition: 'NEW' | 'USED'; gross: string; qty: string }>(sql`
      select p.condition, coalesce(sum(oi.line_total), 0)::text gross, coalesce(sum(oi.quantity), 0)::int qty
      from order_items oi
      join seller_orders so on so.id = oi.seller_order_id
      join products p on p.id = oi.product_id
      where so.seller_id = ${sellerId} and so.paid_at is not null
        and (so.paid_at at time zone ${CAIRO})::date between ${period.from} and ${period.to}
      group by p.condition
    `)
  ).rows;

  const data: DashboardData = {
    period,
    previous: prev,
    kpis,
    deltas: {
      grossSales: deltaPct(kpis.grossSales, prevKpis.grossSales),
      orderCount: deltaPct(kpis.orderCount, prevKpis.orderCount),
      avgOrderValue: deltaPct(kpis.avgOrderValue, prevKpis.avgOrderValue),
      netPayable: deltaPct(kpis.netPayable, prevKpis.netPayable),
      returnRate: deltaPct(kpis.returnRate, prevKpis.returnRate),
      cancelRate: deltaPct(kpis.cancelRate, prevKpis.cancelRate),
      views: deltaPct(kpis.views, prevKpis.views),
      conversionRate: deltaPct(kpis.conversionRate, prevKpis.conversionRate),
    },
    daily,
    topProducts: top.map((t) => ({
      productId: t.product_id,
      title: t.title,
      imageUrl: publicMediaUrl(imageById.get(t.product_id) ?? null, 'thumb'),
      quantity: Number(t.qty),
      revenue: Number(t.revenue),
      views: Number(t.views),
      conversionRate: Number(t.views) > 0 ? Number(t.qty) / Number(t.views) : 0,
    })),
    attention: {
      viewsNoSales: viewsNoSales.map((x) => ({ productId: x.product_id, title: x.title, views: Number(x.views) })),
      lowStock: lowStock.map((x) => ({ productId: x.product_id, title: x.title, available: Number(x.available) })),
      staleQuestions: staleQuestions.map((x) => ({ questionId: x.id, productTitle: x.title, questionText: x.text, waitingHours: Number(x.waiting) })),
    },
    byCondition: (['NEW', 'USED'] as const).map((c) => {
      const row = byCondition.find((x) => x.condition === c);
      return { condition: c, grossSales: Number(row?.gross ?? 0), quantity: Number(row?.qty ?? 0) };
    }),
  };
  if (period.key !== 'today') {
    cache.set(cacheKey, { at: Date.now(), data });
    if (cache.size > 500) cache.delete(cache.keys().next().value!);
  }
  return data;
}

/* ───────────────────────── CSV export (no buyer personal data, ever) ───────────────────────── */

/** Orders of the period as CSV: order ref, date, product, qty, price, discount, commission, net. */
export async function sellerOrdersCsv(actor: Actor, requestedSellerId: string | null, period: DashboardPeriod): Promise<string> {
  requireUser(actor);
  const sellerId = authorizeDashboard(actor, requestedSellerId);
  const rows = (
    await db.execute<{
      number: string; suffix: string; paid_at: string; title: string; qty: string; unit: string; line: string;
      discount: string; platform_discount: string; commission: string;
    }>(sql`
      select o.number::text, so.suffix, (so.paid_at at time zone ${CAIRO})::date::text paid_at,
        oi.title_snapshot title, oi.quantity::text qty, oi.unit_price::text unit, oi.line_total::text line,
        so.discount_total::text discount, so.platform_discount_total::text platform_discount, so.commission_total::text commission
      from order_items oi
      join seller_orders so on so.id = oi.seller_order_id
      join orders o on o.id = so.order_id
      where so.seller_id = ${sellerId} and so.paid_at is not null
        and (so.paid_at at time zone ${CAIRO})::date between ${period.from} and ${period.to}
      order by so.paid_at asc, o.number asc, so.suffix asc, oi.id asc
    `)
  ).rows;

  // Allocate each sub-order's seller-funded discount and commission across its lines pro-rata (piastre-exact;
  // the remainder lands on the sub-order's last line, so the column sums always equal the sub-order totals).
  type Line = { ref: string; date: string; title: string; qty: number; unit: number; line: number };
  const groups = new Map<string, { lines: Line[]; discount: number; commission: number }>();
  for (const x of rows) {
    const ref = `${x.number}-${x.suffix}`;
    const g = groups.get(ref) ?? { lines: [], discount: Number(x.discount) - Number(x.platform_discount), commission: Number(x.commission) };
    g.lines.push({ ref, date: x.paid_at, title: x.title, qty: Number(x.qty), unit: Number(x.unit), line: Number(x.line) });
    groups.set(ref, g);
  }
  const egp = (piastres: number) => (piastres / 100).toFixed(2);
  const cell = (v: string) => `"${v.replace(/"/g, '""')}"`;
  const out = ['"رقم الطلب","التاريخ","المنتج","الكمية","السعر","الخصم","العمولة","الصافي"'];
  for (const g of groups.values()) {
    const total = g.lines.reduce((a, l) => a + l.line, 0);
    let dLeft = g.discount;
    let cLeft = g.commission;
    g.lines.forEach((l, i) => {
      const last = i === g.lines.length - 1;
      const d = last ? dLeft : total > 0 ? Math.round((l.line / total) * g.discount) : 0;
      const c = last ? cLeft : total > 0 ? Math.round((l.line / total) * g.commission) : 0;
      dLeft -= d;
      cLeft -= c;
      out.push([cell(l.ref), cell(l.date), cell(l.title), String(l.qty), egp(l.unit), egp(d), egp(c), egp(l.line - d - c)].join(','));
    });
  }
  return out.join('\r\n') + '\r\n';
}
