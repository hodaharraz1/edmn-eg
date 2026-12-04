import { asc, desc, eq, isNull, sql } from 'drizzle-orm';
import { categoryAction, categoryAttributeAction } from '@/app/_actions/admin';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { db } from '@/server/db/client';
import { attributes, categories, categoryAttributes, commissionRules, products } from '@/server/db/schema';
import { bpsToPercentString } from '@/server/core/money';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Badge } from '@/ui/feedback';
import { Checkbox, Field, Input, Select } from '@/ui/form';
import Link from '@/ui/link';
import { label } from '@/lib/i18n/labels';

export const metadata = { title: 'التصنيفات' };

export default async function CategoriesAdmin(props: PageProps<'/admin/categories'>) {
  const { allowed } = await adminWith('catalog.manage');
  if (!allowed) return <Forbidden />;
  const sp = await props.searchParams;
  const all = await db.select().from(categories).orderBy(asc(categories.depth), asc(categories.sortOrder));
  const rules = await db.select().from(commissionRules).where(eq(commissionRules.isEnabled, true)).orderBy(desc(commissionRules.effectiveFrom));
  const [defRule] = await db.select().from(commissionRules).where(isNull(commissionRules.categoryId)).orderBy(desc(commissionRules.effectiveFrom)).limit(1);
  const editing = all.find((c) => c.id === sp.edit);
  const ordered: typeof all = [];
  const add = (parent: string | null) => all.filter((c) => c.parentId === parent).forEach((c) => { ordered.push(c); add(c.id); });
  add(null);
  const attrs = await db.select().from(attributes).orderBy(asc(attributes.nameAr));
  // PKG-CATEGORIES-02 addendum: placements in «أخرى في …» buckets. Each row means the catalog is missing a
  // real subcategory for those products — review and add it, then sellers recategorize.
  const otherBuckets = await db
    .select({ id: categories.id, nameAr: categories.nameAr, slug: categories.slug, count: sql<number>`count(*)::int` })
    .from(products)
    .innerJoin(categories, eq(categories.id, products.categoryId))
    .where(sql`${categories.slug} like '%-other'`)
    .groupBy(categories.id, categories.nameAr, categories.slug)
    .orderBy(desc(sql`count(*)`));
  const otherSamples = otherBuckets.length
    ? await db.execute(sql`
        select c.slug as slug, p.title_ar as title from (
          select category_id, title_ar, row_number() over (partition by category_id order by created_at desc) as rn from products
        ) p join categories c on c.id = p.category_id
        where c.slug like '%-other' and p.rn <= 5`)
    : { rows: [] as { slug: string; title: string }[] };
  const linked = editing ? await db.select({ ca: categoryAttributes, a: attributes }).from(categoryAttributes).innerJoin(attributes, eq(attributes.id, categoryAttributes.attributeId)).where(eq(categoryAttributes.categoryId, editing.id)) : [];
  return (
    <div className="grid grid-cols-1 gap-5 lg:grid-cols-[minmax(0,1fr)_380px]">
      <div>
        <PageHeader title="التصنيفات" description={`التغيير هنا لا يحتاج نشر كود. العمولة القديمة الافتراضية (أرشيف — لا تُستخدم في التسعير): ${defRule ? bpsToPercentString(defRule.percentBps) : '—'}%. الرسوم الفعلية من إصدار التسعير المنشور (المالية ← التسعير).`} />
        <div className="card mb-4 p-4" data-testid="other-buckets-report">
          <p className="mb-1 font-bold">منتجات مصنّفة تحت «أخرى في …»</p>
          <p className="mb-3 text-sm text-muted">منتجات لم تجد تصنيفاً مناسباً. راجع عناوينها — لو تكرر نوع منتج معيّن، أضف له قسماً حقيقياً.</p>
          {otherBuckets.length === 0 ? (
            <p className="text-sm text-muted">لا توجد منتجات تحت أقسام «أخرى» حالياً.</p>
          ) : (
            <div className="space-y-2">
              {otherBuckets.map((b) => (
                <div key={b.id} className="rounded-lg border border-line p-3 text-sm">
                  <p className="font-semibold">
                    {b.nameAr} <Badge tone="warning">{b.count} منتج</Badge>
                  </p>
                  <p className="mt-1 text-xs text-muted">
                    {(otherSamples.rows as { slug: string; title: string }[]).filter((r) => r.slug === b.slug).map((r) => r.title).join(' · ')}
                  </p>
                </div>
              ))}
            </div>
          )}
        </div>
        <div className="card divide-y divide-line">
          {ordered.map((c) => {
            const rule = rules.find((r) => r.categoryId === c.id);
            return (
              <div key={c.id} className="flex flex-wrap items-center justify-between gap-2 px-4 py-2 text-sm" style={{ paddingInlineStart: 16 + c.depth * 24 }}>
                <span className="flex items-center gap-2">
                  <Link href={`/admin/categories?edit=${c.id}`} className="font-medium hover:text-brand-700">{c.nameAr}</Link>
                  <span className="text-xs text-muted ltr">/{c.slug}</span>
                  {!c.isActive && <Badge>غير نشط</Badge>}
                  {c.isRestricted && <Badge tone="warning">مراجعة خاصة</Badge>}
                  {c.isProhibited && <Badge tone="danger">محظور</Badge>}
                </span>
                <span className="text-xs text-muted">{rule ? `عمولة قديمة (أرشيف) ${bpsToPercentString(rule.percentBps)}%` : 'العمولة القديمة الموروثة (أرشيف)'}</span>
              </div>
            );
          })}
        </div>
      </div>
      <aside className="space-y-4">
        <ActionForm action={categoryAction} className="card space-y-3 p-4" encType="multipart/form-data" key={editing?.id ?? 'new'}>
          <h2 className="font-bold">{editing ? `تعديل: ${editing.nameAr}` : 'تصنيف جديد'}</h2>
          {editing && <input type="hidden" name="id" value={editing.id} />}
          <Field label="التصنيف الأب" htmlFor="parentId"><Select id="parentId" name="parentId" defaultValue={editing?.parentId ?? ''}><option value="">— رئيسي —</option>{ordered.filter((c) => c.id !== editing?.id).map((c) => <option key={c.id} value={c.id}>{'— '.repeat(c.depth)}{c.nameAr}</option>)}</Select></Field>
          <div className="grid grid-cols-2 gap-2">
            <Field label="الاسم (عربي)" htmlFor="nameAr" required><Input id="nameAr" name="nameAr" defaultValue={editing?.nameAr} required /></Field>
            <Field label="الاسم (إنجليزي)" htmlFor="nameEn" required><Input id="nameEn" name="nameEn" defaultValue={editing?.nameEn} required dir="ltr" /></Field>
            <Field label="الرابط (slug)" htmlFor="slug"><Input id="slug" name="slug" defaultValue={editing?.slug} dir="ltr" /></Field>
            <Field label="الترتيب" htmlFor="sortOrder"><Input id="sortOrder" name="sortOrder" type="number" defaultValue={editing?.sortOrder ?? 0} /></Field>
            <Field label="أيقونة (lucide)" htmlFor="icon"><Input id="icon" name="icon" defaultValue={editing?.icon ?? ''} dir="ltr" /></Field>
          </div>
          <Field label="وصف" htmlFor="descriptionAr"><Input id="descriptionAr" name="descriptionAr" defaultValue={editing?.descriptionAr ?? ''} /></Field>
          <Field label="عنوان SEO" htmlFor="seoTitle"><Input id="seoTitle" name="seoTitle" defaultValue={editing?.seoTitle ?? ''} /></Field>
          <Field label="وصف SEO" htmlFor="seoDescription"><Input id="seoDescription" name="seoDescription" defaultValue={editing?.seoDescription ?? ''} /></Field>
          <input type="file" name="image" accept="image/*" className="text-xs" aria-label="صورة التصنيف" />
          <Checkbox name="isActive" defaultChecked={editing?.isActive ?? true} label="نشط" />
          <Checkbox name="isRestricted" defaultChecked={editing?.isRestricted} label="مقيّد (مراجعة معززة لكل منتج)" />
          <Checkbox name="isProhibited" defaultChecked={editing?.isProhibited} label="محظور (لا يقبل منتجات)" />
          <SubmitButton>حفظ</SubmitButton>
          {editing && <Link href="/admin/categories" className="ms-3 text-sm text-muted">إلغاء</Link>}
        </ActionForm>
        {editing && (
          <section className="card space-y-3 p-4 text-sm">
            <h2 className="font-bold">سمات التصنيف (تُورّث للتصنيفات الفرعية)</h2>
            {linked.map(({ ca, a }) => (
              <ActionForm key={a.id} action={categoryAttributeAction} className="flex items-center justify-between rounded-lg border border-line p-2">
                <input type="hidden" name="categoryId" value={editing.id} /><input type="hidden" name="attributeId" value={a.id} /><input type="hidden" name="op" value="remove" />
                <span>{a.nameAr} {ca.isRequired && <Badge tone="warning">إلزامي</Badge>} {ca.isFilterable && <Badge>فلتر</Badge>} {ca.isVariantAxis && <Badge tone="brand">خيار</Badge>}</span>
                <SubmitButton size="sm" variant="ghost">إزالة</SubmitButton>
              </ActionForm>
            ))}
            <ActionForm action={categoryAttributeAction} className="space-y-2">
              <input type="hidden" name="categoryId" value={editing.id} />
              <Select name="attributeId" aria-label="السمة">{attrs.map((a) => <option key={a.id} value={a.id}>{a.nameAr} ({label('attributeType', a.type)})</option>)}</Select>
              <div className="flex flex-wrap gap-3"><Checkbox name="isRequired" label="إلزامي" /><Checkbox name="isFilterable" label="قابل للفلترة" /><Checkbox name="isVariantAxis" label="يكوّن خيارات" /></div>
              <SubmitButton size="sm" variant="outline">ربط السمة</SubmitButton>
            </ActionForm>
          </section>
        )}
      </aside>
    </div>
  );
}
