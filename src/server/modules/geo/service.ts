/**
 * PKG-LOCATION-01: reverse geocoding + place search for address entry.
 *
 * - Delivery is Egypt-only: coordinates outside Egypt's bounding box are
 *   rejected before any provider call («التوصيل داخل مصر بس»).
 * - Results cache by coordinates rounded to 4 decimals (~11 m) for 30 days —
 *   anonymous shared rows in geo_reverse_cache (no user id, no request data).
 * - A provider outage returns precision 'none' and is NOT cached, so a later
 *   retry can succeed and the client just keeps manual entry.
 * - Whatever the provider cannot tell stays null: the client leaves those
 *   fields empty for the user, nothing is locked.
 */
import { and, eq, gt } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { geoReverseCache } from '@/server/db/schema';
import { validation } from '@/server/core/errors';
import { matchGovernorate } from './governorates';
import { selectProvider, type GeocodingProvider, type GeoPrecision } from './provider';

export const EGYPT_BOUNDS = { minLat: 22.0, maxLat: 31.8, minLng: 24.6, maxLng: 37.0 } as const;
export const CACHE_TTL_MS = 30 * 24 * 60 * 60 * 1000;

export function isInsideEgypt(lat: number, lng: number): boolean {
  return lat >= EGYPT_BOUNDS.minLat && lat <= EGYPT_BOUNDS.maxLat && lng >= EGYPT_BOUNDS.minLng && lng <= EGYPT_BOUNDS.maxLng;
}

export interface ReverseGeocodeResponse {
  governorateId: number | null;
  city: string | null;
  district: string | null;
  street: string | null;
  landmark: string | null;
  formatted: string | null;
  precision: GeoPrecision;
}

export const round4 = (n: number): string => n.toFixed(4);

interface CacheRow {
  payload: unknown;
  createdAt: Date;
}

export interface GeoCacheStore {
  get(lat: string, lng: string): Promise<CacheRow | null>;
  put(lat: string, lng: string, payload: ReverseGeocodeResponse): Promise<void>;
}

const dbCache: GeoCacheStore = {
  async get(lat, lng) {
    const [row] = await db
      .select({ payload: geoReverseCache.payload, createdAt: geoReverseCache.createdAt })
      .from(geoReverseCache)
      .where(and(eq(geoReverseCache.lat, lat), eq(geoReverseCache.lng, lng), gt(geoReverseCache.createdAt, new Date(Date.now() - CACHE_TTL_MS))));
    return row ?? null;
  },
  async put(lat, lng, payload) {
    await db
      .insert(geoReverseCache)
      .values({ lat, lng, payload })
      .onConflictDoUpdate({ target: [geoReverseCache.lat, geoReverseCache.lng], set: { payload, createdAt: new Date() } });
  },
};

export interface GeoDeps {
  provider?: GeocodingProvider;
  cache?: GeoCacheStore;
}

export async function reverseGeocode(lat: number, lng: number, deps: GeoDeps = {}): Promise<ReverseGeocodeResponse> {
  if (!isInsideEgypt(lat, lng)) {
    throw validation('التوصيل داخل مصر بس', { location: ['التوصيل داخل مصر بس'] });
  }
  const provider = deps.provider ?? selectProvider();
  const cache = deps.cache ?? dbCache;
  const rLat = round4(lat);
  const rLng = round4(lng);
  const cached = await cache.get(rLat, rLng);
  if (cached) return cached.payload as ReverseGeocodeResponse;
  const r = await provider.reverse(lat, lng);
  if (r.precision === 'none') {
    return { governorateId: null, city: null, district: null, street: null, landmark: null, formatted: null, precision: 'none' };
  }
  let governorateId: number | null = null;
  for (const text of r.regionTexts) {
    governorateId = matchGovernorate(text);
    if (governorateId) break;
  }
  const out: ReverseGeocodeResponse = {
    governorateId,
    city: r.city,
    district: r.district,
    street: r.street,
    landmark: r.landmark,
    formatted: r.formatted,
    precision: r.precision,
  };
  await cache.put(rLat, rLng, out);
  return out;
}

export async function searchPlaces(q: string, deps: GeoDeps = {}) {
  const provider = deps.provider ?? selectProvider();
  return provider.search(q);
}
