/**
 * PKG-LOCATION-01: map-based address entry.
 * POST /api/v1/geo/reverse turns the confirmed pin into address fields
 * (governorate matched to the seeded id, city, district, street, landmark);
 * GET /api/v1/geo/search powers the map search box. Signed-in customers only,
 * 30 requests/minute per user (the 'geo' tier).
 */
import { z } from 'zod';
import { defineRoute } from '../http';
import { reverseGeocode, searchPlaces } from '@/server/modules/geo/service';

const base = { api: 'mobile' as const, auth: 'customer' as const };

const reverseResponse = z
  .object({
    governorateId: z.number().int().positive().nullable(),
    city: z.string().nullable(),
    district: z.string().nullable(),
    street: z.string().nullable(),
    landmark: z.string().nullable(),
    formatted: z.string().nullable(),
    precision: z.enum(['rooftop', 'approx', 'none']),
  })
  .meta({ id: 'GeoReverse' });

export const geoReverse = defineRoute({
  ...base,
  id: 'geoReverse',
  method: 'POST',
  path: '/api/v1/geo/reverse',
  summary: 'Reverse-geocode a map pin into address fields (Egypt only)',
  description:
    'Delivery is Egypt-only: pins outside Egypt are rejected. Unknown fields come back null so the customer completes them; building/floor/apartment always stay manual. Results cache anonymously by rounded coordinates for 30 days; provider outages return precision none.',
  tags: ['Geo'],
  rate: 'geo',
  errors: ['validation_failed'],
  body: z.object({ lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180) }),
  response: reverseResponse,
  handler: ({ body }) => reverseGeocode(body.lat, body.lng),
});

export const geoSearch = defineRoute({
  ...base,
  id: 'geoSearch',
  method: 'GET',
  path: '/api/v1/geo/search',
  summary: 'Search Egyptian places for the map search box (Arabic labels)',
  tags: ['Geo'],
  rate: 'geo',
  query: z.object({ q: z.string().trim().min(2).max(120) }),
  response: z.object({ items: z.array(z.object({ label: z.string(), lat: z.number(), lng: z.number() })) }),
  handler: ({ query }) => searchPlaces(query.q).then((items) => ({ items })),
});

export const geoRoutes = [geoReverse, geoSearch];
