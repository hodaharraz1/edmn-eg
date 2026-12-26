import { and, asc, desc, eq, inArray } from 'drizzle-orm';
import { z } from 'zod';
import { dealMachine, disputeMachine, returnMachine, sellerOrderMachine, type DisputeDecision, type DisputeStatus } from '@/domain/machines';
import { buyerDisputeWindowOpen } from '@/domain/safe-deals';
import { audit } from '@/server/audit/audit';
import { hasPermission, requirePermission, requireStepUp, requireUser, type Actor } from '@/server/core/actor';
import { assertNotSelfDealing } from '@/server/modules/finance/self-dealing';
import { conflict, forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { parseEgp } from '@/server/core/money';
import { LABELS } from '@/lib/i18n/labels';
import { db, type DbOrTx } from '@/server/db/client';
import { disputeEvidence, disputeMessages, disputes, externalDeals, orders, returnItems, returns, sellerFinancialHolds, sellerOrders, rolePermissions, sellers, userRoles, users } from '@/server/db/schema';
import { requestRefundTx } from '@/server/modules/finance/refunds';
import { notify } from '@/server/modules/notifications/notify';
import { storeUpload } from '@/server/storage/uploads';
import { parse, requireReason, transition } from '../_shared';
import { getSetting } from '@/server/modules/settings';
import { acceptReturnRefundTx } from './returns';

export type Dispute = typeof disputes.$inferSelect;
const OPEN: DisputeStatus[] = ['OPEN', 'UNDER_REVIEW', 'AWAITING_INFORMATION'];

export const openDisputeSchema = z.object({
  sellerOrderId: z.string().uuid().optional(),
  dealId: z.string().uuid().optional(),
  reasonCode: z.string().trim().min(3).max(60),
  description: z.string().trim().min(20, 'اشرح المشكلة بالتفصيل (20 حرف على الأقل)').max(4000),
  claimedAmount: z.string().trim().optional().default(''),
});

export async function openDispute(actor: Actor, input: z.input<typeof openDisputeSchema>, evidence: { data: Buffer; name: string }[] = []) {
  const userId = requireUser(actor);
  const d = parse(openDisputeSchema, input);
  if (!!d.sellerOrderId === !!d.dealId) throw validation('اختار الطلب أو الصفقة');
  let claimed: number | null = null;
  if (d.claimedAmount) {
    try {
      claimed = parseEgp(d.claimedAmount);
    } catch {
      throw validation('المبلغ مش صحيح');
    }
  }
  return db.transaction(async (tx) => {
    const dispute = await openDisputeTx(tx, actor, { sellerOrderId: d.sellerOrderId, dealId: d.dealId, reasonCode: d.reasonCode, description: d.description, claimedAmount: claimed, claimantUserId: userId });
    for (const e of evidence.slice(0, 8)) {
      const f = await storeUpload(tx, actor, { purpose: 'DISPUTE_EVIDENCE', data: e.data, originalName: e.name });
      await tx.insert(disputeEvidence).values({ disputeId: dispute.id, fileId: f.id, uploadedBy: userId });
    }
    return dispute;
  });
}

export async function openDisputeTx(
  tx: DbOrTx,
  actor: Actor,
  input: { sellerOrderId?: string; dealId?: string; reasonCode: string; description: string; claimedAmount?: number | null; claimantUserId: string; returnId?: string },
) {
  let respondentSellerId: string | null = null;
  let respondentUserId: string | null = null;
  if (input.sellerOrderId) {
    const [so] = await tx.select().from(sellerOrders).where(eq(sellerOrders.id, input.sellerOrderId)).for('update');
    if (!so) throw notFound('الطلب');
    // B2 lock order: the store's funds lock precedes every write (the dispute row's FK share-locks the seller row).
    await (await import('@/server/modules/finance/holds')).lockSellerFunds(tx, so.sellerId);
    const [order] = await tx.select().from(orders).where(eq(orders.id, so.orderId));
    const isBuyer = order.customerId === actor.userId;
    const isSellerSide = actor.type === 'SELLER' && actor.sellerId === so.sellerId;
    if (!isBuyer && !isSellerSide && !hasPermission(actor, 'disputes.manage') && !hasPermission(actor, 'returns.manage')) throw forbidden();
    if (['PENDING_PAYMENT', 'PAYMENT_UNDER_REVIEW', 'CANCELLED'].includes(so.status)) throw invalidState('مش ممكن تفتح نزاع على الطلب ده في حالته دلوقتي');
    const windowDays = await getSetting('disputes.windowDays', tx);
    if (so.deliveredAt && Date.now() - so.deliveredAt.getTime() > windowDays * 86_400_000) throw invalidState(`انتهت مدة فتح النزاع (${windowDays} يوم من الاستلام)`);
    const [s] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, so.sellerId));
    respondentSellerId = so.sellerId;
    respondentUserId = s.ownerUserId;
    input.claimantUserId = order.customerId;
  } else if (input.dealId) {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, input.dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    const isBuyer = deal.buyerId === actor.userId;
    const isSeller = deal.sellerUserId === actor.userId;
    if (!isBuyer && !isSeller) throw forbidden();
    // Also after entitlement and before the Admin release: an eligible problem still enters the hold path.
    if (!['ACTIVE', 'DELIVERED', 'DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING', 'BUYER_CONFIRMED_RECEIPT', 'ENTITLED_AWAITING_RELEASE'].includes(deal.status)) throw invalidState('مش ممكن تفتح نزاع على الصفقة في حالتها دلوقتي');
    // SAFE-DEALS: a SERVICE/ADVANCE buyer's objection window closes at buyerResponseDueAt, so a timeout
    // entitlement cannot be reopened for ever. PRODUCT keeps its unrestricted dispute path.
    if (isBuyer && !buyerDisputeWindowOpen({ dealType: deal.dealType, buyerResponseDueAt: deal.buyerResponseDueAt, now: new Date() })) {
      throw invalidState('انتهت مهلة الاعتراض على التسليم');
    }
    input.claimantUserId = actor.userId!;
    respondentUserId = isBuyer ? deal.sellerUserId : deal.buyerId;
    await transition(tx, actor, dealMachine, deal.id, deal.status, 'DISPUTED', input.description.slice(0, 200));
    await tx.update(externalDeals).set({ status: 'DISPUTED' }).where(eq(externalDeals.id, deal.id));
  }
  const existing = await tx
    .select({ id: disputes.id })
    .from(disputes)
    .where(and(input.sellerOrderId ? eq(disputes.sellerOrderId, input.sellerOrderId) : eq(disputes.dealId, input.dealId!), inArray(disputes.status, OPEN)));
  if (existing.length) throw conflict('فيه نزاع مفتوح بالفعل على الطلب ده');
  const [dispute] = await tx
    .insert(disputes)
    .values({
      sellerOrderId: input.sellerOrderId ?? null,
      dealId: input.dealId ?? null,
      returnId: input.returnId ?? null,
      claimantUserId: input.claimantUserId,
      respondentSellerId,
      respondentUserId,
      reasonCode: input.reasonCode,
      description: input.description,
      claimedAmount: input.claimedAmount ?? null,
    })
    .returning();
  const { recordTransition } = await import('@/server/audit/audit');
  await recordTransition(tx, actor, 'dispute', dispute.id, null, 'OPEN');
  await audit(tx, actor, { action: 'dispute.opened', entityType: 'dispute', entityId: dispute.id, newValues: { sellerOrderId: input.sellerOrderId, dealId: input.dealId, reasonCode: input.reasonCode } });
  if (dispute.sellerOrderId) await holdForDispute(tx, actor, dispute);
  await notify(tx, { event: 'DISPUTE_OPENED', userIds: [input.claimantUserId, respondentUserId], vars: { dispute: dispute.number }, link: `/account/disputes/${dispute.id}` });
  return dispute;
}

