/**
 * PKG-LOCATION-01: geocoding provider abstraction.
 *
 * - Nominatim (OpenStreetMap) is the DEFAULT (staging included): free, no API
 *   key, a generic app User-Agent (no email, no personal data), Arabic results
 *   (accept-language=ar), and a server-wide throttle of at most 1 request/second
 *   per the Nominatim usage policy.
 * - Google Geocoding is constructed ONLY when GEOCODING_PROVIDER=google AND
 *   GOOGLE_MAPS_API_KEY are present in the environment. No key ever lives in code.
 * - Provider calls have a 4s timeout. A failure NEVER throws to the caller of
 *   reverse(): it returns precision 'none' so the client falls back to manual
 *   entry without breaking the screen.
 * - Privacy: coordinates are never written to logs or telemetry from here.
 */

export type GeoPrecision = 'rooftop' | 'approx' | 'none';

export interface ReverseGeocodeResult {
  /** Raw region/state strings the provider returned, for governorate matching. */
  regionTexts: string[];
  city: string | null;
  district: string | null;
  street: string | null;
  landmark: string | null;
  formatted: string | null;
  precision: GeoPrecision;
}

export interface GeoSearchItem {
  label: string;
  lat: number;
  lng: number;
}

export interface GeocodingProvider {
  readonly name: string;
  reverse(lat: number, lng: number): Promise<ReverseGeocodeResult>;
  search(q: string): Promise<GeoSearchItem[]>;
}

const PROVIDER_TIMEOUT_MS = 4_000;
/** Generic agent per the spec: identifies the app, carries no email or personal data. */
const NOMINATIM_USER_AGENT = 'edmn-eg/1.0 (customer app; OpenStreetMap Nominatim)';
const NOMINATIM_BASE = 'https://nominatim.openstreetmap.org';

/** Server-wide Nominatim throttle: at most one request per second (usage policy). */
let nominatimChain: Promise<void> = Promise.resolve();
async function nominatimSlot(now: () => number = () => Date.now()): Promise<void> {
  const prev = nominatimChain;
  let release!: () => void;
  nominatimChain = new Promise<void>((r) => (release = r));
  await prev;
  const wait = Math.max(0, 1_050 - (now() - lastNominatimAt));
  if (wait > 0) await new Promise((r) => setTimeout(r, wait));
  lastNominatimAt = now();
  release();
}
let lastNominatimAt = 0;

function timeoutSignal(): AbortSignal {
  return AbortSignal.timeout(PROVIDER_TIMEOUT_MS);
}

const NONE_RESULT: ReverseGeocodeResult = {
  regionTexts: [],
  city: null,
  district: null,
  street: null,
  landmark: null,
  formatted: null,
  precision: 'none',
};

interface NominatimAddress {
  state?: string;
  region?: string;
  province?: string;
  county?: string;
  state_district?: string;
  city?: string;
  town?: string;
  village?: string;
  municipality?: string;
  suburb?: string;
  neighbourhood?: string;
  quarter?: string;
  road?: string;
  amenity?: string;
  landmark?: string;
}

interface NominatimReverseResponse {
  display_name?: string;
  addresstype?: string;
  address?: NominatimAddress;
  error?: string;
}

function mapNominatimReverse(d: NominatimReverseResponse): ReverseGeocodeResult {
  const a = d.address ?? {};
  const regionTexts = [a.state, a.region, a.province, a.county, a.state_district].filter((x): x is string => !!x);
  const precise = d.addresstype === 'building' || d.addresstype === 'amenity' || !!a.amenity;
  return {
    regionTexts,
    city: a.city ?? a.town ?? a.village ?? a.municipality ?? null,
    district: a.suburb ?? a.neighbourhood ?? a.quarter ?? null,
    street: a.road ?? null,
    landmark: a.amenity ?? a.landmark ?? null,
    formatted: d.display_name ?? null,
    precision: precise ? 'rooftop' : 'approx',
  };
}

