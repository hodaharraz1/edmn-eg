import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const nav = readFileSync(join(__dirname, '../../src/app/_components/bottom-nav.tsx'), 'utf8');
const siteNav = readFileSync(join(__dirname, '../../src/app/_components/site-nav.tsx'), 'utf8');
const layout = readFileSync(join(__dirname, '../../src/app/(shop)/layout.tsx'), 'utf8');
const walletPage = readFileSync(join(__dirname, '../../src/app/(shop)/account/wallet/page.tsx'), 'utf8');

/**
 * PKG-WEB-APPLOOK-01: the mobile bottom bar mirrors the Customer App's floating nav; the same
 * tabs become a top list on desktop. Statics live in the components, checked here.
 */
describe('web nav matches the app', () => {
  it('mobile bottom bar carries the app five tabs in the app order', () => {
    for (const label of ['الرئيسية', 'الأقسام', 'المحفظة', 'السلة', 'طلباتي']) expect(nav).toContain(label);
    expect(nav.indexOf('الرئيسية')).toBeLessThan(nav.indexOf('الأقسام'));
    expect(nav.indexOf('الأقسام')).toBeLessThan(nav.indexOf('المحفظة'));
    expect(nav.indexOf('المحفظة')).toBeLessThan(nav.indexOf('السلة'));
    expect(nav.indexOf('السلة')).toBeLessThan(nav.indexOf('طلباتي'));
  });

  it('is mobile-only (hidden from lg up) and floats as the app frosted pill', () => {
    expect(nav).toContain('lg:hidden');
    expect(nav).toContain('rounded-full');
    expect(nav).toContain('backdrop-blur');
    expect(nav).toContain('h-16'); // app barHeight 64
  });

  it('marks the active tab as a Cobalt circle with a lime icon and badges the cart count', () => {
    expect(nav).toContain('bg-brand-600');
    expect(nav).toContain('text-lime');
    expect(nav).toContain('bg-red-600'); // app badge = brandRed
    expect(nav).toContain('cartCount');
  });

  it('hides on scroll down and returns on scroll up at the app speed (250 ms)', () => {
    expect(nav).toContain('window.addEventListener(\'scroll\'');
    expect(nav).toContain('setHidden(true)');
    expect(nav).toContain('duration-[250ms]');
  });

  it('is wired to the header cart count and its tabs become a desktop top list', () => {
    expect(layout).toContain('cartCount={hs.cartCount}');
    expect(siteNav).toContain("item('/account/wallet', 'المحفظة'");
    expect(siteNav).toContain("item('/account/orders', 'طلباتي'");
  });

  it('the wallet tab has a real page (read-only balance + activity, no money action)', () => {
    expect(walletPage).toContain('walletView');
    expect(walletPage).toContain('walletActivity');
    expect(walletPage).not.toContain('requestAccountPayout');
    expect(walletPage).not.toContain('addTopup');
  });
});
