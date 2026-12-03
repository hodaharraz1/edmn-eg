import { toHandler } from '@/server/api/http';
import { clearRecentlyViewedRoute, getRecentlyViewed } from '@/server/api/routes/recently-viewed';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(getRecentlyViewed);
export const DELETE = toHandler(clearRecentlyViewedRoute);
