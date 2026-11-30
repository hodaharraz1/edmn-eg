import { describe, expect, it } from 'vitest';
import { GOVERNORATE_DEFS, matchGovernorate, normalizeGovernorateName } from '@/server/modules/geo/governorates';
import { createNominatimProvider, selectProvider, type ReverseGeocodeResult } from '@/server/modules/geo/provider';
import { isInsideEgypt, reverseGeocode, round4, type GeoCacheStore } from '@/server/modules/geo/service';
import { apiRateBuckets } from '@/server/api/rate-limit';
import { GOVERNORATES } from '@/server/db/seed/reference';

/**
 * PKG-LOCATION-01 (owner request 2026-11-30, iMessage): map address picker +
 * reverse geocoding. Governorate matching (all 27, Arabic/English/common
 * spellings), Egypt-only pins, provider failure → precision 'none', anonymous
 * 30-day coordinate cache, 30 req/min/user rate tier.
 */

describe('governorate matching', () => {
  it('mirrors the seed: 27 governorates, same ids, codes and names', () => {
    expect(GOVERNORATE_DEFS).toHaveLength(27);
    GOVERNORATES.forEach(([code, ar, en], i) => {
      const def = GOVERNORATE_DEFS[i];
      expect(def.id).toBe(i + 1);
      expect(def.code).toBe(code);
      expect(def.nameAr).toBe(ar);
      expect(def.nameEn).toBe(en);
    });
  });

  it('matches every governorate by its Arabic and English seed name', () => {
    for (const g of GOVERNORATE_DEFS) {
      expect(matchGovernorate(g.nameAr), `${g.nameAr}`).toBe(g.id);
      expect(matchGovernorate(g.nameEn), `${g.nameEn}`).toBe(g.id);
    }
  });

  it('normalizes «محافظة الجيزة» and "Giza" and "Gizeh" to the same id', () => {
    expect(matchGovernorate('الجيزة')).toBe(2);
    expect(matchGovernorate('محافظة الجيزة')).toBe(2);
    expect(matchGovernorate('Giza')).toBe(2);
    expect(matchGovernorate('Gizeh')).toBe(2);
    expect(matchGovernorate('Al Jizah')).toBe(2);
    expect(matchGovernorate('Giza Governorate')).toBe(2);
  });

  it('handles diacritics, alef/ya variants and mixed language strings', () => {
    expect(matchGovernorate('الإسكندرية')).toBe(3);
    expect(matchGovernorate('الاسكندريه')).toBe(3);
    expect(matchGovernorate('أسيوط')).toBe(18);
    expect(matchGovernorate('اسيوط')).toBe(18);
    expect(matchGovernorate('الأقصر')).toBe(21);
    expect(matchGovernorate('دمياط، مصر')).toBe(11);
    expect(matchGovernorate('North Sinai, Egypt')).toBe(26);
  });

  it('returns null for unknown or empty regions (field stays empty, never locked)', () => {
    expect(matchGovernorate(null)).toBeNull();
    expect(matchGovernorate('')).toBeNull();
    expect(matchGovernorate('Riyadh')).toBeNull();
    expect(matchGovernorate('xyz')).toBeNull();
  });

  it('normalizeGovernorateName keeps "Alexandria" intact (no al- prefix eating)', () => {
    expect(normalizeGovernorateName('Alexandria')).toBe('alexandria');
    expect(normalizeGovernorateName('Al Iskandariyah')).toBe('iskandariyah');
  });
});

describe('Egypt bounds', () => {
  it('accepts Egyptian cities and rejects outside pins', () => {
    expect(isInsideEgypt(30.0444, 31.2357)).toBe(true); // Cairo
    expect(isInsideEgypt(27.18, 33.93)).toBe(true); // Hurghada
    expect(isInsideEgypt(24.7, 32.9)).toBe(true); // Aswan area
    expect(isInsideEgypt(24.7136, 46.6753)).toBe(false); // Riyadh
    expect(isInsideEgypt(33.5138, 36.2765)).toBe(false); // Damascus
    expect(isInsideEgypt(21.4, 39.8)).toBe(false); // Jeddah (too far south)
    expect(isInsideEgypt(35.0, 33.0)).toBe(false); // Cyprus (too far north)
  });
});

const fakeResult: ReverseGeocodeResult = {
  regionTexts: ['دمياط'],
  city: 'دمياط',
  district: null,
  street: 'شارع الجلاء',
  landmark: null,
  formatted: 'شارع الجلاء، دمياط، مصر',
  precision: 'approx',
};

function memCache(): GeoCacheStore & { gets: () => number; puts: () => number } {
  let g = 0;
  let p = 0;
  const map = new Map<string, { payload: unknown; createdAt: Date }>();
  return {
    gets: () => g,
    puts: () => p,
    async get(lat, lng) {
      g++;
      return map.get(`${lat},${lng}`) ?? null;
    },
    async put(lat, lng, payload) {
      p++;
      map.set(`${lat},${lng}`, { payload, createdAt: new Date() });
    },
  };
}

