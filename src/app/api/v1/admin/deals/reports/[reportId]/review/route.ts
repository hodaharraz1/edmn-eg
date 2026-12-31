import { toHandler } from '@/server/api/http';
import { adminReviewDealReport } from '@/server/api/routes/admin-deals';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const POST = toHandler(adminReviewDealReport);