/**
 * B2 (P0 #5): a dispute on a seller order whose funds were already released encumbers the affected amount at once.
 * Allocation: the linked return's units (no second hold when the return already holds them), else the claimed
 * amount, else the sub-order's remaining released funds — always capped (openHold).
 */
async function holdForDispute(tx: DbOrTx, actor: Actor, dispute: Dispute) {
  const [so] = await tx.select().from(sellerOrders).where(eq(sellerOrders.id, dispute.sellerOrderId!));
  if (!so?.fundsReleasedAt) return;
  const { openHold, returnUnitsValue } = await import('@/server/modules/finance/holds');
  let requested: number | null = dispute.claimedAmount ?? null;
  if (dispute.returnId) {
    const [held] = await tx
      .select({ id: sellerFinancialHolds.id })
      .from(sellerFinancialHolds)
      .where(and(eq(sellerFinancialHolds.returnId, dispute.returnId), eq(sellerFinancialHolds.status, 'ACTIVE')));
    if (held) return;
    requested = await returnUnitsValue(tx, dispute.returnId);
  }
  await openHold(tx, actor, { so, kind: 'DISPUTE', sourceId: dispute.id, disputeId: dispute.id, returnId: dispute.returnId, requested, reason: `نزاع #${dispute.number} بعد إتاحة المستحقات` });
}

