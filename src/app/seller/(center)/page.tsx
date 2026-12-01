import Link from '@/ui/link';
import { redirect } from 'next/navigation';
import { AlertTriangle, Boxes, CircleDollarSign, Clock, Landmark, PackageCheck, PackagePlus, RotateCcw, ShoppingBag, Star, Truck, Wallet } from 'lucide-react';
import { RangeFilter } from '@/app/_components/range-filter';
import { SellerStatusGate } from '@/app/_components/seller-gate';
import { rangeFromPreset, sellerDashboard } from '@/server/modules/reports/service';
import { resolvePeriod, sellerDashboard as sellerStatsDashboard, type DashboardPeriod } from '@/server/modules/sellers/dashboard';
import { sellerContextForUser } from '@/server/modules/sellers/service';
import { requireSellerActor, requireUser } from '@/server/web/session';
import { cn } from '@/lib/cn';
import { formatEGP, formatNumber } from '@/lib/format';
import { BarChart, PageHeader, StatCard } from '@/ui/data';

export const metadata = { title: 'لوحة التحكم' };
const pct = (v: number | null) => (v === null ? '—' : `${Math.round(v * 100)}%`);

export default async function SellerDashboard(props: PageProps<'/seller'>) {
  const user = await requireUser('/seller');
  const ctx = await sellerContextForUser(user.id);
  // Layout and page render concurrently: an account with no store is redirected here too (never a null crash).
  if (!ctx) redirect('/seller/register');
  if (ctx.seller.status === 'DRAFT') redirect('/seller/onboarding');
  const sp = await props.searchParams;
  const preset = typeof sp.range === 'string' ? sp.range : '30d';
  if (ctx.seller.status !== 'APPROVED' && ctx.seller.status !== 'RESTRICTED' && ctx.seller.status !== 'SUSPENDED') {
    return (
      <div className="space-y-4">
        <PageHeader title="مرحباً بك في مركز البائع" />
        <SellerStatusGate seller={ctx.seller} />
      </div>
    );
  }
  const d = await sellerDashboard(ctx.seller.id, rangeFromPreset(preset));
  // Balances are shown only to members allowed to see finance (owners, managers, finance role).
  const canSeeFinance = ctx.permissions.has('finance.view');
  // PKG-QA-SELLERSTATS-01: owner-specified store stats (net payable == seller statement, previous-period
  // comparison, views & conversion, attention lists, by-condition split, CSV, avg Q&A response).
  const actor = await requireSellerActor('/seller');
  const period: DashboardPeriod = preset === '365d' ? resolvePeriod('custom', cairoDayLocal(-364), cairoDayLocal(0)) : resolvePeriod(['today', '7d', '30d', '90d'].includes(preset) ? preset : '30d');
  const stats = await sellerStatsDashboard(actor, null, period);
  return (
    <div className="space-y-6">
      <PageHeader title="لوحة التحكم" description="نظرة سريعة على أداء متجرك" actions={<RangeFilter path="/seller" active={preset} />} />
      <SellerStatusGate seller={ctx.seller} />
      <QuickActions finance={canSeeFinance} pending={d.pendingConfirmation} />
      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        <StatCard label="مبيعات اليوم" value={formatEGP(d.todaySales)} icon={<CircleDollarSign className="size-5" />} />
        <StatCard label="الطلبات (الفترة)" value={formatNumber(d.orders)} hint={`متوسط الطلب ${formatEGP(d.aov)}`} icon={<ShoppingBag className="size-5" />} />
        {canSeeFinance && <StatCard label="الرصيد المتاح" value={formatEGP(d.balances.available)} icon={<Wallet className="size-5" />} tone="success" href="/seller/balance" />}
        {canSeeFinance && <StatCard label="الرصيد المعلق" value={formatEGP(d.balances.pending)} hint="لم يُتح بعد: قبل الاستلام أو بانتظار إتاحة الإدارة" icon={<Clock className="size-5" />} tone="warning" href="/seller/balance" />}
      </div>
      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        <StatCard label="بانتظار تأكيدك" value={d.pendingConfirmation} tone={d.pendingConfirmation ? 'danger' : 'neutral'} icon={<AlertTriangle className="size-5" />} href="/seller/orders?tab=new" />
        <StatCard label="قيد التجهيز" value={d.processing} icon={<PackageCheck className="size-5" />} href="/seller/orders?tab=processing" />
        <StatCard label="جاهز للشحن" value={d.ready} icon={<Truck className="size-5" />} href="/seller/orders?tab=ready" />
        <StatCard label="تم الشحن" value={d.shipped} icon={<Truck className="size-5" />} href="/seller/orders?tab=shipped" />
        <StatCard label="مرتجعات مفتوحة" value={d.openReturns} tone={d.openReturns ? 'warning' : 'neutral'} icon={<RotateCcw className="size-5" />} href="/seller/returns" />
      </div>
      <div className="grid gap-4 lg:grid-cols-3">
        <section className="card p-5 lg:col-span-2">
          <h2 className="mb-4 font-bold">المبيعات اليومية</h2>
          <BarChart data={d.daily.map((x) => ({ label: x.day, value: x.gross }))} format={(v) => formatEGP(v)} />
        </section>
        <section className="card space-y-3 p-5 text-sm">
          <h2 className="font-bold">ملخص الفترة</h2>
          <dl className="space-y-2">
            <div className="flex justify-between"><dt className="text-muted">إجمالي المبيعات</dt><dd className="font-semibold">{formatEGP(d.gross)}</dd></div>
            <div className="flex justify-between"><dt className="text-muted">رسوم خدمة اضمن</dt><dd>-{formatEGP(d.commission)}</dd></div>
            <div className="flex justify-between"><dt className="text-muted">المستردات</dt><dd>-{formatEGP(d.refunds)}</dd></div>
            <div className="flex justify-between border-t border-line pt-2"><dt>صافي المبيعات</dt><dd className="font-bold">{formatEGP(d.net)}</dd></div>
          </dl>
          <h3 className="pt-2 font-bold">مؤشرات الأداء</h3>
          <dl className="grid grid-cols-2 gap-2 text-xs">
            <div className="rounded-xl bg-page p-2"><dt className="text-muted">التقييم</dt><dd className="flex items-center gap-1 text-base font-bold"><Star className="size-4 fill-amber-400 text-amber-400" /> {d.rating.toFixed(1)} <span className="text-xs font-normal text-muted">({d.ratingCount})</span></dd></div>
            <div className="rounded-xl bg-page p-2"><dt className="text-muted">الشحن في الموعد</dt><dd className="text-base font-bold">{pct(d.onTimeRate)}</dd></div>
            <div className="rounded-xl bg-page p-2"><dt className="text-muted">نسبة الإلغاء</dt><dd className="text-base font-bold">{pct(d.cancellationRate)}</dd></div>
            <div className="rounded-xl bg-page p-2"><dt className="text-muted">نسبة الإرجاع</dt><dd className="text-base font-bold">{pct(d.returnRate)}</dd></div>
          </dl>
        </section>
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <section className="card p-5">
          <h2 className="mb-3 font-bold">الأكثر مبيعاً</h2>
          {d.topProducts.length ? (
            <ol className="space-y-2 text-sm">{d.topProducts.map((p, i) => <li key={p.name} className="flex justify-between gap-2"><span className="truncate">{i + 1}. {p.name}</span><span className="shrink-0 text-muted">{p.units} قطعة · {formatEGP(p.gross)}</span></li>)}</ol>
          ) : <p className="text-sm text-muted">لا توجد مبيعات في هذه الفترة.</p>}
        </section>
        <section className="card space-y-2 p-5 text-sm">
          <h2 className="mb-1 font-bold">تنبيهات المخزون</h2>
          <p className="flex items-center gap-2"><Boxes className="size-4 text-amber-600" /> {d.lowStock} منتج بمخزون منخفض</p>
          <p className="flex items-center gap-2"><Boxes className="size-4 text-red-700" /> {d.outOfStock} منتج نفدت كميته</p>
          <Link href="/seller/inventory" className="text-brand-700 hover:underline">إدارة المخزون</Link>
          <p className="pt-2 text-xs text-muted">طلبات سحب قيد التنفيذ: {d.withdrawalsOpen} · إجمالي ما تم تحويله: {formatEGP(d.paidOut)}</p>
        </section>
      </div>
      <SellerStatsSection stats={stats} period={period} canSeeFinance={canSeeFinance} />
    </div>
  );
}

