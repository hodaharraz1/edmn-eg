import { toHandler } from '@/server/api/http';
import { askQuestionRoute, listQuestionsRoute } from '@/server/api/routes/qa';

/** Thin transport mount: the contract, auth, limits and handler live in the route definition. */
export const dynamic = 'force-dynamic';
export const GET = toHandler(listQuestionsRoute);
export const POST = toHandler(askQuestionRoute);