function partyRole(actor: Actor, d: Dispute): 'CLAIMANT' | 'RESPONDENT' | 'ADMIN' | null {
  if (actor.type === 'ADMIN' && hasPermission(actor, 'disputes.manage')) return 'ADMIN';
  if (actor.userId === d.claimantUserId) return 'CLAIMANT';
  if (actor.userId === d.respondentUserId) return 'RESPONDENT';
  // Store members act for the store only with an order/returns role (F-9): a catalog or finance member is no party.
  if (actor.type === 'SELLER' && d.respondentSellerId && actor.sellerId === d.respondentSellerId && (actor.sellerPermissions?.has('orders.manage') || actor.sellerPermissions?.has('returns.manage'))) return 'RESPONDENT';
  return null;
}

export async function addDisputeMessage(actor: Actor, disputeId: string, body: string, internal = false, attachment?: { data: Buffer; name: string } | null) {
  requireUser(actor);
  const text = body?.trim();
  if (!text || text.length < 2) throw validation('اكتب رسالتك');
  await db.transaction(async (tx) => {
    const [d] = await tx.select().from(disputes).where(eq(disputes.id, disputeId)).for('update');
    if (!d) throw notFound('النزاع');
    const role = partyRole(actor, d);
    if (!role) throw forbidden();
    if (internal && role !== 'ADMIN') throw forbidden();
    if (!OPEN.includes(d.status) && role !== 'ADMIN') throw invalidState('النزاع ده اتقفل');
    await tx.insert(disputeMessages).values({ disputeId: d.id, authorUserId: actor.userId!, authorRole: role, body: text.slice(0, 4000), isInternal: internal });
    if (attachment) {
      const f = await storeUpload(tx, actor, { purpose: 'DISPUTE_EVIDENCE', data: attachment.data, originalName: attachment.name });
      await tx.insert(disputeEvidence).values({ disputeId: d.id, fileId: f.id, uploadedBy: actor.userId!, note: text.slice(0, 200) });
    }
    if (role !== 'ADMIN' && d.status === 'AWAITING_INFORMATION') {
      await transition(tx, actor, disputeMachine, d.id, d.status, 'UNDER_REVIEW');
      await tx.update(disputes).set({ status: 'UNDER_REVIEW' }).where(eq(disputes.id, d.id));
    }
    if (!internal) {
      const others = [d.claimantUserId, d.respondentUserId].filter((u) => u && u !== actor.userId);
      await notify(tx, { event: 'DISPUTE_UPDATED', userIds: others, vars: { dispute: d.number }, link: `/account/disputes/${d.id}` });
    }
  });
}

/** Workflow-only states a generic status edit may set. A financial outcome is never a "status": see resolveDispute. */
export const DISPUTE_WORKFLOW_STATUSES = ['UNDER_REVIEW', 'AWAITING_INFORMATION'] as const;

