import { and, asc, desc, eq, inArray, ne, sql } from 'drizzle-orm';
import { z } from 'zod';
import { PAYMENT_METHOD_CODES, dealMachine, orderMachine, paymentMachine, sellerOrderMachine } from '@/domain/machines';
import { audit } from '@/server/audit/audit';
import { requirePermission, requireUser, type Actor, requireStepUp } from '@/server/core/actor';
import { forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { parseEgp } from '@/server/core/money';
import { db, type DbOrTx } from '@/server/db/client';
import { codRemittanceShortfalls,
  externalDeals,
  inventoryReservations,
  orderItems,
  orders,
  paymentDestinations,
  paymentMethods,
  paymentSubmissions,
  payments,
  sellerOrders,
  sellers,
  users,
} from '@/server/db/schema';
import { commitReservation } from '@/server/modules/catalog/inventory';
import { postSellerOrderPayment } from '@/server/modules/finance/postings';
import { postEntry } from '@/server/modules/finance/ledger';
import { notify } from '@/server/modules/notifications/notify';
import { storeUpload } from '@/server/storage/uploads';
import { parse, requireReason, transition } from '../_shared';
import { getSetting, realMoneyEnabled } from '@/server/modules/settings';
import { grantApproval } from '@/server/modules/finance/approvals';
import { assertNotPaused } from '@/server/modules/finance/controls';
import { formatEGP } from '@/lib/format';
import { enforce } from '@/server/auth/rate-limit';

export type Payment = typeof payments.$inferSelect;

export const proofSchema = z.object({
  reference: z.string().trim().max(100).optional().default(''),
  claimedAmount: z.string().trim().min(1, 'اكتب المبلغ المحوّل'),
  payerName: z.string().trim().max(120).optional().default(''),
  notes: z.string().trim().max(1000).optional().default(''),
  clientKey: z.string().min(8).max(100),
});

/**
 * Customer uploads payment proof. This NEVER marks anything paid — it only queues the payment
 * for verification by authorized EDMN staff.
 * Idempotent per clientKey; a second, different submission while one is under review is refused.
 */
export async function submitProof(actor: Actor, paymentId: string, input: z.input<typeof proofSchema>, proof: { data: Buffer; name: string } | null) {
  const userId = requireUser(actor);
  const d = parse(proofSchema, input);
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'PAYMENT_SUBMISSION');
  await enforce(`proof:${userId}`, 10, 3600);
  let claimed: number;
  try {
    claimed = parseEgp(d.claimedAmount);
    if (!(claimed > 0)) throw new Error('non-positive');
  } catch {
    throw validation('المبلغ غير صحيح', { claimedAmount: ['المبلغ غير صحيح'] });
  }
  return db.transaction(async (tx) => {
    const [p] = await tx.select().from(payments).where(eq(payments.id, paymentId)).for('update');
    if (!p) throw notFound('عملية الدفع');
    if (p.payerUserId !== userId) throw forbidden();
    const [same] = await tx.select().from(paymentSubmissions).where(and(eq(paymentSubmissions.paymentId, p.id), eq(paymentSubmissions.clientKey, d.clientKey)));
    if (same) return { submission: same, created: false };
    if (p.status === 'PAYMENT_SUBMITTED' || p.status === 'UNDER_REVIEW') throw invalidState('إثبات الدفع للطلب ده وصلنا وهو قيد المراجعة');
    if (p.status !== 'AWAITING_PAYMENT' && p.status !== 'REJECTED') throw invalidState('مينفعش ترفع إثبات دفع للطلب ده دلوقتي');
    if (p.dueAt < new Date() && p.status === 'AWAITING_PAYMENT') throw invalidState('مهلة الدفع للطلب ده خلصت');
    if (!proof) throw validation('ارفع صورة أو ملف إثبات الدفع', { proof: ['مطلوب'] });
    // Daily cap per customer (Cairo calendar day) over receipts uploaded (SUBMITTED) or confirmed (ACCEPTED).
    // Rejected proofs stop counting, so a refused upload never blocks a corrected one.
    const dailyLimit = await getSetting('payments.dailyReceiptLimit', tx);
    const [{ total }] = await tx
      .select({ total: sql<string>`coalesce(sum(${paymentSubmissions.claimedAmount}), 0)::text` })
      .from(paymentSubmissions)
      .innerJoin(payments, eq(payments.id, paymentSubmissions.paymentId))
      .where(
        and(
          eq(payments.payerUserId, userId),
          inArray(paymentSubmissions.status, ['SUBMITTED', 'ACCEPTED']),
          sql`(${paymentSubmissions.createdAt} at time zone 'Africa/Cairo')::date = (now() at time zone 'Africa/Cairo')::date`,
        ),
      );
    if (Number(total) + claimed > dailyLimit) {
      throw validation(`وصلت للحد الأقصى اليومي لإيصالات الدفع (${formatEGP(dailyLimit)}). مينفعش ترفع إيصال جديد قبل بكرة بتوقيت القاهرة`);
    }
    const file = await storeUpload(tx, actor, { purpose: 'PAYMENT_PROOF', data: proof.data, originalName: proof.name });
    const [sub] = await tx
      .insert(paymentSubmissions)
      .values({
        paymentId: p.id,
        submittedBy: userId,
        proofFileId: file.id,
        proofSha256: file.sourceSha256,
        reference: d.reference || null,
        claimedAmount: claimed,
        payerName: d.payerName || null,
        notes: d.notes || null,
        clientKey: d.clientKey,
      })
      .returning();
    await transition(tx, actor, paymentMachine, p.id, p.status, 'PAYMENT_SUBMITTED');
    await tx.update(payments).set({ status: 'PAYMENT_SUBMITTED' }).where(eq(payments.id, p.id));
    if (p.orderId) {
      await moveOrderTo(tx, actor, p.orderId, 'PAYMENT_UNDER_REVIEW');
      const [o] = await tx.select({ number: orders.number }).from(orders).where(eq(orders.id, p.orderId));
      await notify(tx, { event: 'PAYMENT_SUBMITTED', userIds: [userId], vars: { order: o.number }, link: `/account/orders/${p.orderId}` });
    } else if (p.dealId) {
      const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, p.dealId)).for('update');
      await transition(tx, actor, dealMachine, deal.id, deal.status, 'PAYMENT_UNDER_REVIEW');
      await tx.update(externalDeals).set({ status: 'PAYMENT_UNDER_REVIEW' }).where(eq(externalDeals.id, deal.id));
    }
    await audit(tx, actor, { action: 'payment.proof_submitted', entityType: 'payment', entityId: p.id, newValues: { submissionId: sub.id, claimedAmount: claimed, reference: d.reference } });
    return { submission: sub, created: true };
  });
}

