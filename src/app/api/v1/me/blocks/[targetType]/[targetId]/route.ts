import { toHandler } from '@/server/api/http';
import { removeBlock } from '@/server/api/routes/safety';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const DELETE = toHandler(removeBlock);