export async function setDisputeStatus(actor: Actor, disputeId: string, to: (typeof DISPUTE_WORKFLOW_STATUSES)[number], note?: string) {
  requirePermission(actor, 'disputes.manage');
  // Runtime guard (the value comes from a form): RESOLVED/CLOSED can never be reached through this path.
  if (!(DISPUTE_WORKFLOW_STATUSES as readonly string[]).includes(to)) throw validation('حسم النزاع يتم بإصدار قرار رسمي فقط');
  await db.transaction(async (tx) => {
    const [d] = await tx.select().from(disputes).where(eq(disputes.id, disputeId)).for('update');
    if (!d) throw notFound('النزاع');
    if (!OPEN.includes(d.status)) throw invalidState('تم حسم هذا النزاع بالفعل');
    await transition(tx, actor, disputeMachine, d.id, d.status, to, note);
    await tx.update(disputes).set({ status: to, assignedTo: d.assignedTo ?? actor.userId }).where(eq(disputes.id, d.id));
    await audit(tx, actor, { action: 'dispute.status_changed', entityType: 'dispute', entityId: d.id, newValues: { status: to }, reason: note ?? null });
  });
}

/**
 * Assign an open dispute to a staff member who can work it. The console assigns to «me»; the Admin App may pick any
 * eligible colleague, so the assignee is checked here, server-side: an active staff account holding disputes.manage.
 */
export async function assignDispute(actor: Actor, disputeId: string, assigneeId: string) {
  requirePermission(actor, 'disputes.manage');
  await db.transaction(async (tx) => {
    const [d] = await tx.select().from(disputes).where(eq(disputes.id, disputeId)).for('update');
    if (!d) throw notFound('النزاع');
    if (!OPEN.includes(d.status)) throw invalidState('تم حسم هذا النزاع بالفعل');
    const [eligible] = await tx
      .select({ id: users.id })
      .from(users)
      .innerJoin(userRoles, eq(userRoles.userId, users.id))
      .innerJoin(rolePermissions, eq(rolePermissions.roleCode, userRoles.roleCode))
      .where(and(eq(users.id, assigneeId), eq(users.isStaff, true), eq(users.status, 'ACTIVE'), eq(rolePermissions.permission, 'disputes.manage')))
      .limit(1);
    if (!eligible) throw validation('لا يمكن إسناد النزاع لهذا الحساب: يجب أن يكون موظفًا نشطًا بصلاحية إدارة النزاعات');
    if (d.assignedTo === assigneeId) return; // idempotent: no duplicate audit row
    await tx.update(disputes).set({ assignedTo: assigneeId }).where(eq(disputes.id, disputeId));
    await audit(tx, actor, { action: 'dispute.assigned', entityType: 'dispute', entityId: disputeId, oldValues: { assigneeId: d.assignedTo }, newValues: { assigneeId } });
  });
}

export const decisionSchema = z.object({
  decision: z.enum(['FULL_REFUND', 'PARTIAL_REFUND', 'RETURN_REQUIRED', 'REPLACEMENT', 'RELEASE_TO_SELLER', 'REJECT_CLAIM']),
  amount: z.string().trim().optional().default(''),
  reasonCode: z.string().trim().min(3).max(60),
  note: z.string().trim().min(10, 'اكتب تسبيب القرار (10 أحرف على الأقل)').max(4000),
});

/**
 * Resolve a dispute. Financial outcomes only create refund records / ledger postings inside the
 * implemented manual workflow — no money is moved outside it.
 */
