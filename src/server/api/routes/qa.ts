import { z } from 'zod';
import { answerQuestion, askQuestion, listProductQuestions, myQuestions, sellerInbox, voteHelpful } from '@/server/modules/qa/service';
import { sellerDashboard, sellerOrdersCsv, resolvePeriod, type DashboardData } from '@/server/modules/sellers/dashboard';
import { recordProductView, productSellerId, sellerIdOfUser } from '@/server/modules/qa/views';
import { defineRoute } from '../http';
import { isoDateTime, piastres, uuid } from '../schemas';

/**
 * PKG-QA-SELLERSTATS-01 — product Q&A and the seller sales dashboard.
 * Ask/answer/vote are writes (idempotent); lists are reads. The dashboard is read-only on real data.
 */

/* ── Product Q&A (customer) ── */

const answerOut = z.object({
  id: uuid,
  answerText: z.string(),
  answererType: z.enum(['SELLER', 'VERIFIED_BUYER']),
  answererFirstName: z.string(),
  helpfulCount: z.number().int(),
  createdAt: isoDateTime,
});
const questionOut = z.object({
  id: uuid,
  questionText: z.string(),
  askerFirstName: z.string(),
  helpfulCount: z.number().int(),
  createdAt: isoDateTime,
  answers: z.array(answerOut),
});
const listOut = z
  .object({ total: z.number().int(), page: z.number().int(), limit: z.number().int(), questions: z.array(questionOut) })
  .meta({ id: 'ProductQuestionsPage' });

export const listQuestionsRoute = defineRoute({
  id: 'listProductQuestions', api: 'mobile', method: 'GET', path: '/api/v1/products/{productId}/questions',
  summary: 'Published Q&A for a product (most helpful answered first; only first names)',
  tags: ['QA'], auth: 'customer', rate: 'read',
  params: z.object({ productId: uuid }),
  query: z.object({ page: z.coerce.number().int().min(1).optional(), search: z.string().max(100).optional(), answeredOnly: z.coerce.boolean().optional() }),
  response: listOut,
  handler: ({ actor, params, query }) => listProductQuestions(params.productId, actor!, query),
});

const writeOut = z
  .object({ id: uuid, status: z.enum(['PUBLISHED', 'PENDING']), heldMessage: z.string().nullable() })
  .meta({ id: 'QaWriteResult' });

export const askQuestionRoute = defineRoute({
  id: 'askProductQuestion', api: 'mobile', method: 'POST', path: '/api/v1/products/{productId}/questions',
  summary: 'Ask the seller a public question (verified phone; contact info / profanity is held for review)',
  tags: ['QA'], auth: 'customer', rate: 'write', idempotency: 'required',
  errors: ['forbidden' as const, 'not_found' as const, 'validation_failed' as const, 'conflict' as const],
  params: z.object({ productId: uuid }),
  body: z.object({ questionText: z.string().trim().min(10).max(300) }),
  response: writeOut,
  handler: ({ actor, params, body }) => askQuestion(actor!, params.productId, body.questionText),
});

export const answerQuestionRoute = defineRoute({
  id: 'answerProductQuestion', api: 'mobile', method: 'POST', path: '/api/v1/questions/{questionId}/answers',
  summary: 'Answer a question (product seller, or a buyer whose order of it was delivered)',
  tags: ['QA'], auth: 'customer', rate: 'write', idempotency: 'required',
  errors: ['forbidden' as const, 'not_found' as const, 'validation_failed' as const],
  params: z.object({ questionId: uuid }),
  body: z.object({ answerText: z.string().trim().min(2).max(500) }),
  response: writeOut.extend({ answererType: z.enum(['SELLER', 'VERIFIED_BUYER']) }),
  handler: ({ actor, params, body }) => answerQuestion(actor!, params.questionId, body.answerText),
});

export const voteHelpfulRoute = defineRoute({
  id: 'voteQaHelpful', api: 'mobile', method: 'POST', path: '/api/v1/qa/{kind}/{id}/helpful',
  summary: '«مفيد 👍» — one vote per user per question or answer',
  tags: ['QA'], auth: 'customer', rate: 'write', idempotency: 'required',
  errors: ['not_found' as const, 'validation_failed' as const, 'conflict' as const],
  params: z.object({ kind: z.enum(['question', 'answer']), id: uuid }),
  response: z.object({ helpfulCount: z.number().int() }).meta({ id: 'QaHelpfulResult' }),
  handler: ({ actor, params }) => voteHelpful(actor!, params.kind === 'question' ? { questionId: params.id } : { answerId: params.id }),
});

export const myQuestionsRoute = defineRoute({
  id: 'listMyQuestions', api: 'mobile', method: 'GET', path: '/api/v1/me/questions',
  summary: '«أسئلتي» — my questions with their moderation state',
  tags: ['QA'], auth: 'customer', rate: 'read',
  query: z.object({ page: z.coerce.number().int().min(1).optional() }),
  response: z
    .object({
      page: z.number().int(),
      limit: z.number().int(),
      questions: z.array(
        z.object({
          id: uuid, questionText: z.string(), status: z.string(), holdReason: z.string().nullable(), helpfulCount: z.number().int(),
          createdAt: isoDateTime, productId: uuid, productTitle: z.string(), slug: z.string(),
        }),
      ),
    })
    .meta({ id: 'MyQuestionsPage' }),
  handler: ({ actor, query }) => myQuestions(actor!, query),
});

/* ── Seller: Q&A inbox + dashboard ── */