export function createNominatimProvider(deps: { fetchFn?: typeof fetch; now?: () => number } = {}): GeocodingProvider {
  const fetchFn = deps.fetchFn ?? fetch;
  const now = deps.now ?? (() => Date.now());
  return {
    name: 'nominatim',
    async reverse(lat, lng) {
      try {
        await nominatimSlot(now);
        const url = `${NOMINATIM_BASE}/reverse?format=jsonv2&lat=${lat.toFixed(6)}&lon=${lng.toFixed(6)}&accept-language=ar&zoom=18`;
        const res = await fetchFn(url, { headers: { 'user-agent': NOMINATIM_USER_AGENT, 'accept-language': 'ar' }, signal: timeoutSignal() });
        if (!res.ok) return { ...NONE_RESULT };
        const data = (await res.json()) as NominatimReverseResponse;
        if (data.error || !data.address) return { ...NONE_RESULT };
        return mapNominatimReverse(data);
      } catch {
        return { ...NONE_RESULT };
      }
    },
    async search(q) {
      try {
        await nominatimSlot(now);
        const url = `${NOMINATIM_BASE}/search?format=jsonv2&q=${encodeURIComponent(q)}&countrycodes=eg&accept-language=ar&limit=5`;
        const res = await fetchFn(url, { headers: { 'user-agent': NOMINATIM_USER_AGENT, 'accept-language': 'ar' }, signal: timeoutSignal() });
        if (!res.ok) return [];
        const data = (await res.json()) as Array<{ display_name?: string; lat?: string; lon?: string }>;
        return data
          .filter((d) => d.display_name && d.lat && d.lon)
          .map((d) => ({ label: d.display_name!, lat: Number(d.lat), lng: Number(d.lon) }))
          .filter((d) => Number.isFinite(d.lat) && Number.isFinite(d.lng));
      } catch {
        return [];
      }
    },
  };
}

interface GoogleGeocodeResponse {
  status?: string;
  results?: Array<{
    formatted_address?: string;
    geometry?: { location_type?: string; location?: { lat?: number; lng?: number } };
    address_components?: Array<{ long_name?: string; types?: string[] }>;
  }>;
}

export function createGoogleProvider(apiKey: string, deps: { fetchFn?: typeof fetch } = {}): GeocodingProvider {
  const fetchFn = deps.fetchFn ?? fetch;
  const geocode = async (params: string): Promise<GoogleGeocodeResponse> => {
    const url = `https://maps.googleapis.com/maps/api/geocode/json?${params}&key=${encodeURIComponent(apiKey)}&language=ar&region=eg`;
    const res = await fetchFn(url, { signal: timeoutSignal() });
    if (!res.ok) throw new Error('provider_unavailable');
    return (await res.json()) as GoogleGeocodeResponse;
  };
  return {
    name: 'google',
    async reverse(lat, lng) {
      try {
        const data = await geocode(`latlng=${lat.toFixed(6)},${lng.toFixed(6)}`);
        const r = data.results?.[0];
        if (data.status !== 'OK' || !r) return { ...NONE_RESULT };
        const comp = (type: string) => r.address_components?.find((c) => c.types?.includes(type))?.long_name ?? null;
        const regions = [comp('administrative_area_level_1'), comp('administrative_area_level_2')].filter((x): x is string => !!x);
        return {
          regionTexts: regions,
          city: comp('locality') ?? comp('administrative_area_level_2'),
          district: comp('sublocality') ?? comp('sublocality_level_1') ?? comp('neighborhood'),
          street: comp('route'),
          landmark: comp('point_of_interest') ?? comp('premise'),
          formatted: r.formatted_address ?? null,
          precision: r.geometry?.location_type === 'ROOFTOP' ? 'rooftop' : 'approx',
        };
      } catch {
        return { ...NONE_RESULT };
      }
    },
    async search(q) {
      try {
        const data = await geocode(`address=${encodeURIComponent(q)}&components=country:EG`);
        if (data.status !== 'OK') return [];
        return (data.results ?? [])
          .slice(0, 5)
          .map((r) => ({ label: r.formatted_address ?? '', lat: r.geometry?.location?.lat ?? NaN, lng: r.geometry?.location?.lng ?? NaN }))
          .filter((d) => d.label && Number.isFinite(d.lat) && Number.isFinite(d.lng));
      } catch {
        return [];
      }
    },
  };
}

/** Provider selection: Google ONLY via explicit env pair; anything else falls back to Nominatim. */
export interface GeoProviderEnv { GEOCODING_PROVIDER?: string; GOOGLE_MAPS_API_KEY?: string }
export function selectProvider(env: GeoProviderEnv = process.env as GeoProviderEnv): GeocodingProvider {
  if (env.GEOCODING_PROVIDER === 'google' && env.GOOGLE_MAPS_API_KEY) return createGoogleProvider(env.GOOGLE_MAPS_API_KEY);
  return createNominatimProvider();
}