export async function resolveDispute(actor: Actor, disputeId: string, input: z.input<typeof decisionSchema>) {
  requirePermission(actor, 'disputes.manage');
  requireStepUp(actor); // the decision moves money (release / refund)
  const d = parse(decisionSchema, input);
  let amount: number | null = null;
  if (d.decision === 'PARTIAL_REFUND') {
    try {
      amount = parseEgp(d.amount);
    } catch {
      throw validation('حدد مبلغ الاسترداد الجزئي');
    }
  }
  return db.transaction(async (tx) => {
    const [dispute] = await tx.select().from(disputes).where(eq(disputes.id, disputeId)).for('update');
    if (!dispute) throw notFound('النزاع');
    if (!OPEN.includes(dispute.status)) throw invalidState('تم حسم هذا النزاع بالفعل');
    // Separation of duties: never decide a dispute you are a party to or whose store you belong to.
    if (actor.userId && (actor.userId === dispute.claimantUserId || actor.userId === dispute.respondentUserId)) throw forbidden('لا يمكنك الحكم في نزاع أنت طرف فيه');
    if (dispute.respondentSellerId) await assertNotSelfDealing(tx, actor, dispute.respondentSellerId);
    if (dispute.respondentSellerId) await (await import('@/server/modules/finance/holds')).lockSellerFunds(tx, dispute.respondentSellerId);
    if (dispute.dealId) {
      const [dl] = await tx.select({ buyerId: externalDeals.buyerId, sellerUserId: externalDeals.sellerUserId }).from(externalDeals).where(eq(externalDeals.id, dispute.dealId));
      if (dl && (dl.buyerId === actor.userId || dl.sellerUserId === actor.userId)) throw forbidden('لا يمكنك الحكم في نزاع أنت طرف فيه');
    }
    await transition(tx, actor, disputeMachine, dispute.id, dispute.status, 'RESOLVED', d.note);
    await tx
      .update(disputes)
      .set({ status: 'RESOLVED', decision: d.decision, decisionAmount: amount, decisionReasonCode: d.reasonCode, decisionNote: d.note, decidedBy: actor.userId, decidedAt: new Date() })
      .where(eq(disputes.id, dispute.id));

    if (dispute.sellerOrderId) await applyOrderDecision(tx, actor, dispute, d.decision, amount, d.note);
    else if (dispute.dealId) {
      const { applyDealDecision } = await import('@/server/modules/deals/service');
      await applyDealDecision(tx, actor, dispute.dealId, d.decision, amount, dispute.id, d.note);
    }
    await audit(tx, actor, { action: 'dispute.resolved', entityType: 'dispute', entityId: dispute.id, newValues: { decision: d.decision, amount, reasonCode: d.reasonCode }, reason: d.note });
    await notify(tx, {
      event: 'DISPUTE_RESOLVED',
      userIds: [dispute.claimantUserId, dispute.respondentUserId],
      vars: { dispute: dispute.number, decision: DECISION_LABELS[d.decision] },
      link: `/account/disputes/${dispute.id}`,
    });
  });
}

/** Wording lives in one place: `LABELS.disputeDecision` (src/lib/i18n/labels.ts). */
export const DECISION_LABELS = LABELS.disputeDecision as Record<DisputeDecision, string>;

