import { desc, eq } from 'drizzle-orm';
import { promoAction } from '@/app/_actions/admin';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { db } from '@/server/db/client';
import { coupons, flashDeals, products, stores } from '@/server/db/schema';
import { couponUsageReport } from '@/server/modules/promo/coupons';
import { formatEGP, formatDate } from '@/lib/format';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Alert, Badge, StatusChip } from '@/ui/feedback';
import { Checkbox, Field, Input, Select } from '@/ui/form';
import { cn } from '@/lib/cn';

export const metadata = { title: 'الكوبونات والعروض' };

function couponValueAr(c: typeof coupons.$inferSelect): string {
  if (c.type === 'PERCENT') return `${(c.percentBps ?? 0) / 100}%${c.maxDiscountPiastres ? ` (أقصى ${formatEGP(c.maxDiscountPiastres)})` : ''}`;
  if (c.type === 'FIXED') return formatEGP(c.fixedPiastres ?? 0);
  return 'شحن مجاني';
}

/** PKG-PROMO-01: platform coupons (maker/checker) + seller coupons oversight + flash deal review. */
export default async function Promotions(props: PageProps<'/admin/promotions'>) {
  const { allowed, actor } = await adminWith('promo.manage');
  if (!allowed) return <Forbidden />;
  const tab = String((await props.searchParams).tab ?? 'coupons');

  const allCoupons = await db.select().from(coupons).orderBy(desc(coupons.createdAt)).limit(50);
  const reports = new Map<string, Awaited<ReturnType<typeof couponUsageReport>>>();
  for (const c of allCoupons.slice(0, 20)) reports.set(c.id, await couponUsageReport(db, c.id));

  const pendingFlash = await db
    .select({ deal: flashDeals, productTitle: products.titleAr })
    .from(flashDeals)
    .innerJoin(products, eq(products.id, flashDeals.productId))
    .where(eq(flashDeals.status, 'PENDING_APPROVAL'))
    .orderBy(flashDeals.createdAt)
    .limit(50);
  const liveFlash = await db
    .select({ deal: flashDeals, productTitle: products.titleAr })
    .from(flashDeals)
    .innerJoin(products, eq(products.id, flashDeals.productId))
    .where(eq(flashDeals.status, 'ACTIVE'))
    .orderBy(flashDeals.endsAt)
    .limit(50);
  const allStores = await db.select({ id: stores.id, name: stores.name }).from(stores).limit(200);

  return (
    <div className="space-y-4">
      <PageHeader title="الكوبونات والعروض" description="كوبونات أضمن بتُنشأ بموظف وتُعتمد بموظف آخر، ولها حد أقصى للميزانية. البائع يعمل كوبونات متجره بنفسه والخصم عليه. عروض الفلاش يقدّمها البائع وتُراجع هنا." />
      <nav className="flex flex-wrap gap-2">
        {(['coupons', 'flash'] as const).map((t) => (
          <a key={t} href={`/admin/promotions?tab=${t}`} className={cn('rounded-full border px-3 py-1 text-sm', t === tab ? 'border-brand-600 bg-brand-50 text-brand-800' : 'border-line')}>
            {t === 'coupons' ? 'الكوبونات' : 'عروض الفلاش'}
          </a>
        ))}
      </nav>

      {tab === 'coupons' && (
        <>
          <section className="card p-4">
            <h2 className="mb-2 font-bold">الكوبونات (أحدث 50)</h2>
            <ul className="divide-y divide-line text-sm">
              {allCoupons.map((c) => {
                const r = reports.get(c.id);
                const mine = c.createdBy === actor.userId;
                return (
                  <li key={c.id} className="space-y-2 py-3">
                    <div className="flex flex-wrap items-center gap-2">
                      <b className="ltr font-mono">{c.code}</b>
                      <StatusChip status={c.status} />
                      <Badge tone={c.funder === 'PLATFORM' ? 'info' : 'neutral'}>{c.funder === 'PLATFORM' ? 'أضمن' : 'بائع'}</Badge>
                      <span className="font-semibold text-emerald-700">{couponValueAr(c)}</span>
                      <span className="text-muted">{c.scope}{c.minOrderPiastres ? ` · أقل طلب ${formatEGP(c.minOrderPiastres)}` : ''}</span>
                      <span className="text-muted">{formatDate(c.startsAt, true)} ← {formatDate(c.endsAt, true)}</span>
                    </div>
                    <div className="flex flex-wrap items-center gap-3 text-xs text-muted">
                      <span>استخدام: {r ? `${r.applied.count} مفعّل (+${r.reserved.count} محجوز)` : '—'}</span>
                      <span>التكلفة: {r ? formatEGP(r.applied.discountPiastres + r.reserved.discountPiastres) : '—'}{c.budgetCapPiastres ? ` من ميزانية ${formatEGP(c.budgetCapPiastres)}` : ''}</span>
                      <span>الحدود: {c.usageLimitTotal ?? '∞'} إجمالي · {c.usageLimitPerCustomer} لكل عميل{c.firstOrderOnly ? ' · أول طلب' : ''}</span>
                    </div>
                    <div className="flex flex-wrap gap-2">
                      {c.status === 'PENDING_APPROVAL' && !mine && (
                        <>
                          <ActionForm action={promoAction}><input type="hidden" name="op" value="approveCoupon" /><input type="hidden" name="couponId" value={c.id} /><SubmitButton size="sm">اعتماد (موظف ثانٍ)</SubmitButton></ActionForm>
                          <ActionForm action={promoAction} className="flex gap-1"><input type="hidden" name="op" value="rejectCoupon" /><input type="hidden" name="couponId" value={c.id} /><Input name="note" placeholder="سبب الرفض" className="w-40" /><SubmitButton size="sm" variant="outline">رفض</SubmitButton></ActionForm>
                        </>
                      )}
                      {c.status === 'PENDING_APPROVAL' && mine && <Badge tone="warning">بانتظار موظف آخر (أنت منشئه)</Badge>}
                      {c.status === 'ACTIVE' && <ActionForm action={promoAction}><input type="hidden" name="op" value="pauseCoupon" /><input type="hidden" name="couponId" value={c.id} /><SubmitButton size="sm" variant="outline">إيقاف مؤقت</SubmitButton></ActionForm>}
                      {c.status === 'PAUSED' && <ActionForm action={promoAction}><input type="hidden" name="op" value="resumeCoupon" /><input type="hidden" name="couponId" value={c.id} /><SubmitButton size="sm" variant="outline">استئناف</SubmitButton></ActionForm>}
                    </div>
                  </li>
                );
              })}
              {!allCoupons.length && <li className="py-4 text-center text-muted">مفيش كوبونات لسه</li>}
            </ul>
          </section>

          <ActionForm action={promoAction} className="card grid gap-3 p-5">
            <input type="hidden" name="op" value="createCoupon" />
            <h2 className="font-bold">كوبون أضمن جديد (يُعتمد بموظف آخر)</h2>
            <Alert tone="info">الكوبون الممول من أضمن مصروف تسويق على المنصة: البائع بياخد مستحقه كامل على السعر الأصلي. حدد ميزانية قصوى.</Alert>
            <div className="grid gap-3 md:grid-cols-3">
              <Field label="الكود" required><Input name="code" required minLength={3} maxLength={40} className="ltr font-mono" placeholder="WELCOME10" /></Field>
              <Field label="النوع" required><Select name="type"><option value="PERCENT">نسبة مئوية</option><option value="FIXED">مبلغ ثابت</option><option value="FREE_SHIPPING">شحن مجاني</option></Select></Field>
              <Field label="النسبة % (للنسبة)"><Input name="percent" type="number" step="0.01" min="0.01" max="100" className="ltr" /></Field>
              <Field label="المبلغ ج.م (للثابت)"><Input name="fixedEgp" type="number" step="0.01" min="0.01" className="ltr" /></Field>
              <Field label="أقصى خصم ج.م (للنسبة)"><Input name="maxDiscountEgp" type="number" step="0.01" min="0.01" className="ltr" /></Field>
              <Field label="أقل قيمة طلب ج.م"><Input name="minOrderEgp" type="number" step="0.01" min="0" className="ltr" /></Field>
              <Field label="يبدأ" required><Input name="startsAt" type="datetime-local" required className="ltr" /></Field>
              <Field label="ينتهي" required><Input name="endsAt" type="datetime-local" required className="ltr" /></Field>
              <Field label="الحد الكلي للاستخدام"><Input name="usageLimitTotal" type="number" min="1" className="ltr" placeholder="بلا حد" /></Field>
              <Field label="حد الاستخدام لكل عميل"><Input name="usageLimitPerCustomer" type="number" min="1" defaultValue="1" className="ltr" /></Field>
              <Field label="الميزانية القصوى ج.م" required><Input name="budgetEgp" type="number" step="0.01" min="1" required className="ltr" /></Field>
              <Field label="النطاق" required><Select name="scope"><option value="PLATFORM">كل المنصة</option><option value="CATEGORIES">أقسام معينة</option><option value="STORE">متجر معين</option><option value="PRODUCTS">منتجات معينة</option></Select></Field>
              <Field label="المتجر (لنطاق متجر)"><Select name="storeId"><option value="">—</option>{allStores.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}</Select></Field>
              <Field label="الأقسام (لنطاق أقسام)"><Input name="categoryIds" className="ltr" placeholder="uuid مفصولة بمسافات" /></Field>
              <Field label="المنتجات (لنطاق منتجات)"><Input name="productIds" className="ltr" placeholder="uuid مفصولة بمسافات" /></Field>
              <Field label="الحالة"><Select name="condition"><option value="NEW_AND_USED">جديد ومستعمل</option><option value="NEW_ONLY">جديد فقط</option></Select></Field>
            </div>
            <div className="flex flex-wrap gap-4">
              <Checkbox name="firstOrderOnly" label="أول طلب فقط" />
              <Checkbox name="allowStackWithFlash" label="يجوز مع منتج في عرض فلاش" />
            </div>
            <SubmitButton>تسجيل الكوبون (بانتظار الاعتماد)</SubmitButton>
          </ActionForm>
        </>
      )}

      {tab === 'flash' && (
        <>
          <section className="card p-4">
            <h2 className="mb-2 font-bold">عروض بانتظار المراجعة ({pendingFlash.length})</h2>
            <ul className="divide-y divide-line text-sm">
              {pendingFlash.map(({ deal: d, productTitle }) => (
                <li key={d.id} className="space-y-2 py-3">
                  <div className="flex flex-wrap items-center gap-2">
                    <b>{productTitle}</b>
                    <span className="font-semibold text-red-600">{formatEGP(d.dealPricePiastres)}</span>
                    <span className="text-muted">أقل سعر 30 يوم: {formatEGP(d.baselineMinPricePiastres)}</span>
                    <span className="text-muted">الكمية: {d.quantityTotal}</span>
                    <span className="text-muted">{formatDate(d.startsAt, true)} ← {formatDate(d.endsAt, true)}</span>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    <ActionForm action={promoAction}><input type="hidden" name="op" value="approveFlash" /><input type="hidden" name="dealId" value={d.id} /><SubmitButton size="sm">موافقة</SubmitButton></ActionForm>
                    <ActionForm action={promoAction} className="flex gap-1"><input type="hidden" name="op" value="rejectFlash" /><input type="hidden" name="dealId" value={d.id} /><Input name="note" placeholder="سبب الرفض" className="w-40" /><SubmitButton size="sm" variant="outline">رفض</SubmitButton></ActionForm>
                  </div>
                </li>
              ))}
              {!pendingFlash.length && <li className="py-4 text-center text-muted">مفيش عروض منتظرة</li>}
            </ul>
          </section>
          <section className="card p-4">
            <h2 className="mb-2 font-bold">عروض شغالة ({liveFlash.length})</h2>
            <ul className="divide-y divide-line text-sm">
              {liveFlash.map(({ deal: d, productTitle }) => (
                <li key={d.id} className="flex flex-wrap items-center gap-2 py-2">
                  <b>{productTitle}</b>
                  <span className="font-semibold text-red-600">{formatEGP(d.dealPricePiastres)}</span>
                  <span className="text-muted">اتباع {d.quantitySold} من {d.quantityTotal}</span>
                  <span className="text-muted">حتى {formatDate(d.endsAt, true)}</span>
                </li>
              ))}
              {!liveFlash.length && <li className="py-4 text-center text-muted">مفيش عروض شغالة دلوقتي</li>}
            </ul>
          </section>
        </>
      )}
    </div>
  );
}