export async function moveOrderTo(tx: DbOrTx, actor: Actor, orderId: string, to: 'PAYMENT_UNDER_REVIEW' | 'PENDING_PAYMENT' | 'PAID', reason?: string) {
  const [o] = await tx.select().from(orders).where(eq(orders.id, orderId)).for('update');
  if (o.status !== to) {
    await transition(tx, actor, orderMachine, o.id, o.status, to, reason);
    await tx.update(orders).set({ status: to, ...(to === 'PAID' ? { paidAt: new Date() } : {}) }).where(eq(orders.id, o.id));
    // PKG-PROMO-01: the coupon reservation becomes an actual redemption when the order is paid.
    if (to === 'PAID') {
      const { markRedemptionApplied } = await import('@/server/modules/promo/coupons');
      await markRedemptionApplied(tx, orderId);
    }
  }
  const sos = await tx.select().from(sellerOrders).where(and(eq(sellerOrders.orderId, orderId), ne(sellerOrders.status, 'CANCELLED'))).for('update');
  for (const so of sos) {
    if (so.status === to) continue;
    await transition(tx, actor, sellerOrderMachine, so.id, so.status, to, reason);
    await tx.update(sellerOrders).set({ status: to, ...(to === 'PAID' ? { paidAt: new Date() } : {}) }).where(eq(sellerOrders.id, so.id));
  }
  return { order: o, sellerOrders: sos };
}

export async function startReview(actor: Actor, paymentId: string) {
  requirePermission(actor, 'payments.verify');
  await db.transaction(async (tx) => {
    const [p] = await tx.select().from(payments).where(eq(payments.id, paymentId)).for('update');
    if (!p) throw notFound('عملية الدفع');
    // The reviewer is the Maker of the later confirmation: it can never be confirmed by the same person.
    if (p.status === 'UNDER_REVIEW' && p.reviewStartedBy) return;
    if (p.status !== 'PAYMENT_SUBMITTED' && p.status !== 'UNDER_REVIEW') return;
    if (p.status === 'PAYMENT_SUBMITTED') await transition(tx, actor, paymentMachine, p.id, p.status, 'UNDER_REVIEW');
    await tx.update(payments).set({ status: 'UNDER_REVIEW', reviewStartedBy: actor.userId }).where(eq(payments.id, p.id));
    await audit(tx, actor, { action: 'payment.review_started', entityType: 'payment', entityId: p.id });
  });
}

/**
 * ConfirmPayment — authorization-protected, transactional, idempotent, audited.
 * The payment row is locked FOR UPDATE; a double-click / retry finds it CONFIRMED and returns
 * without re-posting. Ledger entries additionally carry unique idempotency keys.
 */
