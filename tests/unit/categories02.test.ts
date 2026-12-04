import { describe, expect, it } from 'vitest';
import { CATEGORY_TREE, POLICY_RULES, CATEGORY_ATTRIBUTES } from '@/server/db/seed/reference';
import { expandSynonyms } from '@/server/core/text';

/**
 * PKG-CATEGORIES-02 (owner request 2026-11-30, iMessage): category expansion —
 * 5 new top-level categories (17 total), 26 subs under them, 29 subs under the
 * existing ones; commissions in bps per the spec table; used-item rules;
 * Egyptian-Arabic search synonyms; prohibited-keyword rules for antiquities,
 * gold and medicine.
 */

interface Node {
  slug: string;
  bps?: number;
  used?: 'prohibited';
  descAr?: string;
  children?: Node[];
}

const NEW_TOP: [string, number][] = [
  ['groceries', 600],
  ['tools-diy', 1000],
  ['office-school', 1000],
  ['hobbies-crafts', 1200],
  ['garden', 1200],
];

// The pre-expansion top-level commissions: must stay untouched.
const EXISTING_SNAPSHOT: Record<string, number | undefined> = {
  electronics: 800,
  appliances: undefined,
  fashion: 1500,
  home: 1300,
  beauty: 1200,
  baby: 900,
  toys: 1300,
  sports: undefined,
  automotive: 1200,
  books: 700,
  'pet-supplies': 1400,
  health: undefined,
};

const NEW_SUBS_UNDER_EXISTING = [
  'smart-wearables', 'networking', 'printers-ink', 'storage-devices', 'pc-components', 'smart-home', 'mobile-accessories',
  'ac-fans', 'water-heaters', 'water-filters', 'personal-care-appliances',
  'bags', 'luggage', 'jewelry-accessories', 'eyewear', 'innerwear-sleepwear',
  'bedding-bath', 'lighting', 'storage-organization', 'cleaning-tools', 'carpets-rugs',
  'makeup', 'haircare', 'mens-grooming', 'personal-care',
  'maternity', 'swimming', 'spare-parts', 'oils-fluids',
];

function walk(nodes: Node[], parent?: Node, out: { node: Node; parent?: Node }[] = []) {
  for (const n of nodes) {
    out.push({ node: n, parent });
    if (n.children) walk(n.children, n, out);
  }
  return out;
}

describe('PKG-CATEGORIES-02 taxonomy', () => {
  const flat = walk(CATEGORY_TREE as Node[]);

  it('has exactly 17 top-level categories with the 5 new ones and their bps', () => {
    expect(CATEGORY_TREE.length).toBe(17);
    for (const [slug, bps] of NEW_TOP) {
      const node = CATEGORY_TREE.find((c) => c.slug === slug);
      expect(node, slug).toBeDefined();
      expect(node!.bps, slug).toBe(bps);
    }
  });

  it('keeps every pre-expansion top-level category untouched', () => {
    for (const [slug, bps] of Object.entries(EXISTING_SNAPSHOT)) {
      const node = CATEGORY_TREE.find((c) => c.slug === slug);
      expect(node, slug).toBeDefined();
      expect(node!.bps, `${slug} commission changed`).toBe(bps);
      expect(node!.used, `${slug} used-policy changed`).toBeUndefined();
    }
  });

  it('has unique slugs across the whole tree', () => {
    const slugs = flat.map((f) => f.node.slug);
    expect(new Set(slugs).size).toBe(slugs.length);
  });

  it('adds 26 subs under the new top-level and 29 under the existing ones', () => {
    const underNew = NEW_TOP.flatMap(([slug]) => (CATEGORY_TREE.find((c) => c.slug === slug)!.children ?? []).filter((ch) => !ch.slug.endsWith('-other')));
    expect(underNew.length).toBe(26);
    for (const slug of NEW_SUBS_UNDER_EXISTING) {
      const hit = flat.find((f) => f.node.slug === slug);
      expect(hit, slug).toBeDefined();
      expect(NEW_TOP.map(([s]) => s)).not.toContain(hit!.parent?.slug);
    }
    expect(NEW_SUBS_UNDER_EXISTING.length).toBe(29);
  });

  it('gives every top-level category an «أخرى في …» bucket that inherits commission and used-policy (addendum)', () => {
    for (const c of CATEGORY_TREE) {
      const other = (c.children ?? []).find((ch) => ch.slug === `${c.slug}-other`);
      expect(other, `${c.slug}-other`).toBeDefined();
      expect(other!.ar, `${c.slug}-other name`).toBe(`أخرى في ${c.ar}`);
      expect(other!.bps, `${c.slug}-other must inherit`).toBeUndefined();
      expect(other!.used, `${c.slug}-other must inherit`).toBeUndefined();
    }
  });

  it('marks used-prohibited categories exactly as the spec table says', () => {
    const prohibited = new Set(flat.filter((f) => f.node.used === 'prohibited').map((f) => f.node.slug));
    const expected = [
      'groceries', 'beverages', 'rice-pasta-legumes', 'canned-sauces', 'snacks-sweets', 'breakfast-dairy', 'detergents-paper',
      'paints', 'school-supplies', 'art-supplies', 'party-occasions',
      'personal-care-appliances', 'innerwear-sleepwear', 'bedding-bath',
      'makeup', 'haircare', 'mens-grooming', 'personal-care', 'maternity', 'swimming', 'oils-fluids',
    ];
    expect([...prohibited].sort()).toEqual(expected.sort());
  });

  it('carries the antiquities warning on collectibles', () => {
    const collectibles = flat.find((f) => f.node.slug === 'collectibles')!.node;
    expect(collectibles.descAr).toMatch(/أثر/);
  });

  it('gives grocery subs the required expiry_date and net_weight attributes', () => {
    const grocerySubs = ['beverages', 'rice-pasta-legumes', 'canned-sauces', 'snacks-sweets', 'breakfast-dairy', 'detergents-paper'];
    for (const slug of grocerySubs) {
      const rows = CATEGORY_ATTRIBUTES.filter(([s]) => s === slug);
      const keys = rows.map(([, k]) => k);
      expect(keys, slug).toContain('expiry_date');
      expect(keys, slug).toContain('net_weight');
      for (const [, key, required] of rows) {
        if (key === 'expiry_date' || key === 'net_weight') expect(required, `${slug}.${key}`).toBe(true);
      }
    }
  });

  it('gives spare-parts the car compatibility attributes', () => {
    const keys = CATEGORY_ATTRIBUTES.filter(([s]) => s === 'spare-parts').map(([, k]) => k);
    for (const k of ['car_make', 'model', 'car_year_from', 'car_year_to']) expect(keys).toContain(k);
  });
});

