import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { MAP_CSP_PAGES, pageCsp } from '@/proxy';
import { addressSchema } from '@/server/modules/customers/addresses';
import { locationSchema } from '@/server/modules/locations';

/** PKG-LOCATION-01 (web): the map picker wiring and its per-page CSP. Pure checks, no database. */

const picker = readFileSync('src/app/_components/map-address-picker.tsx', 'utf8');
const locationPicker = readFileSync('src/app/_components/location-picker.tsx', 'utf8');
const addressForm = readFileSync('src/app/_components/address-form.tsx', 'utf8');
const checkoutAction = readFileSync('src/app/_actions/checkout.ts', 'utf8');

describe('map picker page CSP — the tile origin only where the map is', () => {
  it('map pages get the OpenFreeMap origin in img-src and connect-src', () => {
    const csp = pageCsp('n', null, true);
    expect(csp).toContain("img-src 'self' data: blob: https://tiles.openfreemap.org");
    expect(csp).toContain("connect-src 'self' https://tiles.openfreemap.org");
  });
  it('every other page keeps the CSP exactly as before', () => {
    const csp = pageCsp('n', null, false);
    expect(csp).toContain("img-src 'self' data: blob:");
    expect(csp).not.toContain('openfreemap');
  });
  it('only the address, checkout and deal pages count as map pages', () => {
    for (const p of ['/account/addresses', '/checkout', '/account/deals/new', '/account/deals/abc']) {
      expect(MAP_CSP_PAGES.test(p), p).toBe(true);
    }
    for (const p of ['/', '/categories', '/account', '/account/orders', '/seller', '/admin']) {
      expect(MAP_CSP_PAGES.test(p), p).toBe(false);
    }
  });
});

describe('map-address-picker — the owner spec on the web', () => {
  it('uses the same OpenFreeMap raster tiles as the app, with attribution, and no key or secret', () => {
    expect(picker).toContain('https://tiles.openfreemap.org/styles/liberty/{z}/{x}/{y}.png');
    expect(picker).toContain('OpenFreeMap © OpenMapTiles © OpenStreetMap contributors');
    expect(picker).not.toMatch(/api[_-]?key|token=/i);
  });
  it('locks the camera to Egypt and blocks confirming a pin outside it', () => {
    expect(picker).toContain('maxBounds');
    expect(picker).toContain('التوصيل داخل مصر بس');
    expect(picker).toMatch(/lat >= 22\.0 && p\.lat <= 31\.8/);
  });
  it('asks for the browser location only from the button (no watch, no auto prompt)', () => {
    expect(picker).toContain('getCurrentPosition');
    expect(picker).not.toContain('watchPosition');
    // geolocation appears only inside the tap handler
    expect(picker.indexOf('getCurrentPosition')).toBeGreaterThan(picker.indexOf('function locateMe'));
  });
  it('reverse-geocodes through our own endpoints (same origin) and never auto-submits', () => {
    expect(picker).toContain("fetch('/api/v1/geo/reverse'");
    expect(picker).toContain('/api/v1/geo/search?q=');
    expect(picker).not.toContain('.submit(');
  });
  it('carries the pin in hidden fields and prefills the written fields by id', () => {
    for (const f of ['lat', 'lng', 'accuracy']) expect(picker).toContain(`${coords(f)}`);
    for (const f of ['governorateId', 'city', 'district', 'street', 'landmark']) expect(picker).toContain(`\${fieldPrefix}${f}`);
  });
});

function coords(f: string) {
  return `\${coordsNamePrefix}${f}`;
}

describe('the picker replaces the old GPS-only flow and sits above both address forms', () => {
  it('LocationPicker embeds the map and keeps no GPS code of its own', () => {
    expect(locationPicker).toContain('<MapAddressPicker fieldPrefix={prefix} coordsNamePrefix={prefix} />');
    expect(locationPicker).not.toContain('geolocation');
    expect(locationPicker).not.toContain('NEXT_PUBLIC_MAP_PROVIDER');
  });
  it('the shared AddressForm (account + checkout) has the button above the fields', () => {
    expect(addressForm).toContain('<MapAddressPicker fieldPrefix="" coordsNamePrefix="" />');
    expect(addressForm.indexOf('MapAddressPicker')).toBeLessThan(addressForm.indexOf('name="governorateId"'));
  });
  it('PKG-ADDRESS-01: the building number is required on the server; floor and apartment are labelled «(لو موجود)»', () => {
    for (const l of ['رقم العقار *', 'الدور (لو موجود)', 'الشقة (لو موجود)']) expect(addressForm).toContain(l);
    expect(addressForm).not.toMatch(/id="building"[^>]*required/);
    expect(addressSchema.safeParse({ recipientName: 'منى السيد', phone: '01012345678', governorateId: 1, city: 'القاهرة', street: 'شارع عباس العقاد' }).success).toBe(false);
    expect(addressSchema.safeParse({ recipientName: 'منى السيد', phone: '01012345678', governorateId: 1, city: 'القاهرة', street: 'شارع عباس العقاد', building: '12' }).success).toBe(true);
    expect(locationSchema.safeParse({ governorateId: 1, city: 'القاهرة', street: 'شارع' }).success).toBe(false);
    expect(locationSchema.safeParse({ governorateId: 1, city: 'القاهرة', street: 'شارع', building: '12' }).success).toBe(true);
  });
  it('the save action carries the pin only when both coordinates are present', () => {
    expect(checkoutAction).toContain('locationFromForm');
    expect(checkoutAction).toContain("str(fd, 'lat') === ''");
  });
});