export async function confirmPayment(actor: Actor, paymentId: string, submissionId: string, note?: string | null, expectedAmount?: number) {
  requirePermission(actor, 'payments.verify');
  requireStepUp(actor); // confirming a payment creates seller liabilities in the ledger
  return db.transaction(async (tx) => {
    const [p] = await tx.select().from(payments).where(eq(payments.id, paymentId)).for('update');
    if (!p) throw notFound('عملية الدفع');
    if (p.status === 'CONFIRMED') return { alreadyConfirmed: true };
    await assertNotPaused(tx, 'killswitch.paymentConfirmation');
    if (p.currency !== 'EGP') throw invalidState('عملة غير مدعومة');
    if (expectedAmount !== undefined && expectedAmount !== p.amountDue) throw invalidState('المبلغ تغيّر بعد فتح الصفحة. راجع المبلغ واعتمد تاني');
    // Two-person rule: a staff reviewer must have started the review first…
    if (p.status !== 'UNDER_REVIEW') throw invalidState('تأكيد الدفع يتطلب أن يبدأ المراجعة موظف آخر أولاً (بدء المراجعة)');
    if (!p.reviewStartedBy) throw invalidState('تأكيد الدفع يتطلب أن يبدأ المراجعة موظف آخر أولاً (بدء المراجعة)');
    const [sub] = await tx.select().from(paymentSubmissions).where(eq(paymentSubmissions.id, submissionId)).for('update');
    if (!sub || sub.paymentId !== p.id || sub.status !== 'SUBMITTED') throw invalidState('إثبات الدفع المحدد غير صالح للتأكيد');
    // The amount the buyer declares must equal the amount due; a different transfer needs a new proof.
    if (sub.claimedAmount !== p.amountDue) throw invalidState('المبلغ المحوَّل المعلن لا يطابق المبلغ المطلوب. اطلب إثباتاً جديداً بالمبلغ الصحيح');
    // Separation of duties: staff can never confirm a payment they made or one that pays their own store.
    if (p.payerUserId === actor.userId) throw forbidden('لا يمكنك تأكيد دفعة قمت بها بنفسك');
    // …and the confirmer can never be the reviewer who started the review (also enforced by DB CHECK).
    if (p.reviewStartedBy === actor.userId) throw forbidden('تأكيد الدفع يتطلب شخصين: من بدأ المراجعة لا يمكنه تأكيد الدفع');
    await assertNotSelfDealingOnPayment(tx, actor, p);
    // Pilot safety: a payment made while real money was off can never be confirmed after go-live.
    if (p.isTest && (await realMoneyEnabled(tx))) throw invalidState('هذه دفعة تجريبية (TEST) ولا يمكن تأكيدها بعد تفعيل الأموال الحقيقية');

    // PKG-PROMO-01: a platform-funded coupon discount is posted as MARKETING_DISCOUNTS expense inside
    // the same payment entry, so the approval must cover amountDue + the order's platform discount.
    let approvalAmount = p.amountDue;
    if (p.orderId) {
      const [d] = (await tx.execute(sql`select coalesce(sum(platform_discount_total), 0)::int as d from seller_orders where order_id = ${p.orderId}`)).rows as { d: number }[];
      approvalAmount += Number(d.d);
    }
    // One operation-specific approval: this payment, this exact amount, this proof.
    const approval = await grantApproval(tx, actor, {
      action: p.orderId ? 'PAYMENT_CONFIRMATION' : 'DEAL_PAYMENT_CONFIRMATION',
      entityType: 'payment',
      entityId: p.id,
      amount: approvalAmount,
      economicVersion: `amount:${approvalAmount}:submission:${sub.id}`,
      reason: note?.trim() || 'تأكيد استلام التحويل بعد مراجعة الإثبات',
      idempotencyKey: `payment-confirmation:${p.id}`,
      // Maker = the reviewer who started the review; the Checker is this confirmer (DB-enforced different).
      dualControl: { requestedBy: p.reviewStartedBy },
    });
    await transition(tx, actor, paymentMachine, p.id, p.status, 'CONFIRMED', note);
    await tx.update(payments).set({ status: 'CONFIRMED', confirmedAt: new Date(), confirmedBy: actor.userId, confirmedAmount: p.amountDue }).where(eq(payments.id, p.id));
    await tx.update(paymentSubmissions).set({ status: 'ACCEPTED', reviewedBy: actor.userId, reviewedAt: new Date(), reviewReason: note ?? null }).where(eq(paymentSubmissions.id, sub.id));
    await confirmPaymentInternal(tx, actor, p, approval.id);
    await audit(tx, actor, {
      action: 'payment.confirmed',
      entityType: 'payment',
      entityId: p.id,
      oldValues: { status: p.status },
      newValues: { status: 'CONFIRMED', amount: p.amountDue, claimedAmount: sub.claimedAmount, submissionId: sub.id, approvalId: approval.id },
      reason: note ?? null,
    });
    return { alreadyConfirmed: false };
  });
}

/** COD order's payment row (locked in the caller's transaction), or null for prepaid orders. */
export async function codPaymentOf(tx: DbOrTx, orderId: string) {
  const [p] = await tx.select().from(payments).where(and(eq(payments.orderId, orderId), eq(payments.method, 'COD'))).for('update');
  return p ?? null;
}

/**
 * Cash collected at handover: the COD payment moves COD_PENDING → COD_COLLECTED (idempotent).
 * Called wherever a sub-order reaches DELIVERED (buyer confirmation or entitlement timeout).
 */
export async function markCodCollected(tx: DbOrTx, actor: Actor, orderId: string) {
  const p = await codPaymentOf(tx, orderId);
  if (!p || p.status !== 'COD_PENDING') return;
  await transition(tx, actor, paymentMachine, p.id, 'COD_PENDING', 'COD_COLLECTED', 'حصّل المندوب المبلغ نقدًا عند التسليم');
  await tx.update(payments).set({ status: 'COD_COLLECTED' }).where(eq(payments.id, p.id));
  await audit(tx, actor, { action: 'payment.cod_collected', entityType: 'payment', entityId: p.id, newValues: { status: 'COD_COLLECTED', amountDue: p.amountDue } });
}

/** COD refusal/cancellation before any collection: void the pending COD payment (idempotent). */
export async function cancelCodPaymentIfUncollected(tx: DbOrTx, actor: Actor, orderId: string, why: string) {
  const p = await codPaymentOf(tx, orderId);
  if (!p || p.status !== 'COD_PENDING') return;
  await transition(tx, actor, paymentMachine, p.id, 'COD_PENDING', 'CANCELLED', why);
  await tx.update(payments).set({ status: 'CANCELLED' }).where(eq(payments.id, p.id));
  await audit(tx, actor, { action: 'payment.cod_cancelled', entityType: 'payment', entityId: p.id, newValues: { status: 'CANCELLED' }, reason: why });
}

