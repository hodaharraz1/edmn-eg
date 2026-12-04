import { toHandler } from '@/server/api/http';
import { listPriceAlerts } from '@/server/api/routes/price-alerts';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(listPriceAlerts);
