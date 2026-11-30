import { jsonb, numeric, pgTable, serial, uniqueIndex } from 'drizzle-orm/pg-core';
import { createdAt } from './_helpers';

/* ───────── Geocoding cache (PKG-LOCATION-01) ─────────
 * Reverse-geocode results cached by coordinates rounded to 4 decimals (~11 m),
 * kept 30 days to stay well inside the provider's fair-use limits. No user id,
 * no request metadata: the row is a shared, anonymous coordinate → address map. */
export const geoReverseCache = pgTable(
  'geo_reverse_cache',
  {
    id: serial().primaryKey(),
    lat: numeric({ precision: 8, scale: 4, mode: 'string' }).notNull(),
    lng: numeric({ precision: 9, scale: 4, mode: 'string' }).notNull(),
    payload: jsonb().notNull(),
    createdAt: createdAt(),
  },
  (t) => [uniqueIndex('geo_reverse_cache_coords_idx').on(t.lat, t.lng)],
);
