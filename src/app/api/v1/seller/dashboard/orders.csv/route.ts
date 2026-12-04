import { toHandler } from '@/server/api/http';
import { sellerDashboardCsvRoute } from '@/server/api/routes/qa';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(sellerDashboardCsvRoute);