/**
 * Staff record the courier company's cash remittance for a COD order (Checker step of the universal
 * two-person rule): a Maker opens a COD_REMITTANCE movement request for the exact expected amount, a
 * DIFFERENT staff member (payments.verify + fresh 2FA) executes this. One journal entry per order:
 * cash in, each delivered sub-order's seller pending (minus EDMN commission, deferred), fees + COD fee
 * deferred. The seller payout afterwards is the existing release-after-return-period flow, unchanged.
 * A sub-order the customer refused contributes nothing (no cash was collected for it).
 */
export async function recordCodRemittance(actor: Actor, paymentId: string, input: { reason: string; actualAmount: number; statementRef: string }) {
  requirePermission(actor, 'payments.verify');
  requireStepUp(actor);
  const why = requireReason(input.reason);
  // COD-02: the actual amount is read from the courier company's statement, not assumed.
  if (!Number.isSafeInteger(input.actualAmount) || input.actualAmount < 0) throw validation('مبلغ الكشف غير صحيح');
  const statementRef = input.statementRef?.trim();
  if (!statementRef || statementRef.length < 3) throw validation('اكتب مرجع كشف شركة الشحن');
  return db.transaction(async (tx) => {
    const [p] = await tx.select().from(payments).where(eq(payments.id, paymentId)).for('update');
    if (!p) throw notFound('الدفعة');
    if (p.method !== 'COD') throw validation('تحصيل شركة الشحن خاص بطلبات الدفع عند الاستلام فقط');
    if (p.status === 'CONFIRMED') return { alreadyConfirmed: true, shortfall: 0 };
    if (p.status !== 'COD_COLLECTED') throw invalidState('التحصيل يُسجَّل بعد تسليم الطلب وتحصيل المندوب للمبلغ');
    if (!p.orderId) throw invalidState('الدفعة غير مرتبطة بطلب');
    const [order] = await tx.select().from(orders).where(eq(orders.id, p.orderId)).for('update');
    if (!order) throw notFound('الطلب');
    const sos = await tx.select().from(sellerOrders).where(eq(sellerOrders.orderId, order.id)).for('update');
    if (!sos.length) throw invalidState('لا توجد طلبات فرعية');
    if (!sos.every((x) => ['DELIVERED', 'COMPLETED', 'DELIVERY_FAILED', 'CANCELLED'].includes(x.status)))
      throw invalidState('لا يمكن تسجيل التحصيل قبل ما كل شحنات الطلب تتسلّم أو تترفض');
    const delivered = sos.filter((x) => x.status === 'DELIVERED' || x.status === 'COMPLETED');
    if (!delivered.length) throw invalidState('مفيش شحنة اتسلمت — مفيش تحصيل مستحق');
    const expected = delivered.reduce((a, x) => a + x.grossTotal, 0) + (order.codFee ?? 0);
    // COD-02: the statement may remit LESS than collected. More than expected is a statement/entry mismatch — reject it.
    if (input.actualAmount > expected) throw validation('مبلغ الكشف أكبر من المستحق — راجع كشف شركة الشحن قبل التسجيل');
    const shortfall = expected - input.actualAmount;
    const { takeMovementRequest, completeMovementRequest } = await import('@/server/modules/finance/movements');
    const mreq = await takeMovementRequest(tx, actor, 'COD_REMITTANCE', p.id, expected);
    const approval = await grantApproval(tx, actor, {
      dualControl: { requestedBy: mreq.requestedBy },
      action: 'COD_REMITTANCE',
      entityType: 'payment',
      entityId: p.id,
      amount: expected + delivered.reduce((a, x) => a + x.platformDiscountTotal, 0), // PKG-PROMO-01: the entry also posts the marketing expense
      economicVersion: `cod-remit:${p.id}:${expected}`,
      reason: why,
      idempotencyKey: `cod-remit:${p.id}`,
    });
    const sellerSum = delivered.reduce((a, x) => a + x.sellerNet, 0);
    // PKG-PROMO-01: the platform-funded coupon discount is marketing expense, never netted against
    // fees. sellerNet already makes the seller whole for it, so the expense balances the entry.
    const platformDiscount = delivered.reduce((a, x) => a + x.platformDiscountTotal, 0);
    const deferred = expected - sellerSum + platformDiscount;
    await postEntry(tx, actor, {
      entryType: 'COD_REMITTANCE',
      sourceType: 'payment',
      sourceId: p.id,
      idempotencyKey: `cod-remit:${p.id}`,
      description: `تحصيل شركة الشحن نقدًا لطلب الدفع عند الاستلام ${order.number}`,
      approvalId: approval.id,
      lines: [
        { account: { code: 'PLATFORM_CASH' }, debit: input.actualAmount, memo: `cash actually remitted per courier statement ${statementRef}` },
        ...(shortfall > 0 ? [{ account: { code: 'COD_SHORTAGE_RECEIVABLE' as const }, debit: shortfall, memo: `courier shortfall still owed, statement ${statementRef}` }] : []),
        ...(platformDiscount > 0 ? [{ account: { code: 'MARKETING_DISCOUNTS' as const }, debit: platformDiscount, memo: 'platform-funded coupon discount (marketing expense)' }] : []),
        ...delivered.map((x) => ({ account: { code: 'SELLER_PENDING' as const, sellerId: x.sellerId }, credit: x.sellerNet, memo: `seller payable (pending) ${order.number}-${x.suffix}` })),
        ...(deferred > 0 ? [{ account: { code: 'COMMISSION_DEFERRED' as const }, credit: deferred, memo: 'EDMN fees + COD fee (deferred)' }] : []),
      ],
    });
    await transition(tx, actor, paymentMachine, p.id, p.status, 'CONFIRMED', why);
    // The two-person rule for COD is the movement request: the Maker stands in reviewStartedBy so the
    // DB CHECK (confirmer ≠ reviewer) keeps its teeth without any special case.
    await tx.update(payments).set({ status: 'CONFIRMED', reviewStartedBy: mreq.requestedBy, confirmedBy: actor.userId, confirmedAt: new Date() }).where(eq(payments.id, p.id));
    if (shortfall > 0) {
      // The platform (not the sellers) carries the courier's shortfall; it stays OPEN for review until recovered or written off.
      await tx.insert(codRemittanceShortfalls).values({ paymentId: p.id, expectedAmount: expected, actualAmount: input.actualAmount, shortfallAmount: shortfall, statementRef, createdBy: actor.userId });
    }
    await completeMovementRequest(tx, actor, mreq, approval.id);
    await audit(tx, actor, {
      action: 'payment.cod_remittance_recorded',
      entityType: 'payment',
      entityId: p.id,
      oldValues: { status: p.status },
      newValues: { status: 'CONFIRMED', amount: expected, actualAmount: input.actualAmount, shortfall, statementRef, approvalId: approval.id, deliveredSellerOrders: delivered.map((x) => x.id) },
      reason: why,
    });
    await notify(tx, { event: 'PAYMENT_CONFIRMED', userIds: [p.payerUserId], vars: { order: order.number }, link: `/account/orders/${order.id}`, dedupeKey: `payment:${p.id}:confirmed` });
    return { alreadyConfirmed: false, approvalId: approval.id, amount: expected, actualAmount: input.actualAmount, shortfall };
  });
}

