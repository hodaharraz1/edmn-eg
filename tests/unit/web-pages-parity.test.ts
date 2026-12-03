import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const addToCart = readFileSync(join(__dirname, '../../src/app/_components/add-to-cart.tsx'), 'utf8');
const checkout = readFileSync(join(__dirname, '../../src/app/(shop)/checkout/page.tsx'), 'utf8');
const categories = readFileSync(join(__dirname, '../../src/app/(shop)/categories/page.tsx'), 'utf8');
const cart = readFileSync(join(__dirname, '../../src/app/(shop)/cart/page.tsx'), 'utf8');
const listing = readFileSync(join(__dirname, '../../src/app/_components/listing.tsx'), 'utf8');

/** PKG-WEB-APPLOOK-01: page-level parity with the Customer App (spec rows 4-10). */
describe('product page buttons match the app', () => {
  it('«ضيف للسلة» is the secondary button and «اشتري دلوقتي» the lime primary, in the app order', () => {
    expect(addToCart.lastIndexOf('ضيف للسلة')).toBeLessThan(addToCart.lastIndexOf('اشتري دلوقتي'));
    const add = addToCart.slice(0, addToCart.lastIndexOf('اشتري دلوقتي'));
    expect(add).toContain('variant="secondary"');
    const buy = addToCart.slice(addToCart.lastIndexOf('اشتري دلوقتي') - 400);
    expect(buy).toContain('bg-lime');
    expect(buy).toContain('text-on-lime');
  });
});

describe('checkout keeps the app three steps', () => {
  it('التوصيل ← الدفع ← تأكيد, three columns', () => {
    expect(checkout).toContain("const steps = ['التوصيل', 'الدفع', 'تأكيد'];");
    expect(checkout).toContain('grid-cols-3');
    expect(checkout).not.toContain("'العنوان', 'التوصيل', 'الدفع', 'المراجعة'");
  });
});

describe('categories page matches the app image grid', () => {
  it('parent cards carry the bundled photo or icon tile, description under the name', () => {
    expect(categories).toContain('categoryImageSrc(c.slug)');
    expect(categories).toContain('c.descriptionAr');
  });
  it('subcategories are image cards too, not text chips', () => {
    expect(categories).toContain('categoryImageSrc(ch.slug)');
    expect(categories).not.toContain('rounded-full bg-page px-3 py-1');
  });
});

describe('empty states use the app texts', () => {
  it('cart empty matches the app wording and action', () => {
    expect(cart).toContain('السلة فاضية');
    expect(cart).toContain('ضيف منتجات من الأقسام وارجع هنا.');
    expect(cart).toContain('تصفح المنتجات');
  });
  it('listing empty matches the app no-products wording', () => {
    expect(listing).toContain('مفيش منتجات هنا');
    expect(listing).toContain('جرّب كلمة تانية أو قسم تاني.');
  });
});
