import { z } from 'zod';
import { cancelPriceAlert, myPriceAlerts, setPriceAlert } from '@/server/modules/engage/price-alerts';
import { defineRoute } from '../http';
import { isoDateTime, piastres, uuid } from '../schemas';

/**
 * PKG-ENGAGE-01 — «نبّهني لو السعر نزل» / «نبّهني لما يرجع». The server decides when an alert fires (hourly job);
 * these routes only set, cancel and list the session user's own alerts. Set and cancel are idempotent.
 */
const base = { api: 'mobile' as const, auth: 'customer' as const, tags: ['PriceAlerts'] };
const KIND = z.enum(['PRICE_DROP', 'BACK_IN_STOCK']);
const alertsOut = z
  .object({
    items: z.array(z.object({ productId: uuid, kind: KIND, baselinePricePiastres: piastres.nullable(), expiresAt: isoDateTime })).meta({ description: 'Active alerts (max 50). They expire after 90 days.' }),
  })
  .meta({ id: 'PriceAlerts' });
const params = z.object({ productId: uuid, kind: KIND });

export const listPriceAlerts = defineRoute({
  ...base, id: 'listPriceAlerts', method: 'GET', path: '/api/v1/price-alerts',
  summary: 'My active price / stock alerts', rate: 'read', errors: ['forbidden' as const],
  query: z.object({ productId: uuid.optional() }), response: alertsOut,
  handler: ({ actor, query }) => myPriceAlerts(actor!, query.productId),
});

export const setPriceAlertRoute = defineRoute({
  ...base, id: 'setPriceAlert', method: 'PUT', path: '/api/v1/price-alerts/{productId}/{kind}',
  summary: 'Alert me when the price drops 5% or more, or when the product is back in stock (already set = no change)',
  rate: 'write', idempotency: 'required', errors: ['forbidden' as const, 'not_found' as const, 'validation_failed' as const],
  params, response: alertsOut,
  handler: ({ actor, params }) => setPriceAlert(actor!, params.productId, params.kind),
});

export const cancelPriceAlertRoute = defineRoute({
  ...base, id: 'cancelPriceAlert', method: 'DELETE', path: '/api/v1/price-alerts/{productId}/{kind}',
  summary: 'Cancel an alert (not set = no change)', rate: 'write', idempotency: 'required', errors: ['forbidden' as const],
  params, response: alertsOut,
  handler: ({ actor, params }) => cancelPriceAlert(actor!, params.productId, params.kind),
});

export const priceAlertRoutes = [listPriceAlerts, setPriceAlertRoute, cancelPriceAlertRoute];