describe('PKG-CATEGORIES-02 policy keywords', () => {
  const rules = POLICY_RULES.map(([kind, pattern, , scope]) => ({ kind, pattern, scope: scope ?? 'ALL' }));

  it('flags antiquities, gold and medicine terms for review on every listing', () => {
    for (const pattern of ['أثر', 'فرعوني أصلي', 'قطعة أثرية']) {
      expect(rules.some((r) => r.kind === 'REVIEW_KEYWORD' && r.pattern.includes(pattern) && r.scope === 'ALL'), pattern).toBe(true);
    }
    for (const pattern of ['دهب', 'ذهب', 'عيار']) {
      expect(rules.some((r) => r.kind === 'REVIEW_KEYWORD' && r.pattern.includes(pattern) && r.scope === 'ALL'), pattern).toBe(true);
    }
    for (const pattern of ['أدوية', 'مكمل']) {
      expect(rules.some((r) => r.kind === 'REVIEW_KEYWORD' && r.pattern.includes(pattern) && r.scope === 'ALL'), pattern).toBe(true);
    }
  });

  it('flags used-only ink and filter-cartridge terms', () => {
    expect(rules.some((r) => r.scope === 'USED_ONLY' && /حبر|تونر/.test(r.pattern))).toBe(true);
    expect(rules.some((r) => r.scope === 'USED_ONLY' && /شمعة فلتر|شمعات/.test(r.pattern))).toBe(true);
  });
});

describe('PKG-CATEGORIES-02 Egyptian-Arabic search synonyms', () => {
  it.each([
    ['تكييف', 'مكيف'],
    ['سخان', 'هيتر'],
    ['شنطه', 'حقيبه'],
    ['عده', 'عدد'],
    ['شنيور', 'دريل'],
    ['نضاره', 'نظارة'],
    ['كشكول', 'دفتر'],
    ['طرحه', 'ايشارب'],
  ])('%s expands to %s', (term, alt) => {
    expect(expandSynonyms(term)).toContain(alt);
    expect(expandSynonyms(alt)).toContain(term);
  });

  it('مكنسه maps to مكنسه كهربا', () => {
    expect(expandSynonyms('مكنسه').join(' ')).toContain('مكنسه كهربا');
  });
});

// ---------------------------------------------------------------------------
// PKG-CATEGORIES-02 addendum (owner iMessage 2026-11-30): coverage dictionary.
// These tests ARE the CI gate the spec asks for: they fail the build when a
// keyword maps to a missing slug or a subcategory drops below 5 words.
// ---------------------------------------------------------------------------
import { CATEGORY_COVERAGE, matchCategoryByKeyword, coverageEntry } from '@/server/modules/catalog/coverage-keywords';

