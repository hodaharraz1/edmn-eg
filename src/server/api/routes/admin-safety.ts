import { z } from 'zod';
import { CONTENT_REPORT_REASONS, CONTENT_REPORT_STATUSES, CONTENT_REPORT_TARGETS, decideReport, reviewQueue, startReview } from '@/server/modules/safety/service';
import { defineRoute } from '../http';
import { isoDateTime, ok, uuid } from '../schemas';

/** Admin App: the reports queue (listings, stores, users). Needs `safety.review`; every action is audited. */
const nullableIso = isoDateTime.nullable();

export const adminListSafetyReports = defineRoute({
  id: 'adminListSafetyReports', api: 'admin', method: 'GET', path: '/api/v1/admin/safety/reports',
  summary: 'Reports queue (safety.review): NEW, UNDER_REVIEW, REMOVED, REJECTED', tags: ['Admin Safety'],
  auth: 'admin', rate: 'read', errors: ['forbidden'],
  query: z.object({ status: z.enum(CONTENT_REPORT_STATUSES).optional() }),
  response: z.object({
    items: z.array(z.object({
      id: uuid, targetType: z.enum(CONTENT_REPORT_TARGETS), targetLabel: z.string(), productId: uuid.nullable(), sellerId: uuid.nullable(), targetUserId: uuid.nullable(),
      reason: z.enum(CONTENT_REPORT_REASONS), note: z.string().nullable(), status: z.enum(CONTENT_REPORT_STATUSES), reporterName: z.string(),
      resolutionNote: z.string().nullable(), createdAt: isoDateTime, handledAt: nullableIso,
    })),
    counts: z.object({ NEW: z.number().int(), UNDER_REVIEW: z.number().int(), REMOVED: z.number().int(), REJECTED: z.number().int() }),
  }),
  handler: async ({ actor, query }) => {
    const r = await reviewQueue(actor!, query.status);
    return {
      counts: r.counts,
      items: r.items.map((x) => ({
        id: x.id, targetType: x.targetType, targetLabel: x.targetLabel, productId: x.productId, sellerId: x.sellerId, targetUserId: x.targetUserId,
        reason: x.reason, note: x.note, status: x.status, reporterName: x.reporterName, resolutionNote: x.resolutionNote,
        createdAt: x.createdAt.toISOString(), handledAt: x.handledAt ? x.handledAt.toISOString() : null,
      })),
    };
  },
});

export const adminStartSafetyReview = defineRoute({
  id: 'adminStartSafetyReview', api: 'admin', method: 'POST', path: '/api/v1/admin/safety/reports/{reportId}/review',
  summary: 'Take a NEW report for review (safety.review)', tags: ['Admin Safety'],
  auth: 'admin', rate: 'write', idempotency: 'required', errors: ['forbidden', 'not_found', 'invalid_state'],
  params: z.object({ reportId: uuid }), response: ok,
  handler: async ({ actor, params }) => {
    await startReview(actor!, params.reportId);
    return { ok: true as const };
  },
});

export const adminDecideSafetyReport = defineRoute({
  id: 'adminDecideSafetyReport', api: 'admin', method: 'POST', path: '/api/v1/admin/safety/reports/{reportId}/decision',
  summary: 'Decide a report: REMOVED (a listing is suspended; needs products.moderate too) or REJECTED (safety.review). A note is required; audited',
  tags: ['Admin Safety'],
  auth: 'admin', rate: 'write', idempotency: 'required', errors: ['forbidden', 'not_found', 'validation_failed', 'invalid_state', 'conflict'],
  params: z.object({ reportId: uuid }),
  body: z.object({ decision: z.enum(['REMOVED', 'REJECTED']), note: z.string().trim().min(3).max(500) }),
  response: ok,
  handler: async ({ actor, params, body }) => {
    await decideReport(actor!, params.reportId, body.decision, body.note);
    return { ok: true as const };
  },
});

export const adminSafetyRoutes = [adminListSafetyReports, adminStartSafetyReview, adminDecideSafetyReport];
