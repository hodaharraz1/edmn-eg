import { TicketPercent, Timer } from 'lucide-react';
import Link from '@/ui/link';
import { formatEGP } from '@/lib/format';
import { publicActiveCoupons, type CouponRow } from '@/server/modules/promo/coupons';
import { liveFlashDeals } from '@/server/modules/promo/flash';
import { db } from '@/server/db/client';
import { mediaUrl } from '@/ui/commerce';
import { SafeImg } from '@/ui/safe-img';
import { Countdown, CopyCode } from './promo-client';

/* PKG-PROMO-01: home promo sections. Both render NOTHING when there is no real live data —
 * a coupons row or a flash section with fake content is worse than none. */

function couponValueAr(c: CouponRow): string {
  if (c.type === 'PERCENT') {
    const pct = (c.percentBps ?? 0) / 100;
    return `خصم ${pct}%${c.maxDiscountPiastres ? ` (بحد أقصى ${formatEGP(c.maxDiscountPiastres)})` : ''}`;
  }
  if (c.type === 'FIXED') return `خصم ${formatEGP(c.fixedPiastres ?? 0)}`;
  return 'شحن مجاني';
}

/** «كوبونات» — public, currently-usable platform coupons. Hidden when the list is empty. */
export async function HomeCoupons() {
  const coupons = await publicActiveCoupons(db);
  if (!coupons.length) return null;
  return (
    <section aria-label="كوبونات الخصم">
      <div className="mb-4 flex items-center gap-2">
        <TicketPercent className="size-5 text-brand-600" aria-hidden />
        <h2 className="text-lg font-bold text-brand-950">كوبونات</h2>
      </div>
      <ul className="flex gap-3 overflow-x-auto pb-1">
        {coupons.map((c) => (
          <li key={c.id} className="min-w-56 rounded-2xl border border-dashed border-brand-300 bg-brand-50 p-4">
            <div className="mb-1 flex items-center justify-between gap-2">
              <span className="font-mono text-base font-bold tracking-wide text-brand-950" dir="ltr">{c.code}</span>
              <CopyCode code={c.code} />
            </div>
            <p className="text-sm font-semibold text-emerald-700">{couponValueAr(c)}</p>
            {c.minOrderPiastres > 0 && <p className="mt-0.5 text-xs text-muted">للطلبات من {formatEGP(c.minOrderPiastres)}</p>}
            <p className="mt-1 text-xs text-muted">حتى {c.endsAt.toLocaleDateString('ar-EG')}</p>
          </li>
        ))}
      </ul>
    </section>
  );
}

/** «عروض اليوم» — live flash deals with a countdown and the «اتباع X من Y» bar. Hidden when empty. */
export async function HomeFlashDeals() {
  const deals = await liveFlashDeals(db);
  if (!deals.length) return null;
  return (
    <section aria-label="عروض اليوم">
      <div className="mb-4 flex items-center gap-2">
        <Timer className="size-5 text-red-600" aria-hidden />
        <h2 className="text-lg font-bold text-brand-950">عروض اليوم</h2>
      </div>
      <ul className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
        {deals.map((d) => {
          const pct = Math.min(100, Math.round((d.quantitySold / d.quantityTotal) * 100));
          return (
            <li key={d.id} className="card overflow-hidden">
              <Link href={`/product/${d.slug}`} className="block">
                <div className="relative aspect-square bg-surface">
                  <SafeImg src={mediaUrl(d.imageKey, 'md')} alt={d.titleAr} className="aspect-square w-full object-cover" />
                </div>
                <div className="space-y-1.5 p-3">
                  <p className="line-clamp-1 text-sm font-semibold text-brand-950">{d.titleAr}</p>
                  <p className="flex items-baseline gap-2">
                    <span className="text-base font-bold text-red-600">{formatEGP(d.dealPricePiastres)}</span>
                    <span className="text-xs text-muted line-through">{formatEGP(d.price)}</span>
                  </p>
                  <div className="h-1.5 overflow-hidden rounded-full bg-red-100" role="progressbar" aria-valuenow={d.quantitySold} aria-valuemax={d.quantityTotal} aria-label={`اتباع ${d.quantitySold} من ${d.quantityTotal}`}>
                    <div className="h-full rounded-full bg-red-500" style={{ width: `${pct}%` }} />
                  </div>
                  <p className="text-xs text-muted">اتباع {d.quantitySold} من {d.quantityTotal}</p>
                  <Countdown endsAt={d.endsAt.toISOString()} />
                </div>
              </Link>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