/**
 * COD-02 — settle an OPEN courier shortfall. The resolution comes from the Maker's movement request
 * (params.mode): RECOVERED = the courier paid the gap later (cash in), WRITTEN_OFF = expense. Two-person,
 * like every financial movement.
 */
export async function resolveCodShortfall(actor: Actor, shortfallId: string, input: { reason: string }) {
  requirePermission(actor, 'payments.verify');
  requireStepUp(actor);
  const why = requireReason(input.reason);
  return db.transaction(async (tx) => {
    const [sf] = await tx.select().from(codRemittanceShortfalls).where(eq(codRemittanceShortfalls.id, shortfallId)).for('update');
    if (!sf) throw notFound('العجز');
    if (sf.status === 'RESOLVED') return { alreadyResolved: true };
    const { takeMovementRequest, completeMovementRequest } = await import('@/server/modules/finance/movements');
    const mreq = await takeMovementRequest(tx, actor, 'COD_SHORTAGE_RESOLUTION', sf.id, sf.shortfallAmount);
    const mode = (mreq.params as Record<string, unknown> | null)?.mode;
    if (mode !== 'RECOVERED' && mode !== 'WRITTEN_OFF') throw invalidState('طلب التسوية لا يحدد طريقة صحيحة (استرداد أو شطب)');
    // Write-off (expense) needs finance.release on the approver too; the requester was checked in requestMovement.
    if (mode === 'WRITTEN_OFF') requirePermission(actor, 'finance.release');
    const approval = await grantApproval(tx, actor, {
      dualControl: { requestedBy: mreq.requestedBy },
      action: 'COD_SHORTAGE_RESOLUTION',
      entityType: 'cod_remittance_shortfall',
      entityId: sf.id,
      amount: sf.shortfallAmount,
      economicVersion: `cod-shortfall:${sf.id}:${sf.status}`,
      reason: why,
      idempotencyKey: `cod-shortfall-resolve:${sf.id}`,
    });
    await postEntry(tx, actor, {
      entryType: 'COD_SHORTAGE_RESOLUTION',
      sourceType: 'cod_remittance_shortfall',
      sourceId: sf.id,
      idempotencyKey: `cod-shortfall-resolve:${sf.id}`,
      description: mode === 'RECOVERED' ? `استرداد عجز تحصيل شركة الشحن (كشف ${sf.statementRef})` : `شطب عجز تحصيل شركة الشحن كمصروف (كشف ${sf.statementRef})`,
      approvalId: approval.id,
      lines:
        mode === 'RECOVERED'
          ? [
              { account: { code: 'PLATFORM_CASH' }, debit: sf.shortfallAmount, memo: 'courier paid the shortfall later' },
              { account: { code: 'COD_SHORTAGE_RECEIVABLE' }, credit: sf.shortfallAmount, memo: 'shortfall settled' },
            ]
          : [
              { account: { code: 'ADJUSTMENTS_EXPENSE' }, debit: sf.shortfallAmount, memo: 'shortfall written off' },
              { account: { code: 'COD_SHORTAGE_RECEIVABLE' }, credit: sf.shortfallAmount, memo: 'shortfall settled' },
            ],
    });
    await tx
      .update(codRemittanceShortfalls)
      .set({ status: 'RESOLVED', resolution: mode, resolutionReason: why, resolvedBy: actor.userId, resolvedAt: new Date() })
      .where(eq(codRemittanceShortfalls.id, sf.id));
    await completeMovementRequest(tx, actor, mreq, approval.id);
    await audit(tx, actor, {
      action: 'payment.cod_shortfall_resolved',
      entityType: 'cod_remittance_shortfall',
      entityId: sf.id,
      oldValues: { status: sf.status },
      newValues: { status: 'RESOLVED', resolution: mode, amount: sf.shortfallAmount, approvalId: approval.id },
      reason: why,
    });
    return { alreadyResolved: false, resolution: mode, approvalId: approval.id };
  });
}

