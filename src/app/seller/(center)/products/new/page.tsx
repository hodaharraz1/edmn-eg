import { redirect } from 'next/navigation';
import { createProductAction } from '@/app/_actions/seller';
import { SellerStatusGate } from '@/app/_components/seller-gate';
import { db } from '@/server/db/client';
import { categoryTree } from '@/server/modules/catalog/taxonomy';
import { sellerContextForUser } from '@/server/modules/sellers/service';
import { requireUser } from '@/server/web/session';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Stepper } from '@/ui/commerce';
import { PageHeader } from '@/ui/data';
import { PRODUCT_STEPS } from '@/app/_components/product-steps';
import { Field, Input } from '@/ui/form';
import { CategoryConditionFields, type CategorySuggestionEntry } from '@/app/_components/category-condition-fields';
import { CATEGORY_COVERAGE } from '@/server/modules/catalog/coverage-keywords';
import { normalizeSearch } from '@/server/core/text';

export const metadata = { title: 'إضافة منتج' };


export default async function NewProductPage() {
  const user = await requireUser('/seller');
  const ctx = await sellerContextForUser(user.id);
  if (!ctx) redirect('/seller/register');
  const tree = await categoryTree(db, { activeOnly: true });
  type N = (typeof tree)[number];
  const flat: { id: string; slug: string; label: string; restricted: boolean; usedProhibited: boolean }[] = [];
  const walk = (nodes: N[], prefix: string, parentUsedProhibited: boolean) => {
    for (const n of nodes) {
      if (n.isProhibited) continue;
      const usedProhibited = parentUsedProhibited || n.usedPolicy === 'PROHIBITED';
      flat.push({ id: n.id, slug: n.slug, label: prefix + n.nameAr, restricted: n.isRestricted, usedProhibited });
      walk(n.children as N[], `${prefix}${n.nameAr} › `, usedProhibited);
    }
  };
  walk(tree, '', false);
  // PKG-CATEGORIES-02 addendum item 4: category suggestion while the seller types the product name.
  const bySlug = new Map(flat.map((f) => [f.slug, f]));
  const suggestions: CategorySuggestionEntry[] = [];
  for (const e of CATEGORY_COVERAGE) {
    const c = bySlug.get(e.slug);
    if (!c) continue;
    for (const kw of e.keywords) {
      const n = normalizeSearch(kw);
      if (n) suggestions.push({ kw: n, id: c.id, label: c.label });
    }
  }
  suggestions.sort((a, b) => b.kw.length - a.kw.length);
  if (ctx.seller.status !== 'APPROVED') {
    return (
      <div className="space-y-4">
        <PageHeader title="إضافة منتج" />
        <SellerStatusGate seller={ctx.seller} />
      </div>
    );
  }
  return (
    <div className="mx-auto max-w-3xl space-y-4">
      <PageHeader title="إضافة منتج جديد" description="لن يظهر المنتج للعملاء قبل مراجعته والموافقة عليه من فريق اضمن." />
      <Stepper steps={PRODUCT_STEPS} current={1} />
      <ActionForm action={createProductAction} className="card space-y-4 p-5">
        <CategoryConditionFields categories={flat} suggestions={suggestions} />
        <Field label="اسم المنتج" htmlFor="titleAr" required hint="مثال: سامسونج جالاكسي A55 5G - 128 جيجا"><Input id="titleAr" name="titleAr" required minLength={5} maxLength={200} /></Field>
        <SubmitButton>متابعة</SubmitButton>
      </ActionForm>
    </div>
  );
}
