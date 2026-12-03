import { desc, eq } from 'drizzle-orm';
import { BadgePercent, Zap } from 'lucide-react';
import { sellerPromoAction } from '@/app/_actions/seller';
import { db } from '@/server/db/client';
import { coupons, flashDeals, products, stores } from '@/server/db/schema';
import { requireSellerActor } from '@/server/web/session';
import { formatDate, formatEGP } from '@/lib/format';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Alert, StatusChip } from '@/ui/feedback';
import { Input, Select } from '@/ui/form';

export const metadata = { title: 'الكوبونات والعروض' };
const INPUT = 'h-11 w-full min-w-0 rounded-xl border border-line px-3 text-sm text-ink focus:border-brand-500 focus:outline-none focus:ring-4 focus:ring-brand-100';
const LBL = 'block space-y-1 text-xs font-bold text-muted';

export default async function SellerPromotionsPage() {
  const actor = await requireSellerActor('/seller/promotions');
  const [store] = await db.select().from(stores).where(eq(stores.sellerId, actor.sellerId!));
  if (!store) return <Alert tone="warning">مفيش متجر مرتبط بحسابك.</Alert>;
  const [myCoupons, myProducts, myDeals] = await Promise.all([
    db.select().from(coupons).where(eq(coupons.storeId, store.id)).orderBy(desc(coupons.createdAt)),
    db.select({ id: products.id, titleAr: products.titleAr }).from(products).where(eq(products.sellerId, actor.sellerId!)).orderBy(desc(products.createdAt)),
    db.select({ id: flashDeals.id, status: flashDeals.status, dealPricePiastres: flashDeals.dealPricePiastres, quantityTotal: flashDeals.quantityTotal, quantitySold: flashDeals.quantitySold, startsAt: flashDeals.startsAt, endsAt: flashDeals.endsAt, decisionNote: flashDeals.decisionNote, productTitle: products.titleAr })
      .from(flashDeals)
      .innerJoin(products, eq(products.id, flashDeals.productId))
      .where(eq(products.sellerId, actor.sellerId!))
      .orderBy(desc(flashDeals.createdAt)),
  ]);
  return (
    <div className="space-y-4">
      <PageHeader title="الكوبونات والعروض" description="اعمل كوبونات خصم لمتجرك (بتتخصم من عائدك) وقدّم منتجاتك لعروض الفلاش — الإدارة بتراجعها وتعتمدها." />
      <section className="card space-y-3 p-4 sm:p-5">
        <h2 className="flex items-center gap-2 text-sm font-extrabold"><BadgePercent className="size-4 text-brand-600" /> كوبون جديد لمتجرك</h2>
        <ActionForm action={sellerPromoAction} className="grid gap-3 md:grid-cols-3">
          <input type="hidden" name="intent" value="createCoupon" />
          <label className={LBL}>كود الكوبون<Input name="code" required minLength={3} maxLength={40} className={INPUT} dir="ltr" placeholder="SAVE10" /></label>
          <label className={LBL}>نوع الخصم<Select name="type"><option value="PERCENT">نسبة مئوية</option><option value="FIXED">مبلغ ثابت</option><option value="FREE_SHIPPING">شحن مجاني</option></Select></label>
          <label className={LBL}>النسبة % (للنوع الأول)<Input name="percent" type="number" min="0.01" max="100" step="0.01" className={INPUT} dir="ltr" /></label>
          <label className={LBL}>المبلغ بالجنيه (للنوع الثاني)<Input name="amount" inputMode="decimal" className={INPUT} dir="ltr" /></label>
          <label className={LBL}>أقصى خصم (اختياري)<Input name="maxDiscount" inputMode="decimal" className={INPUT} dir="ltr" /></label>
          <label className={LBL}>أقل قيمة طلب (اختياري)<Input name="minOrder" inputMode="decimal" className={INPUT} dir="ltr" placeholder="0" /></label>
          <label className={LBL}>يبدأ<Input name="startsAt" type="datetime-local" required className={INPUT} dir="ltr" /></label>
          <label className={LBL}>ينتهي<Input name="endsAt" type="datetime-local" required className={INPUT} dir="ltr" /></label>
          <label className={LBL}>عدد الاستخدامات الكلي (اختياري)<Input name="limitTotal" type="number" min="1" className={INPUT} dir="ltr" /></label>
          <label className={LBL}>عدد مرات العميل الواحد<Input name="limitPerCustomer" type="number" min="1" defaultValue={1} className={INPUT} dir="ltr" /></label>
          <label className={LBL}>حالة المنتج<Select name="condition"><option value="NEW_AND_USED">جديد ومستعمل</option><option value="NEW_ONLY">جديد فقط</option></Select></label>
          <div className="flex flex-col gap-2 self-end">
            <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm"><input type="checkbox" name="firstOrderOnly" value="1" className="size-4 accent-brand-600" /> أول طلب بس</label>
            <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm"><input type="checkbox" name="allowStackWithFlash" value="1" className="size-4 accent-brand-600" /> يتجمّع مع عروض الفلاش</label>
          </div>
          <div className="md:col-span-3"><SubmitButton>إنشاء الكوبون</SubmitButton></div>
        </ActionForm>
      </section>
      <section className="card space-y-3 p-4 sm:p-5">
        <h2 className="flex items-center gap-2 text-sm font-extrabold"><Zap className="size-4 text-brand-600" /> قدّم عرض فلاش</h2>
        <p className="text-xs text-muted">سعر العرض لازم يكون أقل من أقل سعر وصله المنتج في آخر ٣٠ يوم، والعرض بيشتغل بعد اعتماد الإدارة بس.</p>
        <ActionForm action={sellerPromoAction} className="grid gap-3 md:grid-cols-3">
          <input type="hidden" name="intent" value="submitFlash" />
          <label className={LBL}>المنتج<Select name="productId" required>{myProducts.map((p) => <option key={p.id} value={p.id}>{p.titleAr}</option>)}</Select></label>
          <label className={LBL}>سعر العرض بالجنيه<Input name="dealPrice" inputMode="decimal" required className={INPUT} dir="ltr" /></label>
          <label className={LBL}>كمية العرض<Input name="qty" type="number" min="1" required className={INPUT} dir="ltr" /></label>
          <label className={LBL}>يبدأ<Input name="startsAt" type="datetime-local" required className={INPUT} dir="ltr" /></label>
          <label className={LBL}>ينتهي<Input name="endsAt" type="datetime-local" required className={INPUT} dir="ltr" /></label>
          <div className="self-end"><SubmitButton>إرسال للمراجعة</SubmitButton></div>
        </ActionForm>
      </section>
      <section className="card p-4 sm:p-5">
        <h2 className="mb-3 text-sm font-extrabold">كوبونات متجرك ({myCoupons.length})</h2>
        {myCoupons.length === 0 ? <p className="text-sm text-muted">لسه مفيش كوبونات.</p> : (
          <ul className="space-y-2">
            {myCoupons.map((c) => (
              <li key={c.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-line p-3">
                <div className="min-w-0">
                  <p className="font-mono text-sm font-bold" dir="ltr">{c.code}</p>
                  <p className="text-xs text-muted">
                    {c.type === 'PERCENT' ? `خصم ${c.percentBps! / 100}%` : c.type === 'FIXED' ? `خصم ${formatEGP(c.fixedPiastres)}` : 'شحن مجاني'}
                    {c.minOrderPiastres > 0 ? ` — أقل طلب ${formatEGP(c.minOrderPiastres)}` : ''} — من {formatDate(c.startsAt, true)} لـ {formatDate(c.endsAt, true)}
                  </p>
                </div>
                <div className="flex items-center gap-2">
                  <StatusChip status={c.status} />
                  {(c.status === 'ACTIVE' || c.status === 'PAUSED') && (
                    <ActionForm action={sellerPromoAction}>
                      <input type="hidden" name="intent" value={c.status === 'ACTIVE' ? 'pauseCoupon' : 'resumeCoupon'} />
                      <input type="hidden" name="id" value={c.id} />
                      <SubmitButton variant="ghost">{c.status === 'ACTIVE' ? 'إيقاف' : 'تشغيل'}</SubmitButton>
                    </ActionForm>
                  )}
                </div>
              </li>
            ))}
          </ul>
        )}
      </section>
      <section className="card p-4 sm:p-5">
        <h2 className="mb-3 text-sm font-extrabold">عروض الفلاش بتاعتك ({myDeals.length})</h2>
        {myDeals.length === 0 ? <p className="text-sm text-muted">لسه مفيش عروض مقدمة.</p> : (
          <ul className="space-y-2">
            {myDeals.map((d) => (
              <li key={d.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-line p-3">
                <div className="min-w-0">
                  <p className="truncate text-sm font-bold">{d.productTitle}</p>
                  <p className="text-xs text-muted">
                    سعر العرض {formatEGP(d.dealPricePiastres)} — اتباع {d.quantitySold} من {d.quantityTotal} — من {formatDate(d.startsAt, true)} لـ {formatDate(d.endsAt, true)}
                    {d.decisionNote ? ` — ملاحظة الإدارة: ${d.decisionNote}` : ''}
                  </p>
                </div>
                <StatusChip status={d.status} />
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