async function applyOrderDecision(tx: DbOrTx, actor: Actor, dispute: Dispute, decision: DisputeDecision, amount: number | null, note: string) {
  const [so] = await tx.select().from(sellerOrders).where(eq(sellerOrders.id, dispute.sellerOrderId!)).for('update');
  const [order] = await tx.select().from(orders).where(eq(orders.id, so.orderId));
  const ret = dispute.returnId ? (await tx.select().from(returns).where(eq(returns.id, dispute.returnId)).for('update'))[0] : null;
  const { refundableOf } = await import('@/server/modules/finance/refunds');
  const left = await refundableOf(tx, so);
  const refundAmount = decision === 'FULL_REFUND' ? left.total : decision === 'PARTIAL_REFUND' ? amount! : 0;
  let createdReturnId: string | null = null;

  if (ret && ret.status === 'DISPUTED') {
    if (decision === 'FULL_REFUND' || decision === 'PARTIAL_REFUND') {
      await transition(tx, actor, returnMachine, ret.id, ret.status, 'APPROVED', note);
      const approved = { ...ret, status: 'APPROVED' as const };
      await tx.update(returns).set({ status: 'APPROVED' }).where(eq(returns.id, ret.id));
      await transition(tx, actor, returnMachine, ret.id, 'APPROVED', 'RECEIVED', 'قرار نزاع');
      await tx.update(returns).set({ status: 'RECEIVED' }).where(eq(returns.id, ret.id));
      // FULL_REFUND refunds the returned units (+ shipping); PARTIAL_REFUND refunds EXACTLY the decided amount.
      await acceptReturnRefundTx(tx, actor, { ...approved, status: 'RECEIVED' }, decision === 'PARTIAL_REFUND' ? { authorizedAmount: refundAmount, note } : { includeShipping: true, note });
    } else if (decision === 'RETURN_REQUIRED') {
      await transition(tx, actor, returnMachine, ret.id, ret.status, 'APPROVED', note);
      await tx.update(returns).set({ status: 'APPROVED' }).where(eq(returns.id, ret.id));
    } else if (decision === 'REJECT_CLAIM' || decision === 'RELEASE_TO_SELLER') {
      await transition(tx, actor, returnMachine, ret.id, ret.status, 'REJECTED', note);
      await tx.update(returns).set({ status: 'REJECTED', decisionReason: note }).where(eq(returns.id, ret.id));
    }
  } else if (decision === 'FULL_REFUND' && refundAmount > 0) {
    // Everything still refundable (units, shipping, buyer fee) — a REQUEST; money moves on Admin approval.
    await requestRefundTx(tx, actor, {
      sellerOrderId: so.id,
      sourceType: 'DISPUTE',
      sourceId: dispute.id,
      items: left.items.filter((i) => i.refundableQty > 0).map((i) => ({ orderItemId: i.item.id, quantity: i.refundableQty })),
      shippingAmount: left.shipping,
      buyerFeeRefund: left.buyerFee,
      sellerFeeReversal: left.sellerFee,
      reason: note,
    });
  } else if (decision === 'PARTIAL_REFUND' && refundAmount > 0) {
    // Compensation not tied to units: principal only; fee reversal proportional to the principal share.
    const sellerFee = Math.min(left.sellerFee, Math.round((left.sellerFee * refundAmount) / Math.max(1, left.principal)));
    // shippingAmount 0 explicitly: a published shipping rule must never inflate the decided amount.
    const refund = await requestRefundTx(tx, actor, { sellerOrderId: so.id, sourceType: 'DISPUTE', sourceId: dispute.id, principalAmount: refundAmount, shippingAmount: 0, buyerFeeRefund: 0, sellerFeeReversal: sellerFee, reason: note });
    if (refund.amount !== refundAmount) throw invalidState('مبلغ الاسترداد الناتج لا يطابق المبلغ المقرر في النزاع. لم يتم إنشاء أي استرداد');
  } else if (decision === 'RETURN_REQUIRED') {
    // Open an approved return for all remaining items so the normal return workflow takes over.
    const { orderItems } = await import('@/server/db/schema');
    const items = await tx.select().from(orderItems).where(eq(orderItems.sellerOrderId, so.id));
    const remaining = items.filter((i) => i.quantity - i.returnedQuantity > 0);
    if (remaining.length) {
      const [r] = await tx
        .insert(returns)
        .values({ orderId: order.id, sellerOrderId: so.id, sellerId: so.sellerId, customerId: order.customerId, status: 'APPROVED', reason: 'OTHER', description: `بقرار النزاع #${dispute.number}: ${note}`.slice(0, 2000), decisionReason: note })
        .returning();
      await tx.insert(returnItems).values(remaining.map((i) => ({ returnId: r.id, orderItemId: i.id, quantity: i.quantity - i.returnedQuantity })));
      createdReturnId = r.id;
    }
  }
  await settleDisputeHolds(tx, actor, { so, dispute, decision, ret, createdReturnId });
  // The dispute (the hold) is resolved by this decision. A decision in the seller's favour on a shipped,
  // not-yet-accepted order establishes the receipt basis; the funds still need an Admin release.
  if ((decision === 'RELEASE_TO_SELLER' || decision === 'REJECT_CLAIM') && (so.status === 'SHIPPED' || so.status === 'AWAITING_BUYER_RESPONSE')) {
    await transition(tx, actor, sellerOrderMachine, so.id, so.status, 'DELIVERED', note);
    const now = new Date();
    await tx.update(sellerOrders).set({ status: 'DELIVERED', receiptBasis: 'DISPUTE_DECISION', entitledAt: now, deliveredAt: so.deliveryEventAt ?? now }).where(eq(sellerOrders.id, so.id));
  }
}