/**
 * Shared post-confirmation effects. Always executes an Admin approval: a provider callback or
 * reconciliation suggestion is evidence only and can never call this on its own.
 */
export async function confirmPaymentInternal(tx: DbOrTx, actor: Actor, p: Payment, approvalId: string) {
  if (p.orderId) {
    const { order, sellerOrders: sos } = await moveOrderTo(tx, actor, p.orderId, 'PAID');
    for (const so of sos) {
      const items = await tx.select({ id: orderItems.id }).from(orderItems).where(eq(orderItems.sellerOrderId, so.id));
      for (const it of items) {
        const [r] = await tx.select().from(inventoryReservations).where(eq(inventoryReservations.orderItemId, it.id));
        if (!r || r.status === 'RELEASED' || r.status === 'EXPIRED') {
          // Reservation was released (should not happen for submitted proofs) — fail loudly rather than oversell.
          throw invalidState('انتهى حجز المخزون لهذا الطلب. راجع توفر المنتجات قبل التأكيد');
        }
        await commitReservation(tx, it.id);
      }
      await postSellerOrderPayment(tx, actor, p.id, so, approvalId);
      // Fulfilment SLAs start at payment confirmation (operational flags only).
      const confirmHours = await getSetting('sla.sellerConfirmHours', tx);
      const grace = await getSetting('sla.shipGraceDays', tx);
      const now = Date.now();
      await tx
        .update(sellerOrders)
        .set({
          sellerResponseDueAt: new Date(now + confirmHours * 3600_000),
          shipByDueAt: new Date(now + ((so.processingDays ?? 2) + grace) * 86400_000),
        })
        .where(eq(sellerOrders.id, so.id));
      const [s] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, so.sellerId));
      await notify(tx, { event: 'SELLER_NEW_ORDER', userIds: [s.ownerUserId], vars: { order: `${order.number}-${so.suffix}`, amount: formatEGP(so.grossTotal) }, link: `/seller/orders/${so.id}`, dedupeKey: `so:${so.id}:paid` });
    }
    await notify(tx, { event: 'PAYMENT_CONFIRMED', userIds: [p.payerUserId], vars: { order: order.number }, link: `/account/orders/${order.id}`, dedupeKey: `payment:${p.id}:confirmed` });
    // A buyer who asked to cancel while the proof was under review keeps that right: cancelled now,
    // with a refund OBLIGATION (request) for the confirmed money — never silently dropped.
    const { applyPendingBuyerCancellation } = await import('@/server/modules/commerce/fulfilment');
    for (const so of sos) await applyPendingBuyerCancellation(tx, actor, so.id);
  } else if (p.dealId) {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, p.dealId)).for('update');
    await transition(tx, actor, dealMachine, deal.id, deal.status, 'ACTIVE');
    await tx.update(externalDeals).set({ status: 'ACTIVE', activatedAt: new Date() }).where(eq(externalDeals.id, deal.id));
    await postEntry(tx, actor, {
      entryType: 'DEAL_PAYMENT',
      sourceType: 'external_deal',
      sourceId: deal.id,
      idempotencyKey: `payment:${p.id}:deal:${deal.id}`,
      description: `تأكيد دفع الصفقة المحمية #${deal.number}`,
      approvalId,
      lines: [
        { account: { code: 'PLATFORM_CASH' }, debit: p.amountDue },
        { account: { code: 'DEAL_FUNDS_HELD' }, credit: p.amountDue },
      ],
    });
    await notify(tx, { event: 'EXTERNAL_DEAL_ACTIVE', userIds: [deal.buyerId, deal.sellerUserId], vars: { deal: deal.number }, link: `/account/deals/${deal.id}` });
  }
}

