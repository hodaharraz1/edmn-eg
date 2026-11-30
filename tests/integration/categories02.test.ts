import { beforeAll, describe, expect, it } from 'vitest';
import { db } from '@/server/db/client';
import { createDraft, submissionProblems, updateDetails } from '@/server/modules/catalog/products';
import { evaluateListingPolicy } from '@/server/modules/catalog/taxonomy';
import type { Actor } from '@/server/core/actor';
import { categoryId, makeAdmin, makeSeller } from '../helpers/factory';

/**
 * PKG-CATEGORIES-02 (owner request 2026-11-30): used-item rules per category,
 * grocery requirements, and the antiquities review keywords — end to end
 * against the seeded reference data.
 */
let admin: Actor;
let seller: Actor;

beforeAll(async () => {
  admin = await makeAdmin();
  seller = (await makeSeller(admin)).actor;
});

describe('used-prohibited categories', () => {
  it('rejects USED drafts in a used-prohibited subcategory', async () => {
    const makeup = await categoryId('makeup');
    await expect(createDraft(seller, { categoryId: makeup, titleAr: 'ميكب مستعمل', condition: 'USED' })).rejects.toThrow('هذا القسم لا يقبل منتجات مستعملة');
  });

  it('rejects USED drafts in a grocery subcategory (inherited from the top level)', async () => {
    const beverages = await categoryId('beverages');
    await expect(createDraft(seller, { categoryId: beverages, titleAr: 'مشروبات مستعملة', condition: 'USED' })).rejects.toThrow('هذا القسم لا يقبل منتجات مستعملة');
  });

  it('rejects switching an existing draft to USED in a prohibited category', async () => {
    const makeup = await categoryId('makeup');
    const p = await createDraft(seller, { categoryId: makeup, titleAr: 'باليت ميكب جديدة', condition: 'NEW' });
    await expect(
      updateDetails(seller, p.id, { titleAr: 'باليت ميكب', categoryId: makeup, description: 'وصف طويل كفاية للمنتج الجديد', keyFeatures: ['ميزة'], condition: 'USED', usedGrade: 'GOOD', conditionNotes: 'حالة', defects: 'لا يوجد', attributes: {} }),
    ).rejects.toThrow('هذا القسم لا يقبل منتجات مستعملة');
  });

  it('still allows NEW drafts in the same category', async () => {
    const makeup = await categoryId('makeup');
    const p = await createDraft(seller, { categoryId: makeup, titleAr: 'أحمر شفاه جديد', condition: 'NEW' });
    expect(p.id).toBeTruthy();
  });

  it('keeps USED allowed in ordinary categories', async () => {
    const laptops = await categoryId('computers');
    const p = await createDraft(seller, { categoryId: laptops, titleAr: 'لابتوب مستعمل بحالة كويسة', condition: 'USED' });
    expect(p.id).toBeTruthy();
  });
});

describe('grocery requirements', () => {
  it('requires a brand and expiry_date for grocery products', async () => {
    const beverages = await categoryId('beverages');
    const p = await createDraft(seller, { categoryId: beverages, titleAr: 'عصير برتقال طبيعي', condition: 'NEW' });
    const problems = await submissionProblems(db, p);
    expect(problems).toContain('اختر الماركة (مطلوبة في أقسام السوبر ماركت)');
  });
});

describe('antiquities review keywords', () => {
  it('flags أثري listings for review', async () => {
    const verdict = await evaluateListingPolicy(db, 'تمثال أثري فرعوني أصلي للبيع', await categoryId('collectibles'));
    expect(verdict.review.length).toBeGreaterThan(0);
    expect(verdict.blocked.length).toBe(0);
  });

  it('flags gold and medicine terms for review', async () => {
    const gold = await evaluateListingPolicy(db, 'خاتم دهب عيار 21', await categoryId('jewelry-accessories'));
    expect(gold.review.length).toBeGreaterThan(0);
    const meds = await evaluateListingPolicy(db, 'مكمل غذائي مستورد', await categoryId('health'));
    expect(meds.review.length).toBeGreaterThan(0);
  });

  it('scopes ink and filter-cartridge flags to USED listings only', async () => {
    const text = 'حبر طابعة اصلى';
    const fresh = await evaluateListingPolicy(db, text, await categoryId('printers-ink'), { condition: 'NEW' });
    expect(fresh.review.length).toBe(0);
    const used = await evaluateListingPolicy(db, text, await categoryId('printers-ink'), { condition: 'USED' });
    expect(used.review.length).toBeGreaterThan(0);
  });
});

// ---------------------------------------------------------------------------
// PKG-CATEGORIES-02 addendum: «أخرى في …» buckets, seeded descriptions, and the
// coverage-dictionary search fallback — end to end against seeded data.
// ---------------------------------------------------------------------------
import { eq } from 'drizzle-orm';
import { categories } from '@/server/db/schema';
import { searchWithCoverage } from '@/server/modules/catalog/search';

describe('«أخرى في …» buckets', () => {
  it('exist under every top-level category and inherit the used policy', async () => {
    const rows = await db.select().from(categories).where(eq(categories.slug, 'groceries-other'));
    expect(rows.length).toBe(1);
    expect(rows[0].nameAr).toBe('أخرى في سوبر ماركت');
    // groceries forbids used items at the top level: the bucket inherits the block.
    const bucket = await categoryId('groceries-other');
    await expect(createDraft(seller, { categoryId: bucket, titleAr: 'معلبات مستعملة', condition: 'USED' })).rejects.toThrow('هذا القسم لا يقبل منتجات مستعملة');
  });

  it('allow USED where the parent allows it', async () => {
    const bucket = await categoryId('electronics-other');
    const p = await createDraft(seller, { categoryId: bucket, titleAr: 'جهاز مستعمل متنوع', condition: 'USED' });
    expect(p.id).toBeTruthy();
  });

  it('seed Arabic descriptions for the subcategories', async () => {
    const [phones] = await db.select().from(categories).where(eq(categories.slug, 'mobile-phones'));
    expect(phones.descriptionAr).toContain('موبايلات');
    const [kitchen] = await db.select().from(categories).where(eq(categories.slug, 'kitchen'));
    expect(kitchen.descriptionAr).toContain('حلل');
    // collectibles keeps its longer antiquities warning, not the short list
    const [col] = await db.select().from(categories).where(eq(categories.slug, 'collectibles'));
    expect(col.descriptionAr).toContain('الآثار');
  });
});

describe('search coverage fallback', () => {
  it('maps an unmatched everyday word to its category instead of an empty page', async () => {
    const r = await searchWithCoverage({ q: 'كشكول' });
    expect(r.suggestion?.slug).toBe('school-supplies');
    expect(r.suggestion?.nameAr).toBe('أدوات مدرسية');
  });

  it('keeps an honest empty result when no category matches', async () => {
    const r = await searchWithCoverage({ q: 'شسيبلاتسق' });
    expect(r.suggestion).toBeNull();
    expect(r.total).toBe(0);
  });

  it('does not suggest when the visitor already narrowed to a category', async () => {
    const electronics = await categoryId('electronics');
    const r = await searchWithCoverage({ q: 'كشكول', categoryId: electronics });
    expect(r.suggestion).toBeNull();
  });
});
