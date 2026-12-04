import { toHandler } from '@/server/api/http';
import { recordRecentlyViewedRoute } from '@/server/api/routes/recently-viewed';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const PUT = toHandler(recordRecentlyViewedRoute);