/** RejectPayment / RequestNewProof — customer may resubmit; the payment window is extended by 24h. */
export async function rejectPayment(actor: Actor, paymentId: string, submissionId: string, reason: string, requestNewProof = false) {
  requirePermission(actor, 'payments.verify');
  const why = requireReason(reason);
  await db.transaction(async (tx) => {
    const [p] = await tx.select().from(payments).where(eq(payments.id, paymentId)).for('update');
    if (!p) throw notFound('عملية الدفع');
    if (p.status !== 'PAYMENT_SUBMITTED' && p.status !== 'UNDER_REVIEW') throw invalidState('لا يوجد إثبات دفع قيد المراجعة');
    const [sub] = await tx.select().from(paymentSubmissions).where(eq(paymentSubmissions.id, submissionId)).for('update');
    if (!sub || sub.paymentId !== p.id || sub.status !== 'SUBMITTED') throw invalidState('إثبات الدفع المحدد غير صالح');
    await transition(tx, actor, paymentMachine, p.id, p.status, 'REJECTED', why);
    const newDue = new Date(Math.max(p.dueAt.getTime(), Date.now() + 24 * 3600_000));
    await tx.update(payments).set({ status: 'REJECTED', dueAt: newDue }).where(eq(payments.id, p.id));
    await tx
      .update(paymentSubmissions)
      .set({ status: requestNewProof ? 'NEW_PROOF_REQUESTED' : 'REJECTED', reviewedBy: actor.userId, reviewedAt: new Date(), reviewReason: why })
      .where(eq(paymentSubmissions.id, sub.id));
    let label = '';
    if (p.orderId) {
      const { order, sellerOrders: sos } = await moveOrderTo(tx, actor, p.orderId, 'PENDING_PAYMENT', why);
      await tx.update(orders).set({ paymentDueAt: newDue }).where(eq(orders.id, order.id));
      for (const so of sos) {
        const items = await tx.select({ id: orderItems.id }).from(orderItems).where(eq(orderItems.sellerOrderId, so.id));
        for (const it of items) {
          await tx.update(inventoryReservations).set({ expiresAt: newDue }).where(and(eq(inventoryReservations.orderItemId, it.id), eq(inventoryReservations.status, 'ACTIVE')));
        }
      }
      label = String(order.number);
    } else if (p.dealId) {
      const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, p.dealId)).for('update');
      await transition(tx, actor, dealMachine, deal.id, deal.status, 'PAYMENT_PENDING', why);
      await tx.update(externalDeals).set({ status: 'PAYMENT_PENDING' }).where(eq(externalDeals.id, deal.id));
      label = `صفقة ${deal.number}`;
    }
    await audit(tx, actor, { action: requestNewProof ? 'payment.new_proof_requested' : 'payment.rejected', entityType: 'payment', entityId: p.id, newValues: { submissionId }, reason: why });
    await notify(tx, {
      event: 'PAYMENT_REJECTED',
      userIds: [p.payerUserId],
      vars: { order: label, reason: why },
      link: p.orderId ? `/account/orders/${p.orderId}` : `/account/deals/${p.dealId}`,
    });
  });
}

/* ───────── Admin: payment methods & destinations ───────── */

export const destinationSchema = z.object({
  methodCode: z.enum(PAYMENT_METHOD_CODES),
  label: z.string().trim().min(2).max(100),
  details: z.record(z.string(), z.string().trim().max(200)),
  instructionsAr: z.string().trim().max(1000).optional().default(''),
  isEnabled: z.boolean(),
  /** TEST destinations carry no real account data and are labelled "NOT FOR REAL MONEY" to buyers. */
  isTest: z.boolean().default(true),
  sortOrder: z.number().int().min(0).max(1000).default(0),
});

export async function saveDestination(actor: Actor, id: string | null, input: z.input<typeof destinationSchema>, reason: string) {
  requirePermission(actor, 'payments.destinations.manage');
  requireStepUp(actor); // changing where customers send money is a high-risk operation
  const why = requireReason(reason);
  const d = parse(destinationSchema, input);
  const required: Record<string, string[]> = {
    BANK_TRANSFER: ['bankName', 'accountName', 'accountNumber'],
    INSTAPAY: ['instapayAddress'],
    VODAFONE_CASH: ['walletNumber'],
  };
  if (!d.isTest) for (const k of required[d.methodCode]) if (!d.details[k]) throw validation(`الحقل ${k} مطلوب`);
  // Fail closed (C8): production never holds TEST destinations (the database refuses them as well).
  if (d.isTest && process.env.EDMN_ENVIRONMENT === 'production') throw validation('وجهات الدفع التجريبية (TEST) غير مسموحة في بيئة الإنتاج');
  return db.transaction(async (tx) => {
    if (id) {
      const [old] = await tx.select().from(paymentDestinations).where(eq(paymentDestinations.id, id)).for('update');
      if (!old) throw notFound('حساب الاستلام');
      await tx.update(paymentDestinations).set({ ...d, instructionsAr: d.instructionsAr || null }).where(eq(paymentDestinations.id, id));
      await audit(tx, actor, { action: 'payment.destination_updated', entityType: 'payment_destination', entityId: id, oldValues: { label: old.label, details: old.details, isEnabled: old.isEnabled, isTest: old.isTest }, newValues: d, reason: why });
      return id;
    }
    const [row] = await tx.insert(paymentDestinations).values({ ...d, instructionsAr: d.instructionsAr || null, createdBy: actor.userId }).returning({ id: paymentDestinations.id });
    await audit(tx, actor, { action: 'payment.destination_created', entityType: 'payment_destination', entityId: row.id, newValues: d, reason: why });
    return row.id;
  });
}

export async function updatePaymentMethod(actor: Actor, code: 'BANK_TRANSFER' | 'INSTAPAY' | 'VODAFONE_CASH', input: { isEnabled: boolean; instructionsAr: string; sortOrder: number }, reason: string) {
  requirePermission(actor, 'payments.destinations.manage');
  requireStepUp(actor);
  const why = requireReason(reason);
  await db.transaction(async (tx) => {
    const [old] = await tx.select().from(paymentMethods).where(eq(paymentMethods.code, code)).for('update');
    await tx.update(paymentMethods).set({ isEnabled: input.isEnabled, instructionsAr: input.instructionsAr || null, sortOrder: input.sortOrder }).where(eq(paymentMethods.code, code));
    await audit(tx, actor, { action: 'payment.method_updated', entityType: 'payment_method', entityId: code, oldValues: old as unknown as Record<string, unknown>, newValues: input, reason: why });
  });
}

/** Cash-on-delivery availability + pricing for checkout surfaces (app and web). */
export async function codCheckoutConfig(conn: DbOrTx = db) {
  const [enabled, fee, max] = await Promise.all([getSetting('orders.codEnabled', conn), getSetting('orders.codFee', conn), getSetting('orders.codMaxAmount', conn)]);
  return { enabled, fee, max };
}