function allSubSlugs(): { slug: string; descAr?: string }[] {
  const out: { slug: string; descAr?: string }[] = [];
  for (const top of CATEGORY_TREE as Node[]) for (const ch of top.children ?? []) out.push(ch);
  return out;
}

describe('PKG-CATEGORIES-02 addendum coverage dictionary', () => {
  it('covers every non-«أخرى» subcategory with at least 5 keywords each', () => {
    const covered = new Map(CATEGORY_COVERAGE.map((e) => [e.slug, e]));
    for (const sub of allSubSlugs()) {
      if (sub.slug.endsWith('-other')) continue; // buckets inherit the parent; excluded from the ≥5 rule by the spec
      const entry = covered.get(sub.slug);
      expect(entry, `missing coverage for ${sub.slug}`).toBeTruthy();
      expect(entry!.keywords.length, `${sub.slug} has ${entry!.keywords.length} keywords (<5)`).toBeGreaterThanOrEqual(5);
    }
    expect(CATEGORY_COVERAGE.length).toBeGreaterThanOrEqual(100);
  });

  it('maps every keyword to a slug that exists in the category tree', () => {
    const slugs = new Set(allSubSlugs().map((s) => s.slug));
    for (const e of CATEGORY_COVERAGE) {
      expect(slugs.has(e.slug), `coverage entry for unknown slug ${e.slug}`).toBe(true);
      for (const kw of e.keywords) expect(kw.trim().length, `empty keyword on ${e.slug}`).toBeGreaterThan(1);
    }
  });

  it('has no keyword assigned to two different categories', () => {
    const seen = new Map<string, string>();
    for (const e of CATEGORY_COVERAGE) {
      for (const kw of e.keywords) {
        const n = matchNorm(kw);
        const prev = seen.get(n);
        expect(prev, `«${kw}» on both ${prev} and ${e.slug}`).toBeUndefined();
        seen.set(n, e.slug);
      }
    }
  });

  it('maps the mandatory everyday words to the categories the spec names', () => {
    const mandatory: [string, string][] = [
      ['صابون', 'personal-care'], ['صابونة', 'personal-care'], ['شاور جل', 'personal-care'],
      ['صابون غسيل', 'detergents-paper'], ['مسحوق', 'detergents-paper'], ['بودرة غسيل', 'detergents-paper'],
      ['شامبو', 'haircare'], ['معجون أسنان', 'personal-care'], ['فرشة أسنان', 'personal-care'],
      ['كوباية', 'kitchen'], ['طبق', 'kitchen'], ['حلة', 'kitchen'], ['طاسة', 'kitchen'],
      ['ملاية', 'bedding-bath'], ['مخدة', 'bedding-bath'],
      ['لمبة', 'electrical-supplies'], ['نجفة', 'lighting'],
      ['شاحن', 'mobile-accessories'], ['جراب', 'mobile-accessories'],
      ['كشكول', 'school-supplies'], ['مروحة', 'ac-fans'], ['تكييف', 'ac-fans'],
      ['بطارية عربية', 'spare-parts'], ['عود', 'musical-instruments'], ['فانوس', 'party-occasions'],
      ['ساعة حيطة', 'home-decor'], ['سجادة صلاة', 'carpets-rugs'], ['مصحف', 'arabic-books'],
    ];
    for (const [word, slug] of mandatory) expect(matchCategoryByKeyword(word), word).toBe(slug);
  });

  it('matches inside a longer query, longest phrase first, and stays undefined on no match', () => {
    expect(matchCategoryByKeyword('شاحن ايفون اصلي')).toBe('mobile-accessories');
    expect(matchCategoryByKeyword('عايز سجادة صلاة')).toBe('carpets-rugs');
    expect(matchCategoryByKeyword('XYZ123')).toBeUndefined();
    expect(matchCategoryByKeyword('')).toBeUndefined();
    // normalization: teh marbuta / alef forms
    expect(matchCategoryByKeyword('صابونه')).toBe('personal-care');
    expect(matchCategoryByKeyword('إيفون')).toBe('mobile-phones');
  });

  it('keeps an Arabic description for every covered subcategory, and the tree seeds it', () => {
    for (const e of CATEGORY_COVERAGE) expect(e.descAr.length, e.slug).toBeGreaterThan(5);
    const tree = new Map(allSubSlugs().map((s) => [s.slug, s]));
    for (const e of CATEGORY_COVERAGE) {
      if (e.slug === 'collectibles') continue; // keeps its longer antiquities warning
      expect(tree.get(e.slug)?.descAr, e.slug).toBe(e.descAr);
    }
    expect(coverageEntry('kitchen')?.descAr).toContain('حلل');
    expect(coverageEntry('nope')).toBeUndefined();
  });
});

// Same normalization the search path uses (avoid a second implementation drifting).
import { normalizeSearch as matchNorm } from '@/server/core/text';
