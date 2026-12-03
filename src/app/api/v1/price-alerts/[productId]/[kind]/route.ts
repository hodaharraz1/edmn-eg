import { toHandler } from '@/server/api/http';
import { cancelPriceAlertRoute, setPriceAlertRoute } from '@/server/api/routes/price-alerts';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const PUT = toHandler(setPriceAlertRoute);
export const DELETE = toHandler(cancelPriceAlertRoute);