/**
 * B2 (P0 #5): the decision settles ONLY this case's post-release holds.
 *  - refund decisions: the refund request already replaced the case hold with its exact seller liability
 *    (requestRefundTx → convertToRefundHold); anything left of this dispute is released;
 *  - seller-side / replacement decisions: this dispute's holds (and its rejected return's) are released;
 *  - RETURN_REQUIRED: the exposure continues with the return (a new return takes over the dispute's hold).
 * No money moves here: refund approval and transfer remain separate Maker/Checker steps.
 */
async function settleDisputeHolds(
  tx: DbOrTx,
  actor: Actor,
  c: { so: typeof sellerOrders.$inferSelect; dispute: Dispute; decision: DisputeDecision; ret: { id: string } | null; createdReturnId: string | null },
) {
  const holds = await import('@/server/modules/finance/holds');
  const why = `قرار النزاع #${c.dispute.number}`;
  if (c.decision === 'RETURN_REQUIRED') {
    if (c.ret) return; // the existing return carries the case (its holds stay active)
    if (c.createdReturnId) {
      await holds.closeCaseHolds(tx, actor, { disputeId: c.dispute.id }, 'CONVERTED', `${why}: إرجاع مطلوب`);
      await holds.openHold(tx, actor, { so: c.so, kind: 'RETURN', sourceId: c.createdReturnId, returnId: c.createdReturnId, requested: await holds.returnUnitsValue(tx, c.createdReturnId), reason: `${why}: إرجاع مطلوب` });
    }
    return;
  }
  const sellerSide = c.decision === 'REJECT_CLAIM' || c.decision === 'RELEASE_TO_SELLER';
  await holds.releaseCaseHolds(tx, actor, { disputeId: c.dispute.id, returnId: sellerSide && c.ret ? c.ret.id : null }, why);
}

/**
 * Administrative archival of a dispute that already has a formal decision (RESOLVED → CLOSED). No financial
 * effect; an open dispute (a hold) cannot be closed — it must be decided through resolveDispute.
 */
export async function closeDispute(actor: Actor, disputeId: string) {
  requirePermission(actor, 'disputes.manage');
  await db.transaction(async (tx) => {
    const [d] = await tx.select().from(disputes).where(eq(disputes.id, disputeId)).for('update');
    if (!d) throw notFound('النزاع');
    if (d.status === 'CLOSED') return;
    if (d.status !== 'RESOLVED' || !d.decision || !d.decidedAt) throw invalidState('لا يمكن إغلاق نزاع بدون قرار رسمي. أصدر القرار أولاً');
    await transition(tx, actor, disputeMachine, d.id, d.status, 'CLOSED');
    await tx.update(disputes).set({ status: 'CLOSED' }).where(eq(disputes.id, d.id));
    await audit(tx, actor, { action: 'dispute.closed', entityType: 'dispute', entityId: d.id, oldValues: { status: d.status }, newValues: { status: 'CLOSED', financialEffect: false } });
  });
}

export async function disputeGraph(actor: Actor, disputeId: string) {
  const [d] = await db.select().from(disputes).where(eq(disputes.id, disputeId));
  if (!d) throw notFound('النزاع');
  const role = partyRole(actor, d);
  if (!role) throw forbidden();
  const msgs = await db
    .select({ m: disputeMessages, author: users.fullName })
    .from(disputeMessages)
    .innerJoin(users, eq(users.id, disputeMessages.authorUserId))
    .where(eq(disputeMessages.disputeId, d.id))
    .orderBy(asc(disputeMessages.createdAt));
  const evidence = await db.select().from(disputeEvidence).where(eq(disputeEvidence.disputeId, d.id));
  return { dispute: d, role, messages: msgs.filter((x) => role === 'ADMIN' || !x.m.isInternal), evidence };
}

export async function disputesForUser(userId: string) {
  return db
    .select()
    .from(disputes)
    .where(inArray(disputes.id, db.select({ id: disputes.id }).from(disputes).where(eq(disputes.claimantUserId, userId))))
    .orderBy(desc(disputes.createdAt));
}

export async function disputesAsRespondent(userId: string) {
  return db.select().from(disputes).where(eq(disputes.respondentUserId, userId)).orderBy(desc(disputes.createdAt));
}

export { requireReason };
