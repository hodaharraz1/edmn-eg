import { toHandler } from '@/server/api/http';
import { browseClassifieds } from '@/server/api/routes/classifieds';
import { createClassifiedListing } from '@/server/api/routes/classifieds';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(browseClassifieds);
export const POST = toHandler(createClassifiedListing);