function cairoDayLocal(offsetDays: number): string {
  const d = new Date(Date.now() + offsetDays * 86_400_000);
  return d.toLocaleDateString('en-CA', { timeZone: 'Africa/Cairo' });
}

function Delta({ v }: { v: number | null }) {
  if (v === null) return <span className="text-xs text-muted">مفيش مقارنة</span>;
  const up = v >= 0;
  return (
    <span className={cn('text-xs font-bold', up ? 'text-emerald-700' : 'text-red-700')}>
      {up ? '↑' : '↓'} {Math.abs(Math.round(v * 100))}%
    </span>
  );
}

/** PKG-QA-SELLERSTATS-01: owner-specified dashboard sections (read-only; money figures come from the same accounts as the seller statement). */
function SellerStatsSection({ stats, period, canSeeFinance }: { stats: Awaited<ReturnType<typeof sellerStatsDashboard>>; period: DashboardPeriod; canSeeFinance: boolean }) {
  const csvHref = period.key === 'custom' ? `/api/seller/orders-csv?range=custom&from=${period.from}&to=${period.to}` : `/api/seller/orders-csv?range=${period.key}`;
  const response = stats.kpis.avgFirstResponseMinutes;
  return (
    <section className="card space-y-4 p-5" data-testid="seller-stats">
      <div className="flex items-center justify-between gap-3">
        <h2 className="font-bold">نتائج المتجر</h2>
        <a href={csvHref} className="inline-flex items-center gap-1 text-sm font-semibold text-brand-700 underline" download>
          تنزيل الطلبات CSV
        </a>
      </div>
      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        {canSeeFinance && <StatCard label="صافي المستحق" value={formatEGP(stats.kpis.netPayable)} hint="مطابق لكشف حساب البائع" icon={<Wallet className="size-5" />} tone="success" />}
        <StatCard label="إجمالي المبيعات" value={formatEGP(stats.kpis.grossSales)} hint={<Delta v={stats.deltas.grossSales} />} icon={<CircleDollarSign className="size-5" />} />
        <StatCard label="الطلبات" value={formatNumber(stats.kpis.orderCount)} hint={<Delta v={stats.deltas.orderCount} />} icon={<ShoppingBag className="size-5" />} />
        <StatCard label="المشاهدات" value={formatNumber(stats.kpis.views)} hint={<Delta v={stats.deltas.views} />} icon={<PackageCheck className="size-5" />} />
      </div>
      <dl className="grid grid-cols-2 gap-2 text-xs md:grid-cols-4">
        <div className="rounded-xl bg-page p-2"><dt className="text-muted">نسبة التحويل</dt><dd className="text-base font-bold">{(stats.kpis.conversionRate * 100).toFixed(1)}% <Delta v={stats.deltas.conversionRate} /></dd></div>
        <div className="rounded-xl bg-page p-2"><dt className="text-muted">متوسط الطلب</dt><dd className="text-base font-bold">{formatEGP(stats.kpis.avgOrderValue)} <Delta v={stats.deltas.avgOrderValue} /></dd></div>
        <div className="rounded-xl bg-page p-2"><dt className="text-muted">بانتظار الشحن</dt><dd className="text-base font-bold">{formatNumber(stats.kpis.awaitingShipping)}</dd></div>
        <div className="rounded-xl bg-page p-2"><dt className="text-muted">متوسط أول رد على الأسئلة</dt><dd className="text-base font-bold">{response === null ? '—' : response < 60 ? `${response} د` : response < 1440 ? `${Math.round(response / 60)} س` : `${Math.round(response / 1440)} يوم`}</dd></div>
      </dl>
      {stats.byCondition.some((c) => c.quantity > 0) && (
        <div className="flex gap-3 text-sm">
          {stats.byCondition.map((c) => (
            <div key={c.condition} className="flex-1 rounded-xl bg-page p-3">
              <p className="text-xs text-muted">{c.condition === 'NEW' ? 'جديد' : 'مستعمل'}</p>
              <p className="font-bold">{formatEGP(c.grossSales)} · {formatNumber(c.quantity)} قطعة</p>
            </div>
          ))}
        </div>
      )}
      {(stats.attention.viewsNoSales.length > 0 || stats.attention.lowStock.length > 0 || stats.attention.staleQuestions.length > 0) && (
        <div className="space-y-2 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm">
          <h3 className="font-bold text-amber-900">محتاج انتباهك</h3>
          {stats.attention.viewsNoSales.length > 0 && (
            <p>مشاهدات من غير مبيعات: {stats.attention.viewsNoSales.map((x) => `${x.title} (${x.views})`).join('، ')}</p>
          )}
          {stats.attention.lowStock.length > 0 && (
            <p>مخزون قليل: {stats.attention.lowStock.map((x) => `${x.title} (متبقي ${x.available})`).join('، ')}</p>
          )}
          {stats.attention.staleQuestions.length > 0 && (
            <p>
              أسئلة مستنية ردك من أكتر من يوم:{' '}
              <Link href="/seller/questions" className="font-semibold text-brand-700 underline">
                {stats.attention.staleQuestions.length} سؤال — ردّ عليهم
              </Link>
            </p>
          )}
        </div>
      )}
    </section>
  );
}

