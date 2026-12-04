import { toHandler } from '@/server/api/http';
import { listSellerFlashDeals, submitSellerFlashDeal } from '@/server/api/routes/seller';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(listSellerFlashDeals);
export const POST = toHandler(submitSellerFlashDeal);