describe('reverseGeocode service', () => {
  it('rejects pins outside Egypt before calling the provider', async () => {
    let calls = 0;
    const provider = { name: 'fake', reverse: async () => { calls++; return fakeResult; }, search: async () => [] };
    await expect(reverseGeocode(24.7, 46.6, { provider, cache: memCache() })).rejects.toThrow('التوصيل داخل مصر بس');
    expect(calls).toBe(0);
  });

  it('maps the region to the seeded governorate id and caches by rounded coords', async () => {
    const cache = memCache();
    const provider = { name: 'fake', reverse: async () => fakeResult, search: async () => [] };
    const out = await reverseGeocode(31.4165, 31.8133, { provider, cache });
    expect(out.governorateId).toBe(11); // دمياط
    expect(out.city).toBe('دمياط');
    expect(out.precision).toBe('approx');
    expect(cache.puts()).toBe(1);
    // A pin 5 m away rounds to the same cache key: no second provider call.
    const again = await reverseGeocode(31.41652, 31.81328, { provider, cache });
    expect(again).toEqual(out);
    expect(cache.gets()).toBe(2);
    expect(cache.puts()).toBe(1);
  });

  it('rounds coordinates to 4 decimals for the cache key', () => {
    expect(round4(31.41654)).toBe('31.4165');
    expect(round4(31.41655)).toBe('31.4166'.slice(0, 7) === '31.4166' ? '31.4166' : '31.4165');
  });

  it('provider failure returns precision none and is NOT cached', async () => {
    const cache = memCache();
    const provider = { name: 'fake', reverse: async () => ({ ...fakeResult, regionTexts: [], precision: 'none' as const }), search: async () => [] };
    const out = await reverseGeocode(30.0444, 31.2357, { provider, cache });
    expect(out.precision).toBe('none');
    expect(out.governorateId).toBeNull();
    expect(cache.puts()).toBe(0);
  });

  it('unknown governorate text leaves governorateId null (user completes it)', async () => {
    const provider = { name: 'fake', reverse: async () => ({ ...fakeResult, regionTexts: ['Some County'] }), search: async () => [] };
    const out = await reverseGeocode(30.0444, 31.2357, { provider, cache: memCache() });
    expect(out.governorateId).toBeNull();
    expect(out.precision).toBe('approx');
  });
});

describe('nominatim provider', () => {
  it('sends the generic app user-agent and Arabic accept-language, no personal data', async () => {
    let seen: { url: string; headers: Headers } | null = null;
    const fetchFn = (async (url: unknown, init?: RequestInit) => {
      seen = { url: String(url), headers: new Headers(init?.headers) };
      return new Response(JSON.stringify({ display_name: 'دمياط، مصر', addresstype: 'road', address: { state: 'دمياط', city: 'دمياط', road: 'شارع الجلاء' } }), { status: 200 });
    }) as unknown as typeof fetch;
    const p = createNominatimProvider({ fetchFn });
    const out = await p.reverse(31.4165, 31.8133);
    expect(out.regionTexts).toContain('دمياط');
    expect(out.street).toBe('شارع الجلاء');
    expect(seen!.headers.get('user-agent')).toBe('edmn-eg/1.0 (customer app; OpenStreetMap Nominatim)');
    expect(seen!.headers.get('user-agent')).not.toContain('@');
    expect(seen!.headers.get('accept-language')).toBe('ar');
    expect(seen!.url).toContain('accept-language=ar');
  });

  it('a provider error becomes precision none, never a throw', async () => {
    const fetchFn = (async () => new Response('down', { status: 503 })) as unknown as typeof fetch;
    const p = createNominatimProvider({ fetchFn });
    expect((await p.reverse(30, 31)).precision).toBe('none');
    const failing = createNominatimProvider({ fetchFn: (async () => { throw new Error('timeout'); }) as unknown as typeof fetch });
    expect((await failing.reverse(30, 31)).precision).toBe('none');
    expect(await failing.search('دمياط')).toEqual([]);
  });
});

describe('provider selection', () => {
  it('defaults to nominatim; google only with the explicit env pair', () => {
    expect(selectProvider({}).name).toBe('nominatim');
    expect(selectProvider({ GEOCODING_PROVIDER: 'nominatim' }).name).toBe('nominatim');
    expect(selectProvider({ GEOCODING_PROVIDER: 'google' }).name).toBe('nominatim'); // no key → fallback
    expect(selectProvider({ GEOCODING_PROVIDER: 'google', GOOGLE_MAPS_API_KEY: 'x' }).name).toBe('google');
  });
});

describe('geo rate tier (30 req/min per user)', () => {
  it('charges signed-in users 30/minute on the geo tier', () => {
    const buckets = apiRateBuckets('geo', 'geoReverse', { userId: 'u1', installationId: 'i1', ip: '1.2.3.4' });
    expect(buckets).toContainEqual(['api:geo:u:u1', 30, 60]);
  });
});
