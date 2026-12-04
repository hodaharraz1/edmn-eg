import { z } from 'zod';
import { validation } from '@/server/core/errors';
import { CONTENT_REPORT_REASONS, CONTENT_REPORT_REASON_LABELS, blockTarget, sellerIdOfStoreSlug, fileReport, listMyBlocks, unblockTarget } from '@/server/modules/safety/service';
import { defineRoute } from '../http';
import { isoDateTime, uuid } from '../schemas';

/**
 * User safety (App Store 1.2): report a listing, a store or a user, and block a store or a user.
 * A block hides the blocked store from the blocker's lists and stops messages with it in both directions;
 * it never changes an order, a deal or any money already in flight.
 */
const base = { api: 'mobile' as const, auth: 'customer' as const, tags: ['Safety'] };
const reasonEnum = z.enum(CONTENT_REPORT_REASONS);
const blockTargetType = z.enum(['USER', 'SELLER']);

const blocksOut = z
  .object({
    items: z.array(z.object({ id: uuid, type: blockTargetType, targetId: uuid, name: z.string(), storeSlug: z.string().nullable(), createdAt: isoDateTime })),
    sellerIds: z.array(uuid).meta({ description: 'Blocked stores (seller ids), to hide their listings.' }),
    userIds: z.array(uuid),
  })
  .meta({ id: 'MyBlocks' });

export const listReportReasons = defineRoute({
  api: 'mobile', auth: 'none', tags: ['Safety'],
  id: 'listReportReasons', method: 'GET', path: '/api/v1/content/report-reasons',
  summary: 'Report reasons with ready-to-show Egyptian Arabic labels', rate: 'read', cacheSeconds: 300,
  response: z.object({ items: z.array(z.object({ code: reasonEnum, label: z.string() })) }),
  handler: async () => ({ items: CONTENT_REPORT_REASONS.map((code) => ({ code, label: CONTENT_REPORT_REASON_LABELS[code] })) }),
});

export const createReport = defineRoute({
  ...base, id: 'createReport', method: 'POST', path: '/api/v1/reports',
  summary: 'Report a listing (PRODUCT), a store (SELLER) or a user (USER). One open report per target; reviewed by EDMN staff',
  rate: 'write', idempotency: 'required', errors: ['not_found', 'validation_failed', 'conflict'],
  body: z.object({
    targetType: z.enum(['PRODUCT', 'SELLER', 'USER']),
    targetId: uuid.optional(),
    storeSlug: z.string().trim().min(1).max(120).optional().meta({ description: 'SELLER only: the store public slug, when the app does not hold the seller id.' }),
    reason: reasonEnum,
    note: z.string().trim().max(500).optional(),
  }),
  response: z.object({ id: uuid, status: z.literal('NEW') }),
  handler: async ({ actor, body }) => {
    const id = body.targetId ?? (body.targetType === 'SELLER' && body.storeSlug ? await sellerIdOfStoreSlug(body.storeSlug) : null);
    if (!id) throw validation('حدد اللي عايز تبلّغ عنه');
    const r = await fileReport(actor!, { type: body.targetType, id }, { reason: body.reason, note: body.note });
    return { id: r.id, status: 'NEW' as const };
  },
});

export const getMyBlocks = defineRoute({
  ...base, id: 'getMyBlocks', method: 'GET', path: '/api/v1/me/blocks',
  summary: 'Stores and users I blocked', rate: 'read', response: blocksOut,
  handler: ({ actor }) => listMyBlocks(actor!),
});

export const addBlock = defineRoute({
  ...base, id: 'addBlock', method: 'POST', path: '/api/v1/me/blocks',
  summary: 'Block a store (SELLER, by seller id) or a user (USER). Already blocked = no change', rate: 'write', idempotency: 'required',
  errors: ['not_found', 'validation_failed'],
  body: z.object({ targetType: blockTargetType, targetId: uuid.optional(), storeSlug: z.string().trim().min(1).max(120).optional().meta({ description: 'SELLER only: the store public slug, when the app does not hold the seller id.' }) }),
  response: blocksOut,
  handler: async ({ actor, body }) => {
    const id = body.targetId ?? (body.targetType === 'SELLER' && body.storeSlug ? await sellerIdOfStoreSlug(body.storeSlug) : null);
    if (!id) throw validation('حدد المتجر أو المستخدم اللي عايز تحظره');
    return blockTarget(actor!, { type: body.targetType, id });
  },
});

export const removeBlock = defineRoute({
  ...base, id: 'removeBlock', method: 'DELETE', path: '/api/v1/me/blocks/{targetType}/{targetId}',
  summary: 'Unblock a store or a user. Not blocked = no change', rate: 'write', idempotency: 'required',
  errors: ['not_found'],
  params: z.object({ targetType: blockTargetType, targetId: uuid }),
  response: blocksOut,
  handler: ({ actor, params }) => unblockTarget(actor!, { type: params.targetType, id: params.targetId }),
});

export const safetyRoutes = [listReportReasons, createReport, getMyBlocks, addBlock, removeBlock];
