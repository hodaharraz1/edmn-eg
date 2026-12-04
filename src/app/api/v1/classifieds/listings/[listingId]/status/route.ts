import { toHandler } from '@/server/api/http';
import { setClassifiedListingStatus } from '@/server/api/routes/classifieds';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const POST = toHandler(setClassifiedListingStatus);