/** Phones/tablets: the day-to-day seller tasks one tap away (desktop has them in the sidebar). */
function QuickActions({ finance, pending }: { finance: boolean; pending: number }) {
  const items = [
    { href: '/seller/products/new', label: 'إضافة منتج', icon: PackagePlus },
    { href: '/seller/orders', label: 'الطلبات', icon: ShoppingBag, count: pending },
    { href: '/seller/shipping', label: 'الشحن', icon: Truck },
    { href: '/seller/returns', label: 'المرتجعات', icon: RotateCcw },
    ...(finance
      ? [
          { href: '/seller/balance', label: 'الرصيد', icon: Landmark },
          { href: '/seller/withdrawals', label: 'السحوبات', icon: Wallet },
        ]
      : []),
  ];
  return (
    <nav aria-label="إجراءات سريعة" className="grid grid-cols-3 gap-2 sm:grid-cols-6 lg:hidden">
      {items.map((it) => (
        <Link key={it.href} href={it.href} className="relative flex min-h-20 flex-col items-center justify-center gap-1.5 rounded-2xl bg-white p-2 text-center text-xs font-semibold text-brand-950 shadow-[var(--shadow-card)] ring-1 ring-line active:scale-[0.98]">
          <span className="grid size-9 place-items-center rounded-xl bg-brand-950 text-white"><it.icon className="size-4" aria-hidden /></span>
          {it.label}
          {!!it.count && <span className="absolute end-2 top-2 grid min-w-5 place-items-center rounded-full bg-accent-600 px-1.5 text-[11px] font-bold text-white">{it.count}<span className="sr-only"> بانتظار تأكيدك</span></span>}
        </Link>
      ))}
    </nav>
  );
}
