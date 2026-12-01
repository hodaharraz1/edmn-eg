import { toHandler } from '@/server/api/http';
import { getInstallmentQuote } from '@/server/api/routes/installments';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(getInstallmentQuote);
