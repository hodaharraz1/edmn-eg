import { toHandler } from '@/server/api/http';
import { adminSafeDealsSettings, adminUpdateSafeDealsSetting } from '@/server/api/routes/admin-settings';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(adminSafeDealsSettings);
export const POST = toHandler(adminUpdateSafeDealsSetting);
