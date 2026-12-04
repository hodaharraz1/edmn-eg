import { toHandler } from '@/server/api/http';
import { adminDecideSafetyReport } from '@/server/api/routes/admin-safety';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const POST = toHandler(adminDecideSafetyReport);
