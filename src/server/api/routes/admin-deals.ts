import { z } from 'zod';
import { dealReportsQueue, releaseQueue } from '@/server/modules/admin-mobile/deals';
import { reviewDealReport } from '@/server/modules/deals/service';
import { defineRoute } from '../http';
import { isoDateTime } from '../schemas';

/**
 * Admin App — SAFE-DEALS queues (release + reports). Reading them needs the same permissions the web
 * console uses; the only write here is closing/marking a report, which moves no money and is audited.
 * Releasing a deal stays on the deal page (Maker → different Checker).
 */
const id = z.uuid();
const nullableIso = isoDateTime.nullable();
const piastres = z.number().int();

export const adminDealReleaseQueue = defineRoute({
  id: 'adminDealReleaseQueue',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/deals/queue',
  summary: 'Deals awaiting settlement with the frozen commission, the net payable and the payee identity state (finance.release / deals.view)',
  tags: ['Admin Deals'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  response: z.object({
    kycThreshold: piastres,
    items: z.array(
      z.object({
        dealId: id,
        number: z.number().int(),
        dealType: z.string(),
        title: z.string(),
        buyerPays: piastres,
        feeAmount: piastres,
        feeBps: z.number().int(),
        feePayer: z.string(),
        buyerFeeAmount: piastres,
        sellerFeeAmount: piastres,
        payout: piastres,
        receiptBasis: z.string().nullable(),
        entitledAt: nullableIso,
        payeeName: z.string().nullable(),
        payeeIdentity: z.string(),
        releaseLocked: z.boolean(),
        lockReason: z.string().nullable(),
      }),
    ),
  }),
  handler: async ({ actor }) => releaseQueue(actor!),
});

export const adminDealReports = defineRoute({
  id: 'adminDealReports',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/deals/reports',
  summary: 'Deal reports queue (deals.manage): status tab and optional deal type',
  tags: ['Admin Deals'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.enum(['OPEN', 'REVIEWED', 'CLOSED']).optional(), type: z.enum(['PRODUCT', 'SERVICE', 'ADVANCE']).optional() }),
  response: z.object({
    items: z.array(
      z.object({
        id,
        dealId: id,
        number: z.number().int(),
        dealType: z.string(),
        reporterName: z.string().nullable(),
        reason: z.string(),
        note: z.string().nullable(),
        status: z.string(),
        createdAt: isoDateTime,
      }),
    ),
  }),
  handler: async ({ actor, query }) => ({ items: await dealReportsQueue(actor!, { status: query.status, type: query.type }) }),
});

export const adminReviewDealReport = defineRoute({
  id: 'adminReviewDealReport',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/deals/reports/{reportId}/review',
  summary: 'Mark a deal report reviewed or closed, with a written reason (deals.manage). Never moves money.',
  tags: ['Admin Deals'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'not_found', 'invalid_state'],
  params: z.object({ reportId: id }),
  body: z.object({ action: z.enum(['REVIEWED', 'CLOSED']), note: z.string().trim().min(3).max(2000) }),
  response: z.object({ status: z.string() }),
  handler: ({ actor, params, body }) => reviewDealReport(actor!, params.reportId, body.action, body.note),
});

export const adminDealsRoutes = [adminDealReleaseQueue, adminDealReports, adminReviewDealReport];
