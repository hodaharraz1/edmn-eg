import { toHandler } from '@/server/api/http';
import { geoReverse } from '@/server/api/routes/geo';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const POST = toHandler(geoReverse);
