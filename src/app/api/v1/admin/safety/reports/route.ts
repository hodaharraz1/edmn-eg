import { toHandler } from '@/server/api/http';
import { adminListSafetyReports } from '@/server/api/routes/admin-safety';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(adminListSafetyReports);