export async function enabledPaymentMethods(conn: DbOrTx = db) {
  const methods = await conn.select().from(paymentMethods).where(eq(paymentMethods.isEnabled, true)).orderBy(asc(paymentMethods.sortOrder));
  const dests = methods.length
    ? await conn
        .select()
        .from(paymentDestinations)
        .where(and(inArray(paymentDestinations.methodCode, methods.map((m) => m.code)), offeredDestinations(await realMoneyEnabled(conn))))
        .orderBy(asc(paymentDestinations.sortOrder))
    : [];
  return methods.map((m) => ({ ...m, destinations: dests.filter((d) => d.methodCode === m.code) })).filter((m) => m.destinations.length);
}

export async function paymentQueue(status: ('PAYMENT_SUBMITTED' | 'UNDER_REVIEW' | 'CONFIRMED' | 'REJECTED' | 'COD_PENDING' | 'COD_COLLECTED')[], limit = 50, offset = 0) {
  return db
    .select({ payment: payments, payer: { id: users.id, fullName: users.fullName, phone: users.phone }, orderNumber: orders.number, dealNumber: externalDeals.number })
    .from(payments)
    .innerJoin(users, eq(users.id, payments.payerUserId))
    .leftJoin(orders, eq(orders.id, payments.orderId))
    .leftJoin(externalDeals, eq(externalDeals.id, payments.dealId))
    .where(inArray(payments.status, status))
    .orderBy(desc(payments.updatedAt))
    .limit(limit)
    .offset(offset);
}

export async function submissionsFor(paymentId: string) {
  return db.select().from(paymentSubmissions).where(eq(paymentSubmissions.paymentId, paymentId)).orderBy(desc(paymentSubmissions.createdAt));
}

/** Destinations shown to buyers: with real money on, TEST destinations are never offered. */
export function offeredDestinations(realMoney: boolean) {
  // Real money on → only verified real destinations. Real money off → only TEST destinations, so a
  // "test" payment can never land in a real company account.
  return and(eq(paymentDestinations.isEnabled, true), eq(paymentDestinations.isTest, !realMoney));
}

/** Reject confirmation by a staff member who owns or works for a store paid by this payment (or is the deal seller). */
async function assertNotSelfDealingOnPayment(tx: DbOrTx, actor: Actor, p: Payment) {
  if (!actor.userId) return;
  const rows = p.orderId
    ? await tx.execute(sql`select 1 from seller_orders so join sellers s on s.id = so.seller_id
        left join seller_members m on m.seller_id = s.id and m.user_id = ${actor.userId} and m.is_active
        where so.order_id = ${p.orderId} and (s.owner_user_id = ${actor.userId} or m.user_id is not null) limit 1`)
    : await tx.execute(sql`select 1 from external_deals d where d.id = ${p.dealId} and d.seller_user_id = ${actor.userId} limit 1`);
  if (rows.rows.length) throw forbidden('لا يمكنك تأكيد دفعة لصالح متجر أو صفقة أنت طرف فيها');
}

/**
 * Review signals for possible duplicate / recycled proofs. Signals only: they never reject automatically.
 *  - the same transfer reference on another payment
 *  - the same proof file (sha256) on another payment
 *  - the same amount + reference on another payment
 *  - several submissions by the same payer in the last 24 hours
 */
export async function paymentReviewSignals(paymentId: string) {
  const [p] = await db.select().from(payments).where(eq(payments.id, paymentId));
  if (!p) return [];
  const subs = await db.select().from(paymentSubmissions).where(eq(paymentSubmissions.paymentId, p.id));
  const signals: { code: string; label: string; refs: string[] }[] = [];
  for (const s of subs) {
    if (s.reference) {
      const same = await db.execute<{ payment_id: string; claimed: string }>(sql`select payment_id, claimed_amount::text claimed from payment_submissions where reference = ${s.reference} and payment_id <> ${p.id}`);
      if (same.rows.length) {
        signals.push({ code: 'DUPLICATE_REFERENCE', label: `مرجع التحويل «${s.reference}» مستخدم في ${same.rows.length} دفعة أخرى`, refs: same.rows.map((r) => r.payment_id) });
        const amt = same.rows.filter((r) => Number(r.claimed) === s.claimedAmount);
        if (amt.length) signals.push({ code: 'DUPLICATE_AMOUNT_REFERENCE', label: 'نفس المبلغ ونفس المرجع في دفعة أخرى', refs: amt.map((r) => r.payment_id) });
      }
    }
    if (s.proofSha256) {
      const same = await db.execute<{ payment_id: string }>(sql`select payment_id from payment_submissions where proof_sha256 = ${s.proofSha256} and payment_id <> ${p.id}`);
      if (same.rows.length) signals.push({ code: 'DUPLICATE_PROOF_FILE', label: 'نفس صورة/ملف الإثبات مرفوع في دفعة أخرى', refs: same.rows.map((r) => r.payment_id) });
    }
  }
  const recent = await db.execute<{ n: string }>(sql`select count(*)::text n from payment_submissions where submitted_by = ${p.payerUserId} and created_at > now() - interval '24 hours'`);
  if (Number(recent.rows[0].n) >= 4) signals.push({ code: 'REPEATED_SUBMISSIONS', label: `${recent.rows[0].n} إثباتات دفع من نفس العميل خلال 24 ساعة`, refs: [] });
  return signals;
}
