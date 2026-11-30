import { toHandler } from '@/server/api/http';
import { getMyBlocks, addBlock } from '@/server/api/routes/safety';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(getMyBlocks);
export const POST = toHandler(addBlock);
