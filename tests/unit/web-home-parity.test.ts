import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const page = readFileSync(join(__dirname, '../../src/app/(shop)/page.tsx'), 'utf8');
const latest = readFileSync(join(__dirname, '../../src/app/(shop)/_home/latest.tsx'), 'utf8');

/**
 * PKG-WEB-APPLOOK-01: the home page keeps the Customer App's section order — categories, banners,
 * featured rail, latest grid (catalog_home_screen.dart: chips → deal banner → featured → latest) —
 * with the web-only trust/how-it-works/metrics sections below.
 */
describe('home matches the app order', () => {
  it('orders the shopping sections like the app', () => {
    const i = (s: string) => page.indexOf(s);
    expect(i('<CategoryBrowser')).toBeGreaterThan(-1);
    expect(i('<CategoryBrowser')).toBeLessThan(i('<HomeBanners'));
    expect(i('<HomeBanners')).toBeLessThan(i('<FeaturedProducts'));
    expect(i('<FeaturedProducts')).toBeLessThan(i('<LatestProducts'));
    expect(i('<LatestProducts')).toBeLessThan(i('<UsedTrustedSection'));
  });

  it('the latest grid is newest-first with a see-all to the newest search', () => {
    expect(page).toContain("sort: 'newest'");
    expect(latest).toContain('أحدث المنتجات');
    expect(latest).toContain('/search?sort=newest');
  });

  it('keeps the see-all links the app shows on featured and categories', () => {
    const featured = readFileSync(join(__dirname, '../../src/app/(shop)/_home/featured.tsx'), 'utf8');
    const cats = readFileSync(join(__dirname, '../../src/app/(shop)/_home/categories.tsx'), 'utf8');
    expect(featured).toContain('عرض المزيد');
    expect(cats).toContain('عرض جميع الفئات');
  });
});
