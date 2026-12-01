import { requestCarrierPickupRoute } from '@/server/api/routes/seller';
import { toHandler } from '@/server/api/http';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const POST = toHandler(requestCarrierPickupRoute);
