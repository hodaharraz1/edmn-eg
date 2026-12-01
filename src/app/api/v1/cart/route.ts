import { toHandler } from '@/server/api/http';
import { clearCartRoute, getCart } from '@/server/api/routes/buyer';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(getCart);
export const DELETE = toHandler(clearCartRoute);
