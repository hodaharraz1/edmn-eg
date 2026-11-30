import { z } from 'zod';
import { clearRecentlyViewed, myRecentlyViewed, recordRecentlyViewed } from '@/server/modules/mobile/recently-viewed';
import { defineRoute } from '../http';
import { productCard, uuid } from '../schemas';

/**
 * «شوفتها مؤخراً»: the last 20 products the session user opened in the app. Recording is an
 * idempotent upsert (PUT), so a retried request never duplicates or reorders wrongly.
 * Guest history is device-only and never reaches these routes.
 */
const base = { api: 'mobile' as const, auth: 'customer' as const, tags: ['RecentlyViewed'] };
const errors = ['forbidden' as const, 'not_found' as const];
const out = z
  .object({
    items: z.array(productCard).meta({ description: 'Recently opened products that are publicly visible now, newest first (max 20).' }),
    productIds: z.array(uuid).meta({ description: 'Ids of the items above, in the same order.' }),
  })
  .meta({ id: 'RecentlyViewed' });

export const getRecentlyViewed = defineRoute({
  ...base, id: 'getRecentlyViewed', method: 'GET', path: '/api/v1/me/recently-viewed',
  summary: 'My recently viewed products (newest first, max 20)', rate: 'read', errors, response: out,
  handler: ({ actor }) => myRecentlyViewed(actor!),
});

export const recordRecentlyViewedRoute = defineRoute({
  ...base, id: 'recordRecentlyViewed', method: 'PUT', path: '/api/v1/me/recently-viewed/{productId}',
  summary: 'Record opening a publicly visible product (already recorded = bumped to the top)', rate: 'write', idempotency: 'required',
  errors, params: z.object({ productId: uuid }), response: out,
  handler: ({ actor, params }) => recordRecentlyViewed(actor!, params.productId),
});

export const clearRecentlyViewedRoute = defineRoute({
  ...base, id: 'clearRecentlyViewed', method: 'DELETE', path: '/api/v1/me/recently-viewed',
  summary: 'Clear my whole recently-viewed history (already empty = no change)', rate: 'write', idempotency: 'required',
  errors, response: out,
  handler: ({ actor }) => clearRecentlyViewed(actor!),
});

export const recentlyViewedRoutes = [getRecentlyViewed, recordRecentlyViewedRoute, clearRecentlyViewedRoute];