export const sellerQaInboxRoute = defineRoute({
  id: 'sellerQaInbox', api: 'mobile', method: 'GET', path: '/api/v1/seller/questions',
  summary: 'Seller Q&A inbox: unanswered first, with the pending count and average first-response minutes',
  tags: ['SellerQA'], auth: 'seller', rate: 'read',
  query: z.object({ page: z.coerce.number().int().min(1).optional() }),
  response: z
    .object({
      page: z.number().int(),
      limit: z.number().int(),
      total: z.number().int(),
      pendingCount: z.number().int(),
      avgFirstResponseMinutes: z.number().nullable(),
      questions: z.array(
        questionOut.extend({ answered: z.boolean(), productId: uuid, productTitle: z.string(), answers: z.array(answerOut.omit({ answererFirstName: true, helpfulCount: true })) }),
      ),
    })
    .meta({ id: 'SellerQaInbox' }),
  handler: ({ actor, query }) => sellerInbox(actor!, query),
});

const kpisOut = z.object({
  grossSales: piastres,
  orderCount: z.number().int(),
  avgOrderValue: piastres,
  netPayable: piastres,
  awaitingShipping: z.number().int(),
  returnRate: z.number(),
  cancelRate: z.number(),
  ratingAvg: z.number(),
  ratingCount: z.number().int(),
  avgFirstResponseMinutes: z.number().nullable(),
  views: z.number().int(),
  conversionRate: z.number(),
});
const dashboardOut = z
  .object({
    period: z.object({ key: z.string(), from: z.string(), to: z.string() }),
    previous: z.object({ from: z.string(), to: z.string() }),
    kpis: kpisOut,
    deltas: z.record(z.string(), z.number().nullable()),
    daily: z.array(z.object({ day: z.string(), grossSales: piastres, orders: z.number().int() })),
    topProducts: z.array(
      z.object({ productId: uuid, title: z.string(), imageUrl: z.string().nullable(), quantity: z.number().int(), revenue: piastres, views: z.number().int(), conversionRate: z.number() }),
    ),
    attention: z.object({
      viewsNoSales: z.array(z.object({ productId: uuid, title: z.string(), views: z.number().int() })),
      lowStock: z.array(z.object({ productId: uuid, title: z.string(), available: z.number().int() })),
      staleQuestions: z.array(z.object({ questionId: uuid, productTitle: z.string(), questionText: z.string(), waitingHours: z.number().int() })),
    }),
    byCondition: z.array(z.object({ condition: z.enum(['NEW', 'USED']), grossSales: piastres, quantity: z.number().int() })),
  })
  .meta({ id: 'SellerDashboard' });

export const sellerDashboardRoute = defineRoute({
  id: 'getSellerDashboard', api: 'mobile', method: 'GET', path: '/api/v1/seller/dashboard',
  summary: 'Seller sales dashboard (read-only; net payable matches the statement to the piastre)',
  tags: ['SellerDashboard'], auth: 'seller', rate: 'read',
  query: z.object({ period: z.enum(['today', '7d', '30d', '90d', 'custom']).default('30d'), from: z.string().optional(), to: z.string().optional() }),
  response: dashboardOut,
  handler: ({ actor, query }) => sellerDashboard(actor!, null, resolvePeriod(query.period, query.from, query.to)) as Promise<DashboardData>,
});

export const sellerDashboardCsvRoute = defineRoute({
  id: 'exportSellerOrdersCsv', api: 'mobile', method: 'GET', path: '/api/v1/seller/dashboard/orders.csv',
  summary: 'Download the period orders as CSV (no buyer personal data)',
  tags: ['SellerDashboard'], auth: 'seller', rate: 'read',
  query: z.object({ period: z.enum(['today', '7d', '30d', '90d', 'custom']).default('30d'), from: z.string().optional(), to: z.string().optional() }),
  response: z.object({ csv: z.string() }).meta({ id: 'SellerOrdersCsv' }),
  handler: async ({ actor, query }) => ({ csv: await sellerOrdersCsv(actor!, null, resolvePeriod(query.period, query.from, query.to)) }),
});

/* ── Product view ping (aggregate counting; the response is always 204-like) ── */

export const productViewRoute = defineRoute({
  id: 'recordProductView', api: 'mobile', method: 'POST', path: '/api/v1/products/{productId}/view',
  summary: 'Count one product page open (one per device per 30 minutes; aggregate only, nothing about the visitor stored)',
  tags: ['QA'], auth: 'none', rate: 'read',
  params: z.object({ productId: uuid }),
  body: z.object({ installationKey: z.string().trim().min(8).max(64) }),
  response: z.object({ counted: z.boolean() }).meta({ id: 'ProductViewResult' }),
  handler: async ({ actor, params, body }) => {
    // Never blocks the page: in-memory buffer flushed by the qa.flush_product_views job.
    const sellerId = await productSellerId(params.productId);
    if (!sellerId) return { counted: false };
    const viewerSeller = await sellerIdOfUser(actor?.userId ?? null);
    recordProductView(params.productId, { deviceKey: body.installationKey, viewerSellerId: viewerSeller, productSellerId: sellerId });
    return { counted: true };
  },
});

export const qaRoutes = [
  listQuestionsRoute,
  askQuestionRoute,
  answerQuestionRoute,
  voteHelpfulRoute,
  myQuestionsRoute,
  productViewRoute,
  sellerQaInboxRoute,
  sellerDashboardRoute,
  sellerDashboardCsvRoute,
];
