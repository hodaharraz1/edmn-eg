import { absoluteUrl } from '@/server/core/urls';
import { smsAvailable } from '@/server/core/runtime-env';
import { and, desc, eq, inArray, isNull, lt, or, sql } from 'drizzle-orm';
import { z } from 'zod';
import { dealMachine, DEAL_TYPES, paymentMachine, type DealStatus, type DealType, type DisputeDecision, type PaymentMethodCode } from '@/domain/machines';
import {
  canEscalateNotReceived,
  dealResponseDueAt,
  deliveryDeclarationProblem,
  deliveryEscalationAt,
  kycReleaseRequired,
  releaseBasisMatches,
  splitCommission,
  usesHandoverOtp,
  PRODUCT_RESPONSE_HOURS,
  type CommissionPayer,
} from '@/domain/safe-deals';
import { audit, recordTransition } from '@/server/audit/audit';
import { requireStepUp, requireUser, SYSTEM_ACTOR, type Actor, hasPermission } from '@/server/core/actor';
import { decryptJson, encryptJson, randomToken, sha256 } from '@/server/core/crypto';
import { randomUUID } from 'node:crypto';
import { enforce, hit } from '@/server/auth/rate-limit';
import { CURRENT_OTP_HASH_VERSION, deliveryCodeHash, deliveryCodeMatches, deliveryOtpTestMode, generateDeliveryCode, openBuyerCode, sealBuyerCode } from './delivery-otp';
import { formatDate } from '@/lib/format';
import { DomainError, forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { parseEgp } from '@/server/core/money';
import { normalizeEgyptMobile } from '@/server/core/text';
import { db, type DbOrTx } from '@/server/db/client';
import { DEAL_REPORT_REASONS, dealDeliveryOtps, dealEvidence, dealInvitations, dealPayouts, dealReports, dealTermsVersions, externalDeals, governorates, legalAcceptances, paymentDestinations, paymentMethods, payments, refunds, riskFlags, users } from '@/server/db/schema';
import { postEntry } from '@/server/modules/finance/ledger';
import { notify } from '@/server/modules/notifications/notify';
import { enqueueJob } from '@/server/jobs/queue';
import { outboundMessages } from '@/server/db/schema';
import { protectOutboxRow } from '@/server/modules/notifications/outbox';
import { decryptLocation, encryptLocation, locationFromValues, locationSchema, toStoredLocation } from '@/server/modules/locations';
import { payoutMask, payoutSchema, currentLegalVersion, type PayoutInput } from '@/server/modules/sellers/service';
import { getSetting, realMoneyEnabled } from '@/server/modules/settings';
import { sniff, storeUpload } from '@/server/storage/uploads';
import { parse, requireReason, transition } from '../_shared';
import { returnPolicySchema, type ReturnPolicy, type ReturnPolicySnapshot } from '@/domain/return-policy';
import { offeredDestinations } from '@/server/modules/payments/service';
import { asc } from 'drizzle-orm';
import { categories } from '@/server/db/schema';
import { track as trackUsed } from '@/server/modules/used/analytics';
import { policyForCategory } from '@/server/modules/used/policies';
import { acceptDealSnapshot, closeProposedSnapshots, dealUsesPolicy, proposeDealSnapshot } from '@/server/modules/used/snapshots';
import { activeVersionId, loadVersion, lockPricingShared, quoteDeal, requireActiveVersion } from '@/server/modules/pricing/service';

export type Deal = typeof externalDeals.$inferSelect;

async function lockBuyerDeal(tx: DbOrTx, actor: Actor, dealId: string) {
  const userId = requireUser(actor);
  const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
  if (!deal) throw notFound('الصفقة');
  if (deal.buyerId !== userId) throw forbidden();
  return deal;
}

/** SAFE-DEALS: the commission rate that applies to a SERVICE/ADVANCE deal (PRODUCT uses the pricing engine). */
async function commissionFor(tx: DbOrTx, dealType: DealType): Promise<{ bps: number; payer: CommissionPayer }> {
  const bps = await getSetting(dealType === 'ADVANCE' ? 'safeDeals.advanceCommissionBps' : 'safeDeals.serviceCommissionBps', tx);
  const payer = await getSetting('safeDeals.commissionPayer', tx);
  return { bps, payer };
}

/**
 * SAFE-DEALS: SERVICE/ADVANCE parties must have a verified mobile number before they pay or claim a
 * link. PRODUCT deals keep their existing requirements.
 */
export async function requireVerifiedMobile(tx: DbOrTx, userId: string) {
  const [u] = await tx.select({ phone: users.phone, phoneVerifiedAt: users.phoneVerifiedAt }).from(users).where(eq(users.id, userId));
  if (!u || !u.phone || !u.phoneVerifiedAt) throw invalidState('لازم تأكد رقم موبايلك الأول من صفحة حسابك');
}

async function moveDeal(tx: DbOrTx, actor: Actor, deal: Deal, to: DealStatus, extra: Partial<Deal> = {}, reason?: string | null) {
  await transition(tx, actor, dealMachine, deal.id, deal.status, to, reason);
  await tx.update(externalDeals).set({ status: to, ...extra }).where(eq(externalDeals.id, deal.id));
}

/* ───────── Wizard ───────── */

export const step1Schema = z.object({
  title: z.string().trim().min(3, 'اكتب اسم المنتج').max(200),
  description: z.string().trim().min(10, 'اكتب وصف للمنتج (10 حروف على الأقل)').max(4000),
  productCategory: z.string().trim().max(100).optional().default(''),
  condition: z.enum(['NEW', 'USED']),
  sourceUrl: z.string().trim().max(500).optional().default(''),
  /** Marketplace category (optional): selects the used-condition policy for USED items. */
  categoryId: z.string().uuid().optional().or(z.literal('')).default(''),
  quantity: z.coerce.number().int().min(1).max(10000),
  /**
   * SAFE-DEALS: what is being protected. PRODUCT is the default and keeps every existing rule; SERVICE
   * (online work) and ADVANCE (down payment on a custom job) have no physical handover.
   */
  dealType: z.enum(DEAL_TYPES).default('PRODUCT'),
});
/** Wizard order: 1 product → 2 price → 3 delivery expectations → 4 terms → 5 buyer location (+ optional seller hints). */
export const step2Schema = z.object({ unitPrice: z.string().trim().min(1, 'اكتب السعر') });
export const step3Schema = z.object({
  deliveryMethod: z.string().trim().min(3, 'وضّح طريقة التسليم').max(300),
  deliveryDeadline: z.coerce.date({ message: 'حدد موعد التسليم' }),
  inspectionDays: z.coerce.number().int().min(1).max(14),
  /** ADVANCE only: the agreed handover moment (it becomes the delivery deadline) and where it happens. */
  handoverAt: z.coerce.date().optional(),
  handoverPlace: z.string().trim().max(300).optional().default(''),
});
export const step4Schema = z.object({ customTerms: z.string().trim().max(4000).optional().default('') });
/** Seller contact hints are OPTIONAL and unverified — they only help the buyer remember who to send the link to. */
export const sellerHintsSchema = z.object({
  sellerName: z.string().trim().max(120).optional().default(''),
  sellerPhone: z.string().trim().max(30).optional().default(''),
  sellerEmail: z.string().trim().toLowerCase().email('الإيميل مش صحيح').or(z.literal('')).optional().default(''),
});

/** Public, human-friendly deal reference (never used as a secret). */
export const dealRef = (n: number | bigint) => `EDMN-${String(n).padStart(8, '0')}`;

/** Protected Deals need SMS (seller mobile verification + delivery OTP): refused, never half-working, without it. */
function assertDealsAvailable() {
  if (!smsAvailable()) throw invalidState('الصفقات المحمية هتتفعّل قريبًا — بتحتاج خدمة رسائل SMS لتأكيد الاستلام بالرمز.');
}

export async function createDeal(actor: Actor, input: z.input<typeof step1Schema>) {
  assertDealsAvailable();
  const userId = requireUser(actor);
  await enforce(`deal-create:${userId}`, 20, 24 * 3600);
  const d = parse(step1Schema, input);
  return db.transaction(async (tx) => {
    const used = await usedStep1(tx, d);
    const [deal] = await tx
      .insert(externalDeals)
      .values({ buyerId: userId, title: d.title, description: d.description, productCategory: d.productCategory || null, condition: d.dealType === 'PRODUCT' ? d.condition : null, sourceUrl: d.sourceUrl || null, quantity: d.dealType === 'PRODUCT' ? d.quantity : 1, dealType: d.dealType, wizardStep: 2, ...used })
      .returning();
    await trackUsed(tx, 'EXTERNAL_DEAL_CREATED', deal.id, { condition: d.condition });
    await recordTransition(tx, actor, 'external_deal', deal.id, null, 'DRAFT');
    await audit(tx, actor, { action: 'deal.created', entityType: 'external_deal', entityId: deal.id });
    return deal;
  });
}

/** Step 1 for a used item: a real category (if given) and the policy's default inspection period. */
async function usedStep1(tx: DbOrTx, d: z.output<typeof step1Schema>): Promise<Partial<Deal>> {
  if (!d.categoryId) return { categoryId: null };
  const [cat] = await tx.select({ id: categories.id }).from(categories).where(eq(categories.id, d.categoryId));
  if (!cat) throw validation('الفئة مش موجودة');
  const used = d.condition === 'USED' ? await policyForCategory(cat.id, tx) : null;
  return used ? { categoryId: cat.id, inspectionDays: used.policy.inspection.defaultDays } : { categoryId: cat.id };
}

async function requireDraft(tx: DbOrTx, actor: Actor, dealId: string) {
  const deal = await lockBuyerDeal(tx, actor, dealId);
  if (deal.status !== 'DRAFT') throw invalidState('مينفعش تعدّل الصفقة بعد ما الدعوة اتبعتت');
  return deal;
}

export async function saveDealStep(actor: Actor, dealId: string, step: number, input: Record<string, unknown>) {
  return db.transaction(async (tx) => {
    const deal = await requireDraft(tx, actor, dealId);
    let sets: Partial<Deal> = {};
    if (step === 1) {
      const d = parse(step1Schema, input);
      sets = { title: d.title, description: d.description, productCategory: d.productCategory || null, condition: d.condition, sourceUrl: d.sourceUrl || null, quantity: d.quantity, ...(await usedStep1(tx, d)) };
    } else if (step === 2) {
      const d = parse(step2Schema, input);
      let unit: number;
      try {
        unit = parseEgp(d.unitPrice);
      } catch {
        throw validation('السعر مش صحيح');
      }
      if (unit <= 0) throw validation('السعر لازم يكون أكبر من صفر');
      const total = unit * deal.quantity;
      if (total > 50_000_000_00) throw validation('قيمة الصفقة أكبر من الحد المسموح');
      // Indicative quote only (the binding fee is frozen when both parties agree on the final terms).
      let quoted: { bps: number; payer: CommissionPayer; total: number; buyer: number; seller: number };
      if (usesHandoverOtp(deal.dealType)) {
        const q = quoteDeal(await requireActiveVersion(tx, 'PROTECTED_DEAL'), total);
        quoted = { bps: 0, payer: 'SPLIT', total: q.result.total, buyer: q.result.buyer, seller: q.result.seller };
      } else {
        const { bps, payer } = await commissionFor(tx, deal.dealType);
        quoted = splitCommission(total, bps, payer);
      }
      sets = {
        unitPrice: unit,
        totalAmount: total,
        feeBps: quoted.bps,
        feeAmount: quoted.total,
        feePayer: quoted.payer,
        buyerPays: total + quoted.buyer,
        sellerReceives: total - quoted.seller,
      };
    } else if (step === 3) {
      const d = parse(step3Schema, input);
      if (d.deliveryDeadline.getTime() < Date.now() + 3600_000) throw validation('موعد التسليم لازم يكون في المستقبل');
      // Used items in a covered category: the inspection period must sit inside the category policy's range.
      const used = await dealUsesPolicy(tx, deal);
      if (used && (d.inspectionDays < used.policy.inspection.minDays || d.inspectionDays > used.policy.inspection.maxDays)) {
        throw validation(`مدة الفحص للفئة دي من ${used.policy.inspection.minDays} لـ ${used.policy.inspection.maxDays} أيام`);
      }
      if (deal.dealType === 'ADVANCE') {
        // The agreed handover moment is the delivery deadline and the anchor of the buyer's window.
        if (!d.handoverAt) throw validation('حدد ميعاد التسليم المتفق عليه');
        if (d.handoverAt.getTime() < Date.now() + 3600_000) throw validation('ميعاد التسليم لازم يكون في المستقبل');
        sets = { deliveryMethod: d.deliveryMethod, deliveryDeadline: d.handoverAt, handoverAt: d.handoverAt, handoverPlace: d.handoverPlace || null, inspectionDays: d.inspectionDays };
      } else {
        sets = { deliveryMethod: d.deliveryMethod, deliveryDeadline: d.deliveryDeadline, inspectionDays: d.inspectionDays };
      }
    } else if (step === 4) {
      const d = parse(step4Schema, input);
      sets = { customTerms: d.customTerms || null };
    } else if (step === 5) {
      const loc = toStoredLocation(parse(locationSchema, locationFromValues(input)));
      const h = parse(sellerHintsSchema, input);
      let hintPhone: string | null = null;
      if (h.sellerPhone) {
        hintPhone = normalizeEgyptMobile(h.sellerPhone);
        if (!hintPhone) throw validation('رقم موبايل البائع مش صحيح (أو سيبه فاضي)');
      }
      const [me] = await tx.select({ phone: users.phone, email: users.email }).from(users).where(eq(users.id, deal.buyerId));
      if ((hintPhone && me.phone === hintPhone) || (h.sellerEmail && me.email === h.sellerEmail)) throw validation('مينفعش تعمل صفقة مع نفسك');
      sets = {
        buyerLocationEnc: encryptLocation(loc),
        destinationGovernorateId: loc.governorateId,
        sellerName: h.sellerName || null,
        sellerPhone: hintPhone,
        sellerEmail: h.sellerEmail || null,
      };
    } else throw validation('خطوة غير معروفة');
    await tx.update(externalDeals).set({ ...sets, wizardStep: Math.max(deal.wizardStep, step + 1) }).where(eq(externalDeals.id, deal.id));
  });
}

export async function addDealPhotos(actor: Actor, dealId: string, photos: { data: Buffer; name: string }[]) {
  await db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (!['DRAFT', 'INVITED'].includes(deal.status)) throw invalidState('مينفعش تضيف صور دلوقتي');
    // The web action also calls this service directly. Reject excess or non-image files instead of
    // silently discarding files or accepting a PDF as a product photo.
    if (photos.length < 1 || photos.length > 6) throw validation('يمكن رفع حتى 6 صور في الطلب الواحد');
    if (photos.some((p) => !['jpeg', 'png', 'webp'].includes(sniff(p.data) ?? ''))) throw validation('يجب رفع صورة (JPG / PNG / WEBP)');
    for (const p of photos) {
      const f = await storeUpload(tx, actor, { purpose: 'DEAL_EVIDENCE', data: p.data, originalName: p.name });
      await tx.insert(dealEvidence).values({ dealId: deal.id, fileId: f.id, kind: 'PRODUCT_PHOTO', uploadedBy: actor.userId! });
    }
  });
}

export function dealProblems(deal: Deal): string[] {
  const p: string[] = [];
  if (!deal.title || !deal.description) p.push('بيانات المنتج');
  if (!deal.totalAmount) p.push('السعر');
  if (!deal.deliveryDeadline || !deal.deliveryMethod) p.push('موعد وطريقة التسليم');
  if (!deal.buyerLocationEnc) p.push('عنوان الاستلام');
  return p;
}

export const invitationPath = (token: string) => `/deal/invite/${token}`;

async function issueInvitation(tx: DbOrTx, dealId: string) {
  // 256-bit CSPRNG token; only its sha256 is stored. It carries no data about the deal or the buyer.
  const token = randomToken(32);
  const ttl = await getSetting('deals.invitationTtlHours', tx);
  await tx.update(dealInvitations).set({ status: 'REVOKED' }).where(and(eq(dealInvitations.dealId, dealId), eq(dealInvitations.status, 'PENDING')));
  await tx.insert(dealInvitations).values({ dealId, tokenHash: sha256(token), expiresAt: new Date(Date.now() + ttl * 3600_000) });
  return token;
}

/**
 * Create the deal request and its secure invitation link. The buyer shares the link themselves
 * (copy / WhatsApp / share sheet) — EDMN sends nothing to buyer-typed contacts, so free text can
 * never be relayed as a branded SMS. Returns the raw link once; only its hash is stored.
 */
export async function inviteSeller(actor: Actor, dealId: string, acceptTerms: boolean) {
  assertDealsAvailable();
  if (!acceptTerms) throw validation('لازم توافق على شروط الصفقات المحمية');
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'DEAL_INVITATION');
  const { assertTransactionsOpen } = await import('@/server/ops/commerce-gate');
  await assertTransactionsOpen(db);
  const { assertPilotAllowed } = await import('@/server/ops/pilot');
  await assertPilotAllowed(db, requireUser(actor), 'DEAL');
  return db.transaction(async (tx) => {
    const deal = await requireDraft(tx, actor, dealId);
    const missing = dealProblems(deal);
    if (missing.length) throw validation(`أكمل: ${missing.join('، ')}`);
    const token = await issueInvitation(tx, deal.id);
    const version = await currentLegalVersion(tx, 'EXTERNAL_DEAL_TERMS');
    await tx.insert(legalAcceptances).values({ userId: deal.buyerId, documentCode: 'EXTERNAL_DEAL_TERMS', version, context: `deal:${deal.id}:buyer`, ip: actor.ip ?? null });
    await moveDeal(tx, actor, deal, 'INVITED', { invitedAt: new Date(), termsVersion: version });
    await audit(tx, actor, { action: 'deal.invitation_created', entityType: 'external_deal', entityId: deal.id, newValues: { termsVersion: version } });
    return { link: absoluteUrl(invitationPath(token)), token };
  });
}

/** Issue a fresh invitation link (revokes the previous one). Only the buyer, only while no seller has joined. */
export async function refreshInvitation(actor: Actor, dealId: string) {
  return db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (deal.status !== 'INVITED') throw invalidState('مينفعش تعمل رابط دعوة جديد في حالة الصفقة دي');
    const token = await issueInvitation(tx, deal.id);
    await audit(tx, actor, { action: 'deal.invitation_revoked', entityType: 'external_deal', entityId: deal.id, newValues: { reason: 'replaced' } });
    await audit(tx, actor, { action: 'deal.invitation_created', entityType: 'external_deal', entityId: deal.id });
    return { link: absoluteUrl(invitationPath(token)), token };
  });
}

/** Revoke the active link; the deal returns to DRAFT so the buyer can edit and re-share. */
export async function revokeInvitation(actor: Actor, dealId: string) {
  await db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (deal.status !== 'INVITED') throw invalidState('مينفعش تلغي الرابط بعد ما البائع دخل الصفقة');
    await tx.update(dealInvitations).set({ status: 'REVOKED' }).where(and(eq(dealInvitations.dealId, deal.id), eq(dealInvitations.status, 'PENDING')));
    await moveDeal(tx, actor, deal, 'DRAFT');
    await audit(tx, actor, { action: 'deal.invitation_revoked', entityType: 'external_deal', entityId: deal.id });
  });
}

/**
 * Resolve an invitation for display. Returns ONLY a safe summary (no buyer name, contact or
 * location) until the viewer is the bound seller. First open is audited; an expired link is marked
 * EXPIRED (audited) the first time it is seen.
 */
export async function invitationByToken(token: string, viewerUserId?: string | null) {
  if (!token || !/^[A-Za-z0-9_-]{30,100}$/.test(token)) return null;
  const [inv] = await db.select().from(dealInvitations).where(eq(dealInvitations.tokenHash, sha256(token)));
  if (!inv) return null;
  const [deal] = await db.select().from(externalDeals).where(eq(externalDeals.id, inv.dealId));
  const now = new Date();
  if (inv.status === 'PENDING' && !inv.boundUserId && inv.expiresAt < now) {
    await db.transaction(async (tx) => {
      const n = await tx.update(dealInvitations).set({ status: 'EXPIRED' }).where(and(eq(dealInvitations.id, inv.id), eq(dealInvitations.status, 'PENDING'))).returning({ id: dealInvitations.id });
      if (n.length) await audit(tx, SYSTEM_ACTOR, { action: 'deal.invitation_expired', entityType: 'external_deal', entityId: deal.id });
    });
    inv.status = 'EXPIRED';
  } else if (!inv.openedAt) {
    await db.transaction(async (tx) => {
      const n = await tx.update(dealInvitations).set({ openedAt: now }).where(and(eq(dealInvitations.id, inv.id), isNull(dealInvitations.openedAt))).returning({ id: dealInvitations.id });
      if (n.length) await audit(tx, SYSTEM_ACTOR, { action: 'deal.invitation_opened', entityType: 'external_deal', entityId: deal.id });
    });
  }
  const boundToViewer = !!viewerUserId && inv.boundUserId === viewerUserId;
  const boundToOther = !!inv.boundUserId && inv.boundUserId !== viewerUserId;
  const photos = await db.select().from(dealEvidence).where(and(eq(dealEvidence.dealId, deal.id), eq(dealEvidence.kind, 'PRODUCT_PHOTO')));
  // Only the buyer's governorate (never the address or coordinates) is shown before the seller joins.
  const [gov] = deal.destinationGovernorateId ? await db.select({ nameAr: governorates.nameAr }).from(governorates).where(eq(governorates.id, deal.destinationGovernorateId)) : [];
  // Provider-started: the pending offer is the price the claimer has to accept, with its frozen fee split.
  let offerPrice: { version: number; unitPrice: number; buyerFee: number; sellerFee: number; buyerPays: number; sellerReceives: number; feeBps: number; feePayer: string } | null = null;
  if (deal.initiatedBy === 'SELLER') {
    const [v] = await db.select().from(dealTermsVersions).where(and(eq(dealTermsVersions.dealId, deal.id), eq(dealTermsVersions.status, 'PROPOSED'))).orderBy(desc(dealTermsVersions.version)).limit(1);
    const price = v ? ((v.terms ?? {}) as { price?: { unitPrice: number; buyerFee?: number; sellerFee?: number; buyerPays: number; sellerReceives: number; feeBps?: number; feePayer?: string } }).price : undefined;
    if (v && price) {
      offerPrice = {
        version: v.version,
        unitPrice: price.unitPrice,
        buyerFee: price.buyerFee ?? price.buyerPays - price.unitPrice,
        sellerFee: price.sellerFee ?? price.unitPrice - price.sellerReceives,
        buyerPays: price.buyerPays,
        sellerReceives: price.sellerReceives,
        feeBps: price.feeBps ?? 0,
        feePayer: price.feePayer ?? 'SELLER',
      };
    }
  }
  return {
    status: inv.status,
    expired: inv.status === 'EXPIRED',
    usable: inv.status === 'PENDING' && (deal.status === 'INVITED' || (deal.status === 'SELLER_JOINED' && boundToViewer)),
    boundToViewer,
    boundToOther,
    isBuyer: !!viewerUserId && viewerUserId === deal.buyerId,
    /** SAFE-DEALS: a provider-started link. The claimer becomes the buyer and must accept the price. */
    isProvider: !!viewerUserId && !!deal.initiatorUserId && viewerUserId === deal.initiatorUserId,
    dealId: deal.id,
    // Safe summary only.
    summary: {
      ref: dealRef(deal.number),
      title: deal.title,
      description: deal.description,
      condition: deal.condition,
      quantity: deal.quantity,
      totalAmount: deal.totalAmount,
      feeAmount: deal.feeAmount,
      feePayer: deal.feePayer,
      sellerReceives: deal.sellerReceives,
      deliveryMethod: deal.deliveryMethod,
      deliveryDeadline: deal.deliveryDeadline,
      inspectionDays: deal.inspectionDays,
      customTerms: deal.customTerms,
      destinationGovernorate: gov?.nameAr ?? null,
      dealType: deal.dealType,
      initiatedBy: deal.initiatedBy,
      /** The provider's price, as the offer the claimer must accept (null for a buyer-started deal). */
      offer: offerPrice,
    },
    photoCount: photos.length,
  };
}

/**
 * The seller clicks "accept and continue" while signed in: the invitation is BOUND to that account
 * (once, forever). Any other account is refused afterwards. Idempotent for the same account.
 * Opening the link never binds anything and never starts any financial processing.
 */
export async function claimInvitation(actor: Actor, token: string) {
  const userId = requireUser(actor);
  await enforce(`deal-claim:${userId}`, 20, 3600);
  return db.transaction(async (tx) => {
    // Lock order deal → invitation (same as refresh/revoke) to avoid deadlocks.
    const [found] = await tx.select({ dealId: dealInvitations.dealId }).from(dealInvitations).where(eq(dealInvitations.tokenHash, sha256(token)));
    if (!found) throw invalidState('الدعوة مش صالحة');
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, found.dealId)).for('update');
    // SAFE-DEALS (SERVICE/ADVANCE only): whoever claims the link must have a verified mobile number.
    if (!usesHandoverOtp(deal.dealType)) await requireVerifiedMobile(tx, userId);
    const [inv] = await tx.select().from(dealInvitations).where(eq(dealInvitations.tokenHash, sha256(token))).for('update');
    if (inv.boundUserId) {
      if (inv.boundUserId !== userId) throw forbidden('الدعوة دي مرتبطة بحساب تاني');
      return deal.id; // replay by the same seller: no-op
    }
    if (inv.status !== 'PENDING' || inv.expiresAt < new Date() || deal.status !== 'INVITED') throw invalidState('الدعوة مش صالحة أو منتهية الصلاحية');
    const now = new Date();
    // SAFE-DEALS: a provider-started link turns the claimer into the BUYER and the creator into the SELLER.
    // The provider's price is already a terms version, so the deal opens on OFFER_PENDING_BUYER: nothing can
    // be paid until the claimer accepts that price.
    if (deal.initiatedBy === 'SELLER') {
      const providerId = deal.initiatorUserId ?? deal.buyerId;
      if (providerId === userId) throw forbidden('مينفعش تقبل دعوة الصفقة بتاعتك');
      await tx.update(dealInvitations).set({ boundUserId: userId, boundAt: now }).where(eq(dealInvitations.id, inv.id));
      const swapped: Deal = { ...deal, buyerId: userId, sellerUserId: providerId, sellerJoinedAt: now };
      await tx.update(externalDeals).set({ buyerId: userId, sellerUserId: providerId, sellerJoinedAt: now }).where(eq(externalDeals.id, deal.id));
      await moveDeal(tx, actor, swapped, 'SELLER_JOINED', {});
      await moveDeal(tx, actor, { ...swapped, status: 'SELLER_JOINED' }, 'OFFER_PENDING_BUYER', {});
      await audit(tx, actor, { action: 'deal.provider_link_claimed', entityType: 'external_deal', entityId: deal.id, newValues: { buyerId: userId, providerId } });
      await trackUsed(tx, 'DEAL_INVITE_CLAIMED', deal.id, { condition: deal.condition });
      await notify(tx, { event: 'EXTERNAL_DEAL_PROVIDER_CLAIMED', userIds: [providerId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
      await notify(tx, { event: 'EXTERNAL_DEAL_PRICE_PENDING_BUYER', userIds: [userId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
      return deal.id;
    }
    if (deal.buyerId === userId) throw forbidden('مينفعش المشتري يقبل الدعوة بتاعته');
    await tx.update(dealInvitations).set({ boundUserId: userId, boundAt: now }).where(eq(dealInvitations.id, inv.id));
    await moveDeal(tx, actor, deal, 'SELLER_JOINED', { sellerUserId: userId, sellerJoinedAt: now });
    await audit(tx, actor, { action: 'deal.invitation_bound', entityType: 'external_deal', entityId: deal.id });
    await trackUsed(tx, 'DEAL_INVITE_CLAIMED', deal.id, { condition: deal.condition });
    await notify(tx, { event: 'EXTERNAL_DEAL_ACCEPTED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    return deal.id;
  });
}

export const sellerDetailsSchema = z.object({
  fullName: z.string().trim().min(3, 'اكتب اسمك بالكامل').max(120),
  contactEmail: z.string().trim().toLowerCase().email('الإيميل مش صحيح').or(z.literal('')).optional().default(''),
});

/** The seller's offer: material terms the buyer reviews before agreeing (and before any payment). */
export const sellerOfferSchema = z
  .object({
  /** Final unit price offered by the seller (defaults to the buyer's requested price). */
  unitPrice: z.string().trim().optional().default(''),
  shippingFee: z.string().trim().optional().default('0'),
  /** The seller — not the buyer — sets how and how fast the item is delivered. */
  deliveryMethod: z.string().trim().min(3, 'اكتب طريقة الشحن / التسليم').max(300),
  processingDays: z.coerce.number().int().min(0).max(30),
  deliveryMinDays: z.coerce.number().int().min(0, 'مدة التوصيل مش صحيحة').max(60),
  deliveryMaxDays: z.coerce.number().int().min(0, 'مدة التوصيل مش صحيحة').max(90),
  defects: z.string().trim().max(2000).optional().default(''),
  accessories: z.string().trim().max(1000).optional().default(''),
  warranty: z.string().trim().max(500).optional().default(''),
  })
  .refine((o) => o.deliveryMaxDays >= o.deliveryMinDays, { path: ['deliveryMaxDays'], message: 'أقصى مدة توصيل لازم متقلش عن أقل مدة' });

export type Terms = {
  product: { title: string; description: string | null; condition: string | null; quantity: number; category: string | null };
  disclosure: { defects: string; accessories: string; warranty: string };
  price: { unitPrice: number; goodsTotal: number; shippingFee: number; totalAmount: number; feeBps: number; feeAmount: number; feePayer: string; buyerPays: number; sellerReceives: number; buyerFee?: number; sellerFee?: number };
  /** Fee-engine quote for this terms version (deal value = goods; shipping excluded). Frozen on agreement. */
  pricing?: ReturnType<typeof quoteDeal>['snapshot'];
  /**
   * Seller-controlled delivery terms. `deadline` / `buyerRequestedMethod` are the buyer's original
   * (non-authoritative) expectations, kept for reference.
   */
  delivery: { method: string | null; processingDays: number; expectedMinDays?: number; expectedMaxDays?: number; inspectionDays: number; deadline: string | null; buyerRequestedMethod?: string | null };
  /** The buyer's original request (price / delivery expectation) the offer answered. */
  request?: { unitPrice: number | null; deliveryMethod: string | null; latestDate: string | null };
  /** Added when both parties agree (immutable snapshot). */
  parties?: { buyerId: string; buyerName: string; sellerUserId: string | null; sellerName: string | null; sellerVerifiedPhone: string | null };
  deliveryInfo?: { originGovernorateId: number | null; destinationGovernorateId: number | null; buyerLocationRef: string | null; sellerLocationRef: string | null };
  agreement?: { version: number; proposedBy: string; proposedAt: string; agreedAt: string; acceptedByUserId: string | null };
  returnPolicy: ReturnPolicySnapshot;
  mandatoryRightsNotice: string;
  customTerms: string | null;
  dealTermsLegalVersion: string | null;
  /** Used items in a covered category: the frozen condition snapshot this terms version refers to. */
  condition?: { snapshotId: string; version: number; hash: string; passportCode: string; level: string };
};

async function buildTerms(tx: DbOrTx, deal: Deal, offer: z.output<typeof sellerOfferSchema>, policy: ReturnPolicy, documented = false): Promise<Terms> {
  let shipping: number;
  try {
    shipping = offer.shippingFee ? parseEgp(offer.shippingFee) : 0;
  } catch {
    throw validation('مصاريف الشحن مش صحيحة');
  }
  if (shipping < 0) throw validation('مصاريف الشحن مش صحيحة');
  if (deal.condition === 'USED' && !offer.defects && !documented) throw validation('للمنتج المستعمل: اكتب العيوب المعروفة (أو "لا يوجد")');
  let unit = deal.unitPrice ?? 0;
  if (offer.unitPrice) {
    try {
      unit = parseEgp(offer.unitPrice);
    } catch {
      throw validation('السعر مش صحيح');
    }
  }
  if (unit <= 0) throw validation('السعر لازم يكون أكبر من صفر');
  const goods = unit * deal.quantity;
  if (goods > 50_000_000_00) throw validation('قيمة الصفقة أكبر من الحد المسموح');
  const total = goods + shipping;
  // PRODUCT keeps the pricing engine untouched. SERVICE/ADVANCE use the per-type percentage + payer
  // setting, frozen into this version so a later settings change never rewrites an open offer.
  const q = usesHandoverOtp(deal.dealType) ? quoteDeal(await requireActiveVersion(tx, 'PROTECTED_DEAL'), goods) : null;
  const fee = q ? { total: q.result.total, buyer: q.result.buyer, seller: q.result.seller, bps: 0, payer: 'SPLIT' as CommissionPayer } : await (async () => {
    const { bps, payer } = await commissionFor(tx, deal.dealType);
    return splitCommission(goods, bps, payer);
  })();
  return {
    product: { title: deal.title, description: deal.description, condition: deal.condition, quantity: deal.quantity, category: deal.productCategory },
    disclosure: { defects: offer.defects, accessories: offer.accessories, warranty: offer.warranty },
    price: {
      unitPrice: unit,
      goodsTotal: goods,
      shippingFee: shipping,
      totalAmount: total,
      feeBps: fee.bps,
      feeAmount: fee.total,
      feePayer: fee.payer,
      buyerFee: fee.buyer,
      sellerFee: fee.seller,
      buyerPays: total + fee.buyer,
      sellerReceives: total - fee.seller,
    },
    pricing: q?.snapshot,
    delivery: {
      method: offer.deliveryMethod,
      processingDays: offer.processingDays,
      expectedMinDays: offer.deliveryMinDays,
      expectedMaxDays: offer.deliveryMaxDays,
      inspectionDays: deal.inspectionDays,
      deadline: deal.deliveryDeadline?.toISOString() ?? null,
      buyerRequestedMethod: deal.deliveryMethod,
    },
    request: { unitPrice: deal.unitPrice, deliveryMethod: deal.deliveryMethod, latestDate: deal.deliveryDeadline?.toISOString() ?? null },
    returnPolicy: { ...policy, legalNoticeVersion: await currentLegalVersion(tx, 'RETURNS_POLICY') },
    mandatoryRightsNotice: await getSetting('returns.mandatoryRightsNotice', tx),
    customTerms: deal.customTerms,
    dealTermsLegalVersion: deal.termsVersion,
  };
}

async function nextVersion(tx: DbOrTx, dealId: string) {
  const [r] = await tx.select({ v: sql<number>`coalesce(max(${dealTermsVersions.version}), 0)` }).from(dealTermsVersions).where(eq(dealTermsVersions.dealId, dealId));
  return Number(r?.v ?? 0) + 1;
}

async function closeOpenVersions(tx: DbOrTx, dealId: string, as: 'SUPERSEDED' | 'REJECTED') {
  await tx.update(dealTermsVersions).set({ status: as, respondedAt: new Date() }).where(and(eq(dealTermsVersions.dealId, dealId), eq(dealTermsVersions.status, 'PROPOSED')));
  await closeProposedSnapshots(tx, dealId, as);
}

/**
 * SAFE-DEALS: a SERVICE/ADVANCE deal started by the PROVIDER.
 *
 * The provider is the one who has work to sell, so they create the deal, set the price and the delivery
 * promise, and share the link. The link is not a contract: whoever opens it becomes the BUYER, and they
 * must accept the provider's price explicitly (the offer opens OFFER_PENDING_BUYER, never PAYMENT_PENDING)
 * before a single piastre can move. The creator can never claim their own link.
 */
export const providerDealSchema = z.object({
  dealType: z.enum(['SERVICE', 'ADVANCE']),
  title: z.string().trim().min(3, 'اكتب اسم الخدمة').max(200),
  description: z.string().trim().min(10, 'اكتب وصف للخدمة (10 حروف على الأقل)').max(4000),
  unitPrice: z.string().trim().min(1, 'اكتب السعر'),
  deliveryMethod: z.string().trim().min(3, 'وضّح طريقة التسليم').max(300),
  processingDays: z.coerce.number().int().min(0).max(30).default(0),
  deliveryMinDays: z.coerce.number().int().min(0).max(60).default(1),
  deliveryMaxDays: z.coerce.number().int().min(0).max(90).default(3),
  /** SERVICE: the last moment for delivery. ADVANCE: the agreed handover moment (it becomes the deadline). */
  deliverBy: z.coerce.date({ message: 'حدد ميعاد التسليم' }),
  handoverPlace: z.string().trim().max(300).optional().default(''),
  inspectionDays: z.coerce.number().int().min(1).max(14).default(2),
  details: sellerDetailsSchema,
  location: locationSchema,
  payout: payoutSchema,
  returnPolicy: returnPolicySchema,
  message: z.string().trim().max(1000).optional().default(''),
  acceptTerms: z.boolean(),
});

export async function createProviderDeal(actor: Actor, input: z.input<typeof providerDealSchema>) {
  assertDealsAvailable();
  const userId = requireUser(actor);
  const d = parse(providerDealSchema, input);
  if (!d.acceptTerms) throw validation('لازم توافق على شروط الصفقات المحمية');
  await enforce(`deal-create:${userId}`, 20, 24 * 3600);
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'DEAL_INVITATION');
  const { assertTransactionsOpen } = await import('@/server/ops/commerce-gate');
  await assertTransactionsOpen(db);
  const { assertPilotAllowed } = await import('@/server/ops/pilot');
  await assertPilotAllowed(db, userId, 'DEAL');
  if (d.deliverBy.getTime() < Date.now() + 3600_000) throw validation('ميعاد التسليم لازم يكون في المستقبل');
  if (d.deliveryMaxDays < d.deliveryMinDays) throw validation('أقصى مدة توصيل لازم متقلش عن أقل مدة');
  const loc = toStoredLocation(parse(locationSchema, d.location));
  const payout = parse(payoutSchema, d.payout);
  const policy = parse(returnPolicySchema, d.returnPolicy);
  let unit: number;
  try {
    unit = parseEgp(d.unitPrice);
  } catch {
    throw validation('السعر مش صحيح');
  }
  if (unit <= 0) throw validation('السعر لازم يكون أكبر من صفر');
  return db.transaction(async (tx) => {
    const [me] = await tx.select({ phone: users.phone, phoneVerifiedAt: users.phoneVerifiedAt }).from(users).where(eq(users.id, userId));
    if (!me?.phone || !me.phoneVerifiedAt) throw validation('أكّد رقم موبايلك الأول قبل ما تبدأ');
    const termsVersion = await currentLegalVersion(tx, 'EXTERNAL_DEAL_TERMS');
    // The creator holds the draft as `buyerId` only until somebody claims the link; on claim the two
    // roles swap and the creator becomes the seller. `initiatedBy` is what makes the swap possible.
    const [deal] = await tx
      .insert(externalDeals)
      .values({
        buyerId: userId,
        sellerUserId: null,
        initiatorUserId: userId,
        initiatedBy: 'SELLER',
        dealType: d.dealType,
        title: d.title,
        description: d.description,
        condition: null,
        quantity: 1,
        wizardStep: 6,
        unitPrice: unit,
        totalAmount: unit,
        deliveryMethod: d.deliveryMethod,
        deliveryDeadline: d.deliverBy,
        handoverAt: d.dealType === 'ADVANCE' ? d.deliverBy : null,
        handoverPlace: d.handoverPlace || null,
        inspectionDays: d.inspectionDays,
        termsVersion,
        sellerFullName: d.details.fullName,
        sellerVerifiedPhone: me.phone,
        sellerContactEmail: d.details.contactEmail || null,
        sellerLocationEnc: encryptLocation(loc),
        originGovernorateId: loc.governorateId,
        sellerPayoutType: payout.type,
        sellerPayoutEnc: encryptJson(payout),
        sellerPayoutMasked: payoutMask(payout),
      })
      .returning();
    await recordTransition(tx, actor, 'external_deal', deal.id, null, 'DRAFT');
    const offer = parse(sellerOfferSchema, {
      unitPrice: d.unitPrice,
      shippingFee: '0',
      deliveryMethod: d.deliveryMethod,
      processingDays: d.processingDays,
      deliveryMinDays: d.deliveryMinDays,
      deliveryMaxDays: d.deliveryMaxDays,
      defects: '',
      accessories: '',
      warranty: '',
    });
    const terms = await buildTerms(tx, deal, offer, policy);
    await tx.insert(dealTermsVersions).values({ dealId: deal.id, version: 1, proposedBy: 'SELLER', proposedByUserId: userId, terms, message: d.message || null });
    await tx.insert(legalAcceptances).values({ userId, documentCode: 'EXTERNAL_DEAL_TERMS', version: termsVersion, context: `deal:${deal.id}:provider`, ip: actor.ip ?? null });
    const token = await issueInvitation(tx, deal.id);
    await moveDeal(tx, actor, deal, 'INVITED', { invitedAt: new Date() });
    await audit(tx, actor, { action: 'deal.provider_created', entityType: 'external_deal', entityId: deal.id, newValues: { dealType: d.dealType, unitPrice: unit } });
    await trackUsed(tx, 'EXTERNAL_DEAL_CREATED', deal.id, { condition: null });
    return { dealId: deal.id, link: absoluteUrl(invitationPath(token)), token };
  });
}

/**
 * Seller submits an offer (first time: together with their own identity, pickup location and
 * payout details; later: as a counter-offer). Every offer is a NEW terms version; the buyer must
 * explicitly agree before anything financial happens.
 */
export async function submitSellerOffer(
  actor: Actor,
  dealId: string,
  input: { details?: z.input<typeof sellerDetailsSchema>; location?: Record<string, unknown>; payout?: PayoutInput; offer: z.input<typeof sellerOfferSchema>; returnPolicy: unknown; message?: string },
  acceptTerms: boolean,
) {
  const userId = requireUser(actor);
  if (!acceptTerms) throw validation('لازم توافق على شروط الصفقات المحمية');
  // Commercial commitment of the Protected Deal seller: shared user identity (no store needed).
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'DEAL_OFFER');
  const offer = parse(sellerOfferSchema, input.offer);
  const policy = parse(returnPolicySchema, input.returnPolicy);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.sellerUserId !== userId) throw forbidden();
    if (deal.status !== 'SELLER_JOINED' && deal.status !== 'CHANGE_REQUESTED') throw invalidState('مينفعش تقدّم عرض في حالة الصفقة دي');
    let sellerSets: Partial<Deal> = {};
    if (deal.status === 'SELLER_JOINED') {
      const [me] = await tx.select({ phone: users.phone, phoneVerifiedAt: users.phoneVerifiedAt }).from(users).where(eq(users.id, userId));
      if (!me?.phoneVerifiedAt) throw validation('أكّد رقم موبايلك الأول قبل ما تقدّم العرض');
      const details = parse(sellerDetailsSchema, input.details ?? {});
      const loc = toStoredLocation(parse(locationSchema, input.location ?? {}));
      const p = parse(payoutSchema, input.payout);
      sellerSets = {
        sellerFullName: details.fullName,
        sellerVerifiedPhone: me.phone,
        sellerContactEmail: details.contactEmail || null,
        sellerLocationEnc: encryptLocation(loc),
        originGovernorateId: loc.governorateId,
        sellerPayoutType: p.type,
        sellerPayoutEnc: encryptJson(p),
        sellerPayoutMasked: payoutMask(p),
      };
      await tx.insert(legalAcceptances).values({ userId, documentCode: 'EXTERNAL_DEAL_TERMS', version: deal.termsVersion ?? 'unversioned-draft', context: `deal:${deal.id}:seller`, ip: actor.ip ?? null });
    }
    const documented = !!(await dealUsesPolicy(tx, deal));
    const terms = await buildTerms(tx, deal, offer, policy, documented);
    await closeOpenVersions(tx, deal.id, 'SUPERSEDED');
    const version = await nextVersion(tx, deal.id);
    // Covered used item: the declared condition report is frozen into a snapshot bound to THIS terms version.
    const condition = await proposeDealSnapshot(tx, actor, deal, version, terms);
    if (condition) {
      terms.condition = { snapshotId: condition.snapshotId, version: condition.version, hash: condition.hash, passportCode: condition.passportCode, level: condition.level };
      if (!terms.disclosure.defects) terms.disclosure.defects = 'موثّقة في جواز المنتج';
    }
    await tx.insert(dealTermsVersions).values({ dealId: deal.id, version, proposedBy: 'SELLER', proposedByUserId: userId, terms, message: input.message?.trim().slice(0, 1000) || null });
    await moveDeal(tx, actor, deal, 'OFFER_PENDING_BUYER', sellerSets);
    await audit(tx, actor, { action: deal.status === 'SELLER_JOINED' ? 'deal.offer_submitted' : 'deal.offer_countered', entityType: 'external_deal', entityId: deal.id, newValues: { version, returnPolicy: policy.type, windowDays: policy.windowDays } });
    await notify(tx, { event: 'EXTERNAL_DEAL_ACCEPTED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    return { version };
  });
}

/** Both parties agreed on `v`: freeze the snapshot (DB-immutable) and open the payment step. */
async function finalizeTerms(tx: DbOrTx, actor: Actor, deal: Deal, v: typeof dealTermsVersions.$inferSelect) {
  const t = v.terms as unknown as Terms;
  const now = new Date();
  // Stale-quote protection: the guarantee fee shown in this version must still be the one in force.
  // SERVICE/ADVANCE are priced from the SAFE-DEALS settings, so there is no engine version to re-check.
  if (usesHandoverOtp(deal.dealType)) {
    await lockPricingShared(tx, 'PROTECTED_DEAL');
    const current = await activeVersionId(tx, 'PROTECTED_DEAL');
    if (!current) throw new DomainError('INVALID_STATE', 'الصفقات المحمية متوقفة مؤقتًا: لا يوجد إصدار رسوم ساري.');
    if (!t.pricing || t.pricing.pricingVersionId !== current) {
      const fresh = quoteDeal(await loadVersion(tx, current), t.price.goodsTotal);
      if (!t.pricing || fresh.result.total !== t.pricing.totalFee || fresh.result.buyer !== t.pricing.buyerFee) {
        throw new DomainError('CONFLICT', 'رسوم خدمة الضمان اتحدثت بعد إرسال العرض. البائع لازم يرسل العرض تاني بالرسوم الحالية قبل الموافقة');
      }
    }
  }
  const [buyer] = await tx.select({ fullName: users.fullName }).from(users).where(eq(users.id, deal.buyerId));
  // The agreed snapshot also freezes who agreed, where it ships from/to (encrypted locations are
  // referenced by fingerprint, never copied in clear) and when each side committed.
  const snapshot: Terms = {
    ...t,
    parties: { buyerId: deal.buyerId, buyerName: buyer?.fullName ?? '', sellerUserId: deal.sellerUserId, sellerName: deal.sellerFullName, sellerVerifiedPhone: deal.sellerVerifiedPhone },
    deliveryInfo: {
      originGovernorateId: deal.originGovernorateId,
      destinationGovernorateId: deal.destinationGovernorateId,
      buyerLocationRef: deal.buyerLocationEnc ? sha256(deal.buyerLocationEnc) : null,
      sellerLocationRef: deal.sellerLocationEnc ? sha256(deal.sellerLocationEnc) : null,
    },
    agreement: { version: v.version, proposedBy: v.proposedBy, proposedAt: v.createdAt.toISOString(), agreedAt: now.toISOString(), acceptedByUserId: actor.userId ?? null },
  };
  // Product Condition Freeze: the snapshot this version refers to becomes binding and the report is locked.
  if (t.condition) {
    const frozen = await acceptDealSnapshot(tx, actor, deal.id, v.version);
    if (!frozen || frozen.hash !== t.condition.hash) throw new DomainError('CONFLICT', 'بيانات حالة المنتج في العرض ده مش متطابقة. اطلب من البائع يرسل العرض تاني.');
  } else if (await dealUsesPolicy(tx, deal)) {
    throw new DomainError('CONFLICT', 'العرض ده من غير توثيق حالة المنتج المستعمل. اطلب من البائع يرسل العرض تاني.');
  }
  await tx.update(dealTermsVersions).set({ status: 'ACCEPTED', respondedAt: now }).where(eq(dealTermsVersions.id, v.id));
  await tx.update(dealInvitations).set({ status: 'ACCEPTED', respondedAt: new Date(), respondedBy: deal.sellerUserId }).where(and(eq(dealInvitations.dealId, deal.id), eq(dealInvitations.status, 'PENDING')));
  await moveDeal(tx, actor, deal, 'ACCEPTED', {
    acceptedAt: new Date(),
    agreedTerms: snapshot,
    agreedVersion: v.version,
    agreedAt: now,
    unitPrice: t.price.unitPrice,
    shippingFee: t.price.shippingFee,
    processingDays: t.delivery.processingDays,
    totalAmount: t.price.totalAmount,
    feeAmount: t.price.feeAmount,
    feeBps: t.price.feeBps,
    feePayer: t.price.feePayer,
    buyerFeeAmount: t.price.buyerFee ?? 0,
    sellerFeeAmount: t.price.sellerFee ?? 0,
    buyerPays: t.price.buyerPays,
    sellerReceives: t.price.sellerReceives,
    pricingSource: usesHandoverOtp(deal.dealType) ? 'ENGINE' : 'SAFE_DEALS_SETTINGS',
    pricingVersionId: t.pricing?.pricingVersionId ?? null,
    pricingSnapshot: { ...t.pricing!, agreedTermsVersion: v.version, dealValue: t.price.goodsTotal, shipping: t.price.shippingFee, frozenAt: now.toISOString() },
  });
  await moveDeal(tx, actor, { ...deal, status: 'ACCEPTED' }, 'PAYMENT_PENDING');
  await audit(tx, actor, { action: 'deal.terms_agreed', entityType: 'external_deal', entityId: deal.id, newValues: { version: v.version, returnPolicy: t.returnPolicy.type } });
  await audit(tx, actor, { action: 'deal.invitation_accepted', entityType: 'external_deal', entityId: deal.id });
  await notify(tx, { event: 'EXTERNAL_DEAL_ACCEPTED', userIds: [deal.buyerId, deal.sellerUserId!], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
}

export const changeRequestSchema = z.object({ message: z.string().trim().min(3, 'اكتب التعديل المطلوب').max(1000) });

/** Buyer reviews the seller's offer: accept it, request a change (return policy), or reject the deal. */
export async function respondToOffer(actor: Actor, dealId: string, version: number, decision: 'ACCEPT' | 'REQUEST_CHANGE' | 'REJECT', change?: { returnPolicy?: unknown; message: string }) {
  const userId = requireUser(actor);
  if (decision === 'ACCEPT') {
    const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
    await requireApprovedIdentity(db, actor, 'DEAL_ACCEPTANCE');
  }
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.buyerId !== userId) throw forbidden();
    if (decision === 'ACCEPT' && deal.agreedVersion === version && (deal.status === 'ACCEPTED' || deal.status === 'PAYMENT_PENDING')) return { status: deal.status }; // idempotent
    if (deal.status !== 'OFFER_PENDING_BUYER') throw invalidState('مفيش عرض مستني ردك');
    const [v] = await tx.select().from(dealTermsVersions).where(and(eq(dealTermsVersions.dealId, deal.id), eq(dealTermsVersions.version, version))).for('update');
    if (!v || v.status !== 'PROPOSED' || v.proposedBy !== 'SELLER') throw invalidState('العرض ده مبقاش قائم، راجع آخر نسخة');
    if (decision === 'ACCEPT') {
      await finalizeTerms(tx, actor, deal, v);
      return { status: 'PAYMENT_PENDING' };
    }
    if (decision === 'REJECT') {
      await closeOpenVersions(tx, deal.id, 'REJECTED');
      await tx.update(dealInvitations).set({ status: 'REJECTED', respondedAt: new Date() }).where(and(eq(dealInvitations.dealId, deal.id), eq(dealInvitations.status, 'PENDING')));
      await moveDeal(tx, actor, deal, 'CANCELLED', { cancelledAt: new Date(), cancelReason: 'رفض المشتري عرض البائع' });
      await audit(tx, actor, { action: 'deal.offer_rejected_by_buyer', entityType: 'external_deal', entityId: deal.id, newValues: { version } });
      if (deal.sellerUserId) await notify(tx, { event: 'EXTERNAL_DEAL_OFFER_REJECTED', userIds: [deal.sellerUserId], vars: { deal: dealRef(deal.number), reason: 'رفض المشتري العرض' }, link: `/account/deals/${deal.id}` });
      return { status: 'CANCELLED' };
    }
    // A text-only change must preserve the offered policy, not silently waive voluntary returns.
    const policy = parse(returnPolicySchema, change?.returnPolicy ?? (v.terms as unknown as Terms).returnPolicy);
    const { message } = parse(changeRequestSchema, { message: change?.message ?? '' });
    const t = v.terms as unknown as Terms;
    const proposed: Terms = { ...t, returnPolicy: { ...policy, legalNoticeVersion: t.returnPolicy.legalNoticeVersion } };
    await closeOpenVersions(tx, deal.id, 'SUPERSEDED');
    const nv = await nextVersion(tx, deal.id);
    await tx.insert(dealTermsVersions).values({ dealId: deal.id, version: nv, proposedBy: 'BUYER', proposedByUserId: userId, terms: proposed, message });
    await moveDeal(tx, actor, deal, 'CHANGE_REQUESTED');
    await audit(tx, actor, { action: 'deal.change_requested', entityType: 'external_deal', entityId: deal.id, newValues: { version: nv, returnPolicy: policy.type, windowDays: policy.windowDays } });
    if (deal.sellerUserId) await notify(tx, { event: 'EXTERNAL_DEAL_ACCEPTED', userIds: [deal.sellerUserId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    return { status: 'CHANGE_REQUESTED', version: nv };
  });
}

/** Seller answers a buyer's change request: accept it as-is (both agreed) or reject it (previous offer stands). Counter = submitSellerOffer. */
export async function respondToChangeRequest(actor: Actor, dealId: string, version: number, decision: 'ACCEPT' | 'REJECT') {
  const userId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.sellerUserId !== userId) throw forbidden();
    if (decision === 'ACCEPT' && deal.agreedVersion === version && (deal.status === 'ACCEPTED' || deal.status === 'PAYMENT_PENDING')) return { status: deal.status };
    if (deal.status !== 'CHANGE_REQUESTED') throw invalidState('مفيش طلب تعديل مستني ردك');
    const [v] = await tx.select().from(dealTermsVersions).where(and(eq(dealTermsVersions.dealId, deal.id), eq(dealTermsVersions.version, version))).for('update');
    if (!v || v.status !== 'PROPOSED' || v.proposedBy !== 'BUYER') throw invalidState('طلب التعديل مبقاش قائم');
    if (decision === 'ACCEPT') {
      await finalizeTerms(tx, actor, deal, v);
      return { status: 'PAYMENT_PENDING' };
    }
    // Reject the change: the seller's last offer is re-proposed as a new version (history kept).
    const [lastSeller] = await tx.select().from(dealTermsVersions).where(and(eq(dealTermsVersions.dealId, deal.id), eq(dealTermsVersions.proposedBy, 'SELLER'))).orderBy(desc(dealTermsVersions.version)).limit(1);
    await tx.update(dealTermsVersions).set({ status: 'REJECTED', respondedAt: new Date() }).where(eq(dealTermsVersions.id, v.id));
    const nv = await nextVersion(tx, deal.id);
    await tx.insert(dealTermsVersions).values({ dealId: deal.id, version: nv, proposedBy: 'SELLER', proposedByUserId: userId, terms: lastSeller.terms, message: 'البائع رفض التعديل المطلوب — العرض السابق لسه قائم' });
    await moveDeal(tx, actor, deal, 'OFFER_PENDING_BUYER');
    await audit(tx, actor, { action: 'deal.change_rejected', entityType: 'external_deal', entityId: deal.id, newValues: { rejectedVersion: version, reproposedVersion: nv } });
    await notify(tx, { event: 'EXTERNAL_DEAL_ACCEPTED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    return { status: 'OFFER_PENDING_BUYER', version: nv };
  });
}

export async function termsHistory(actor: Actor, dealId: string) {
  await dealGraph(actor, dealId); // authorization
  return db.select().from(dealTermsVersions).where(eq(dealTermsVersions.dealId, dealId)).orderBy(asc(dealTermsVersions.version));
}

/** Reject: anyone signed in holding a still-unbound link, or the bound seller from the deal page. */
export async function rejectInvitation(actor: Actor, ref: { token?: string; dealId?: string }, reason: string) {
  const userId = requireUser(actor);
  const why = requireReason(reason);
  await db.transaction(async (tx) => {
    const [inv] = ref.token
      ? await tx.select().from(dealInvitations).where(eq(dealInvitations.tokenHash, sha256(ref.token))).for('update')
      : await tx.select().from(dealInvitations).where(and(eq(dealInvitations.dealId, ref.dealId ?? ''), eq(dealInvitations.boundUserId, userId))).for('update');
    // A link already bound to the seller no longer expires (the seller has joined); unbound links do.
    if (!inv || inv.status !== 'PENDING' || (!inv.boundUserId && inv.expiresAt < new Date())) throw invalidState('الدعوة مش صالحة أو منتهية الصلاحية');
    if (inv.boundUserId && inv.boundUserId !== userId) throw forbidden('الدعوة دي مرتبطة بحساب تاني');
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, inv.dealId)).for('update');
    if (deal.buyerId === userId) throw forbidden();
    if (deal.status !== 'INVITED' && deal.status !== 'SELLER_JOINED') throw invalidState('مينفعش ترفض الصفقة في حالتها دي');
    await tx.update(dealInvitations).set({ status: 'REJECTED', respondedAt: new Date(), respondedBy: userId, rejectReason: why }).where(eq(dealInvitations.id, inv.id));
    await moveDeal(tx, actor, deal, 'CANCELLED', { cancelledAt: new Date(), cancelReason: `رفض البائع: ${why}` }, why);
    await audit(tx, actor, { action: 'deal.rejected_by_seller', entityType: 'external_deal', entityId: deal.id, reason: why });
    await notify(tx, { event: 'EXTERNAL_DEAL_REJECTED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number), reason: why }, link: `/account/deals/${deal.id}` });
  });
}

/** Background: mark lapsed invitations EXPIRED (audited) so the lifecycle is explicit. */
export async function expireDealInvitations(now = new Date()) {
  const rows = await db.select().from(dealInvitations).where(and(eq(dealInvitations.status, 'PENDING'), isNull(dealInvitations.boundUserId), lt(dealInvitations.expiresAt, now)));
  for (const inv of rows) {
    await db.transaction(async (tx) => {
      const n = await tx.update(dealInvitations).set({ status: 'EXPIRED' }).where(and(eq(dealInvitations.id, inv.id), eq(dealInvitations.status, 'PENDING'), isNull(dealInvitations.boundUserId))).returning({ id: dealInvitations.id });
      if (n.length) await audit(tx, SYSTEM_ACTOR, { action: 'deal.invitation_expired', entityType: 'external_deal', entityId: inv.dealId });
    });
  }
  return rows.length;
}

export async function cancelDeal(actor: Actor, dealId: string, reason: string) {
  const why = requireReason(reason);
  await db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (!['DRAFT', 'INVITED', 'SELLER_JOINED', 'OFFER_PENDING_BUYER', 'CHANGE_REQUESTED', 'ACCEPTED', 'PAYMENT_PENDING'].includes(deal.status)) throw invalidState('مينفعش تلغي الصفقة بعد ما الدفع اتبعت. لو فيه مشكلة افتح نزاع');
    const [p] = await tx.select().from(payments).where(eq(payments.dealId, deal.id)).for('update');
    if (p && p.status !== 'AWAITING_PAYMENT' && p.status !== 'REJECTED') throw invalidState('فيه إثبات دفع لسه بيتراجع');
    if (p) {
      await transition(tx, actor, paymentMachine, p.id, p.status, 'CANCELLED', why);
      await tx.update(payments).set({ status: 'CANCELLED' }).where(eq(payments.id, p.id));
    }
    await tx.update(dealInvitations).set({ status: 'REVOKED' }).where(and(eq(dealInvitations.dealId, deal.id), eq(dealInvitations.status, 'PENDING')));
    await moveDeal(tx, actor, deal, 'CANCELLED', { cancelledAt: new Date(), cancelReason: why }, why);
    await audit(tx, actor, { action: 'deal.cancelled', entityType: 'external_deal', entityId: deal.id, reason: why });
  });
}

/** Buyer chooses how to pay → manual payment record created (same verification flow as orders). */
export async function startDealPayment(actor: Actor, dealId: string, method: PaymentMethodCode) {
  // Protected Deals are always prepaid and held by EDMN: cash on delivery would hand the goods over before the
  // money is secured. Refused explicitly, whatever the payment-method settings say.
  if (method === 'COD') throw validation('الدفع عند الاستلام مش متاح للصفقات المحمية. اختار طريقة دفع تانية');
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'DEAL_PAYMENT');
  return db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (deal.status !== 'PAYMENT_PENDING') throw invalidState('الصفقة مش مستنية دفع');
    // SAFE-DEALS (SERVICE/ADVANCE only): the paying side must have a verified mobile number. PRODUCT keeps
    // its existing requirements untouched.
    if (!usesHandoverOtp(deal.dealType)) await requireVerifiedMobile(tx, actor.userId!);
    const { assertTransactionsOpen } = await import('@/server/ops/commerce-gate');
    await assertTransactionsOpen(tx);
    const { assertPilotAllowed } = await import('@/server/ops/pilot');
    await assertPilotAllowed(tx, deal.buyerId, 'DEAL', deal.buyerPays);
    const [existing] = await tx.select().from(payments).where(eq(payments.dealId, deal.id)).for('update');
    if (existing) {
      // A deal has no stock to release: an elapsed payment window is simply reopened (audited) so the
      // buyer is never stuck between "expired" and "cannot start a new payment".
      if (existing.status === 'AWAITING_PAYMENT' && existing.dueAt < new Date()) {
        const hours = await getSetting('payments.paymentWindowHours', tx);
        const dueAt = new Date(Date.now() + hours * 3600_000);
        await tx.update(payments).set({ dueAt }).where(eq(payments.id, existing.id));
        await audit(tx, actor, { action: 'payment.window_reopened', entityType: 'payment', entityId: existing.id, newValues: { dueAt: dueAt.toISOString() } });
        return { ...existing, dueAt };
      }
      return existing;
    }
    // PKG-WALLET-02: wallet funding — gated by wallet.topUpEnabled, no transfer destinations.
    const isWallet = method === 'WALLET';
    if (isWallet) {
      if (!(await getSetting('wallet.topUpEnabled', tx))) throw validation('الدفع من المحفظة مش متاح حاليًا');
    } else {
      const [m] = await tx.select().from(paymentMethods).where(eq(paymentMethods.code, method));
      if (!m?.isEnabled) throw validation('طريقة الدفع دي مش متاحة');
    }
    const dests = isWallet
      ? []
      : await tx.select().from(paymentDestinations).where(and(eq(paymentDestinations.methodCode, method), offeredDestinations(await realMoneyEnabled(tx)))).orderBy(asc(paymentDestinations.sortOrder));
    if (!isWallet && !dests.length) throw validation('طريقة الدفع دي مش جاهزة دلوقتي');
    const hours = await getSetting('payments.paymentWindowHours', tx);
    const [p] = await tx
      .insert(payments)
      .values({
        dealId: deal.id,
        payerUserId: deal.buyerId,
        isTest: !(await realMoneyEnabled(tx)),
        method,
        destinationId: isWallet ? null : dests[0].id,
        destinationSnapshot: isWallet ? [] : dests.map((x) => ({ label: x.label, details: x.details, instructions: x.instructionsAr, isTest: x.isTest })),
        amountDue: deal.buyerPays!,
        dueAt: new Date(Date.now() + hours * 3600_000),
      })
      .returning();
    await recordTransition(tx, actor, 'payment', p.id, null, 'AWAITING_PAYMENT');
    // PKG-WALLET-02: wallet funding settles inside this transaction (rolls back on low balance).
    if (isWallet) {
      const { payDealWithWallet } = await import('@/server/modules/finance/wallet-spend');
      await payDealWithWallet(tx, actor, deal, p);
    }
    return p;
  });
}

/** Seller reports delivery/hand-over with optional proof. */
export async function markDealDelivered(actor: Actor, dealId: string, note: string, proof: { data: Buffer; name: string }[] = []) {
  const userId = requireUser(actor);
  const responseWindowHours = await getSetting('safeDeals.responseWindowHours');
  await db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.sellerUserId !== userId) throw forbidden();
    if (deal.status !== 'ACTIVE') throw invalidState('تقدر تسجّل الشحن بس بعد تأكيد الدفع');
    // SERVICE/ADVANCE have no physical handover: the seller's documented declaration is the evidence.
    const declared = !usesHandoverOtp(deal.dealType);
    if (declared) {
      const problem = deliveryDeclarationProblem(deal.dealType, note ?? '', proof.length);
      if (problem) throw validation(problem);
      if (deal.dealType === 'ADVANCE' && deal.handoverAt && Date.now() < deal.handoverAt.getTime()) {
        throw invalidState('ميعاد التسليم المتفق عليه لسه مجاش');
      }
    }
    for (const f of proof.slice(0, 6)) {
      const s = await storeUpload(tx, actor, { purpose: 'DEAL_EVIDENCE', data: f.data, originalName: f.name });
      await tx.insert(dealEvidence).values({ dealId: deal.id, fileId: s.id, kind: 'DELIVERY_PROOF', uploadedBy: userId, note: note.slice(0, 300) });
    }
    if (declared) {
      const now = new Date();
      await moveDeal(tx, actor, deal, 'DELIVERED', {
        deliveredAt: now,
        deliveryNote: note.trim(),
        deliveryBasis: 'SELLER_DECLARED',
        deliveryAttempt: deal.deliveryAttempt + 1,
        handoverVerifiedAt: null,
        handoverOtpId: null,
        deliveryConflictAt: null,
      });
      // No code exists to verify: the declaration opens the buyer's response window immediately, so the
      // deal can never sit in ACTIVE with the money held waiting for an OTP nobody can produce.
      const due = dealResponseDueAt({
        dealType: deal.dealType,
        handoverVerifiedAt: null,
        deliveredAt: now,
        handoverAt: deal.handoverAt,
        inspectionDays: deal.inspectionDays,
        responseWindowHours,
      });
      await moveDeal(tx, actor, { ...deal, status: 'DELIVERED' }, 'BUYER_CONFIRMATION_PENDING', { buyerResponseDueAt: due });
      await audit(tx, actor, { action: 'deal.delivery_declared', entityType: 'external_deal', entityId: deal.id, newValues: { dealType: deal.dealType, deliveryAttempt: deal.deliveryAttempt + 1, proofFiles: proof.length, buyerResponseDueAt: due?.toISOString() ?? null } });
      // Its own template: EXTERNAL_DEAL_DELIVERED talks about shipping and a handover code, which do not exist here.
      await notify(tx, { event: 'EXTERNAL_DEAL_DELIVERY_DECLARED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number), due: due ? formatDate(due) : '—' }, link: `/account/deals/${deal.id}` });
      return;
    }
    // "Delivered" here means shipped / out for handover. It moves NO money; the buyer's handover code
    // is issued now and must be verified at the physical handover.
    await moveDeal(tx, actor, deal, 'DELIVERED', {
      deliveredAt: new Date(),
      deliveryNote: note?.trim() || null,
      deliveryAttempt: deal.deliveryAttempt + 1,
      // A (re)shipment starts a fresh handover; earlier handover evidence stays in the OTP history.
      handoverVerifiedAt: null,
      handoverOtpId: null,
      deliveryConflictAt: null,
    });
    await audit(tx, actor, { action: 'deal.shipped', entityType: 'external_deal', entityId: deal.id, newValues: { deliveryAttempt: deal.deliveryAttempt + 1, proofFiles: proof.length } });
    await notify(tx, { event: 'EXTERNAL_DEAL_DELIVERED', userIds: [deal.buyerId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    await issueDeliveryOtpTx(tx, actor, { ...deal, deliveryAttempt: deal.deliveryAttempt + 1 }, 'deal.delivery_otp_issued');
  });
}

/* ───────── Delivery handover OTP ───────── */

async function requireDealParty(dealId: string, userId: string): Promise<'BUYER' | 'SELLER'> {
  const [d] = await db.select({ buyerId: externalDeals.buyerId, sellerUserId: externalDeals.sellerUserId }).from(externalDeals).where(eq(externalDeals.id, dealId));
  if (!d) throw notFound('الصفقة');
  if (d.buyerId === userId) return 'BUYER';
  if (d.sellerUserId === userId) return 'SELLER';
  throw forbidden();
}

const ACTIVE_OTP = (dealId: string) => and(eq(dealDeliveryOtps.dealId, dealId), isNull(dealDeliveryOtps.usedAt), isNull(dealDeliveryOtps.invalidatedAt));

/**
 * Issue a fresh handover code for the BUYER (any previous usable code is invalidated first). The code
 * goes to the buyer by SMS through the notification abstraction; only its HMAC is stored. Nothing in
 * the return value, audit log, in-app notification or logs contains the code.
 */
async function issueDeliveryOtpTx(tx: DbOrTx, actor: Actor, deal: Deal, auditAction: 'deal.delivery_otp_issued' | 'deal.delivery_otp_regenerated') {
  const prev = await tx.update(dealDeliveryOtps).set({ invalidatedAt: new Date(), invalidReason: 'REGENERATED' }).where(ACTIVE_OTP(deal.id)).returning({ id: dealDeliveryOtps.id });
  const ttlHours = await getSetting('deals.deliveryOtpTtlHours', tx);
  const maxAttempts = await getSetting('deals.deliveryOtpMaxAttempts', tx);
  const id = randomUUID();
  const code = generateDeliveryCode();
  const expiresAt = new Date(Date.now() + ttlHours * 3600_000);
  await tx.insert(dealDeliveryOtps).values({
    id,
    dealId: deal.id,
    buyerId: deal.buyerId,
    deliveryAttempt: Math.max(1, deal.deliveryAttempt),
    codeHash: deliveryCodeHash(deal.id, id, code, CURRENT_OTP_HASH_VERSION),
    codeHashVersion: CURRENT_OTP_HASH_VERSION,
    buyerCodeEnc: sealBuyerCode(deal.id, id, code),
    testCodeEnc: deliveryOtpTestMode() ? encryptJson(code) : null,
    expiresAt,
    maxAttempts,
    issuedBy: actor.userId ?? null,
  });
  const [buyer] = await tx.select({ phone: users.phone }).from(users).where(eq(users.id, deal.buyerId));
  if (buyer?.phone) {
    const body = `رمز استلام صفقة اضمن #${dealRef(deal.number)}: ${code} — متدّيهوش لحد غير لما تستلم المنتج فعلًا. صالح لحد ${formatDate(expiresAt, true)}.`;
    await tx.insert(outboundMessages).values(protectOutboxRow({ channel: 'SMS', recipient: buyer.phone, body, event: 'DEAL_DELIVERY_OTP' }));
    await enqueueJob(tx, 'outbound.flush', {}, { dedupeKey: 'outbound.flush' });
  }
  await audit(tx, actor, { action: auditAction, entityType: 'external_deal', entityId: deal.id, newValues: { otpId: id, deliveryAttempt: Math.max(1, deal.deliveryAttempt), expiresAt: expiresAt.toISOString(), maxAttempts, invalidatedPrevious: prev.length } });
  return { otpId: id, expiresAt };
}

/** Total wrong-or-right guesses ever made on a deal's delivery codes. A security bound, not a business value. */
export const DEAL_OTP_LIFETIME_GUESSES = 30;
/**
 * SEC-195 (L4): cumulative guess budget of ONE seller account across ALL deals in a rolling 24h. The per-deal rate limit
 * (10 / 15 min) and the per-deal lifetime budget above do not stop one account working through many deals, so this one
 * counts persisted failure audits (survives restarts and a Redis outage, unlike the rate-limit buckets).
 */
export const SELLER_OTP_DAILY_FAILURES = 40;
async function sellerOtpFailures24h(tx: DbOrTx, userId: string): Promise<number> {
  const r = await tx.execute<{ n: string }>(sql`select count(*)::text n from audit_logs where actor_user_id = ${userId} and action = 'deal.delivery_otp_failed' and created_at > now() - interval '24 hours'`);
  return Number(r.rows[0]?.n ?? 0);
}
async function dealOtpGuesses(tx: DbOrTx, dealId: string): Promise<number> {
  const r = await tx.execute<{ n: string }>(sql`select coalesce(sum(attempts), 0)::text n from deal_delivery_otps where deal_id = ${dealId}`);
  return Number(r.rows[0]?.n ?? 0);
}

/** Buyer (or the bound seller, on the buyer's behalf) asks for a new code; it is always sent to the BUYER. */
export async function regenerateDeliveryOtp(actor: Actor, dealId: string) {
  const userId = requireUser(actor);
  await requireDealParty(dealId, userId);
  if (!(await hit(`deal-otp-issue:${dealId}`, 5, 3600))) throw new DomainError('RATE_LIMITED', 'طلبت رموز كتير. جرّب تاني بعد شوية');
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.buyerId !== userId && deal.sellerUserId !== userId) throw forbidden();
    if (deal.status !== 'DELIVERED') throw invalidState('رمز الاستلام بيبقى متاح بس بعد الشحن وقبل التحقق من التسليم');
    if ((await dealOtpGuesses(tx, deal.id)) >= DEAL_OTP_LIFETIME_GUESSES) throw invalidState('عدد محاولات إدخال رمز الاستلام للصفقة دي خلص. كلّم الدعم لمراجعة التسليم.');
    const r = await issueDeliveryOtpTx(tx, actor, deal, 'deal.delivery_otp_regenerated');
    return { expiresAt: r.expiresAt };
  });
}

type VerifyOutcome = { ok: true } | { ok: false; error: DomainError };

/**
 * The seller / courier enters the code the buyer handed over. Rate-limited per deal and per user,
 * limited attempts per code, single use, row-locked (concurrent submissions verify at most once).
 * Success moves the deal to DELIVERY_HANDOVER_VERIFIED only — funds stay held.
 */
export async function verifyDeliveryOtp(actor: Actor, dealId: string, code: string) {
  const userId = requireUser(actor);
  // Authorize before counting, so strangers cannot exhaust a deal's verification quota.
  const party = await requireDealParty(dealId, userId);
  if (party !== 'SELLER') throw forbidden('إدخال رمز الاستلام متاح لبائع الصفقة فقط');
  await enforce(`deal-otp-verify:${dealId}`, 10, 900);
  await enforce(`deal-otp-verify-user:${userId}`, 20, 900);
  const candidate = String(code ?? '').trim();
  const outcome: VerifyOutcome = await db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) return { ok: false, error: notFound('الصفقة') };
    if (deal.sellerUserId !== userId) return { ok: false, error: forbidden('إدخال رمز الاستلام متاح لبائع الصفقة فقط') };
    if (deal.status !== 'DELIVERED') return { ok: false, error: invalidState(deal.handoverVerifiedAt ? 'التسليم اتأكد مسبقًا' : 'مينفعش تتحقق من التسليم في حالة الصفقة دي') };
    // Lifetime guess budget per deal across ALL codes (F-10): regenerating never resets it.
    if ((await dealOtpGuesses(tx, deal.id)) >= DEAL_OTP_LIFETIME_GUESSES) return { ok: false, error: invalidState('عدد محاولات إدخال رمز الاستلام للصفقة دي خلص. كلّم الدعم لمراجعة التسليم.') };
    // SEC-195: cumulative lock across deals for this seller account.
    if ((await sellerOtpFailures24h(tx, userId)) >= SELLER_OTP_DAILY_FAILURES) return { ok: false, error: new DomainError('RATE_LIMITED', 'محاولات إدخال رموز الاستلام الغلط وصلت للحد اليومي. كلّم الدعم لمراجعة حسابك') };
    const [otp] = await tx.select().from(dealDeliveryOtps).where(ACTIVE_OTP(deal.id)).for('update');
    if (!otp || otp.buyerId !== deal.buyerId) return { ok: false, error: invalidState('لا يوجد رمز صالح. اطلب من المشتري رمزًا جديدًا') };
    const now = new Date();
    if (otp.expiresAt <= now) {
      await tx.update(dealDeliveryOtps).set({ invalidatedAt: now, invalidReason: 'EXPIRED' }).where(eq(dealDeliveryOtps.id, otp.id));
      await audit(tx, actor, { action: 'deal.delivery_otp_expired', entityType: 'external_deal', entityId: deal.id, newValues: { otpId: otp.id } });
      return { ok: false, error: invalidState('انتهت صلاحية رمز الاستلام. اطلب رمز جديد') };
    }
    const attempts = otp.attempts + 1;
    if (!deliveryCodeMatches(otp.codeHash, deal.id, otp.id, candidate, otp.codeHashVersion)) {
      const locked = attempts >= otp.maxAttempts;
      await tx
        .update(dealDeliveryOtps)
        .set({ attempts, lastAttemptAt: now, ...(locked ? { invalidatedAt: now, invalidReason: 'LOCKED' as const } : {}) })
        .where(eq(dealDeliveryOtps.id, otp.id));
      await audit(tx, actor, { action: 'deal.delivery_otp_failed', entityType: 'external_deal', entityId: deal.id, newValues: { otpId: otp.id, attempt: attempts, maxAttempts: otp.maxAttempts, locked } });
      // SEC-195 (L4) — cumulative lock. (a) Per deal: when the lifetime budget is spent, the code is closed and the deal goes to
      // Operations review (the same DELIVERY_EXCEPTION dispute + hold a party can open), instead of only refusing further guesses.
      if ((await dealOtpGuesses(tx, deal.id)) >= DEAL_OTP_LIFETIME_GUESSES) {
        await tx.update(dealDeliveryOtps).set({ invalidatedAt: now, invalidReason: 'CLOSED' }).where(and(eq(dealDeliveryOtps.id, otp.id), isNull(dealDeliveryOtps.invalidatedAt)));
        await audit(tx, actor, { action: 'deal.delivery_otp_budget_exhausted', entityType: 'external_deal', entityId: deal.id, newValues: { guesses: DEAL_OTP_LIFETIME_GUESSES } });
        await openDeliveryReview(tx, actor, deal, 'DELIVERY_EXCEPTION', 'استُنفدت كل محاولات إدخال رمز الاستلام للصفقة (قفل تراكمي) — مراجعة الإدارة مطلوبة');
      }
      // (b) Per seller account across deals: flag the account once when the daily budget is spent.
      if ((await sellerOtpFailures24h(tx, userId)) >= SELLER_OTP_DAILY_FAILURES) {
        const [open] = await tx.select({ id: riskFlags.id }).from(riskFlags).where(and(eq(riskFlags.entityType, 'user'), eq(riskFlags.entityId, userId), eq(riskFlags.code, 'DELIVERY_CODE_GUESSING'), eq(riskFlags.status, 'OPEN'))).limit(1);
        if (!open) {
          await tx.insert(riskFlags).values({ entityType: 'user', entityId: userId, code: 'DELIVERY_CODE_GUESSING', severity: 'HIGH', note: 'محاولات كتير غلط لإدخال رموز استلام صفقات في 24 ساعة', meta: { dealId: deal.id, limit: SELLER_OTP_DAILY_FAILURES } });
          await audit(tx, actor, { action: 'deal.delivery_otp_daily_budget_exhausted', entityType: 'user', entityId: userId, newValues: { limit: SELLER_OTP_DAILY_FAILURES } });
        }
      }
      return {
        ok: false,
        error: validation(locked ? 'تم تجاوز عدد المحاولات. اطلب من المشتري رمزًا جديدًا' : `رمز الاستلام غير صحيح (فاضل ${otp.maxAttempts - attempts} محاولة)`),
      };
    }
    await tx.update(dealDeliveryOtps).set({ attempts, lastAttemptAt: now, usedAt: now, usedBy: userId }).where(eq(dealDeliveryOtps.id, otp.id));
    // The buyer's response window starts at the verified handover (server time) and is never restarted:
    // 24 hours, or the inspection period agreed in the deal terms when that is longer (terms are authoritative).
    const windowMs = Math.max(BUYER_RESPONSE_HOURS * 3600_000, (deal.inspectionDays ?? 0) * 86400_000);
    await moveDeal(tx, actor, deal, 'DELIVERY_HANDOVER_VERIFIED', { handoverVerifiedAt: now, handoverOtpId: otp.id, deliveryBasis: 'OTP_VERIFIED', buyerResponseDueAt: new Date(now.getTime() + windowMs) });
    await audit(tx, actor, { action: 'deal.delivery_otp_verified', entityType: 'external_deal', entityId: deal.id, newValues: { otpId: otp.id, attempt: attempts, deliveryAttempt: otp.deliveryAttempt } });
    await notify(tx, { event: 'DEAL_HANDOVER_VERIFIED', userIds: [deal.buyerId, deal.sellerUserId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
    return { ok: true };
  });
  if (!outcome.ok) throw outcome.error;
  return { status: 'DELIVERY_HANDOVER_VERIFIED' as const };
}

/**
 * The BUYER's view of the current code: status, expiry and attempts left. The code itself is returned
 * only in staging / development test mode (production never keeps a recoverable copy). Never callable
 * by the seller or anyone else.
 */
export async function deliveryOtpForBuyer(actor: Actor, dealId: string) {
  const userId = requireUser(actor);
  const [deal] = await db.select({ buyerId: externalDeals.buyerId, status: externalDeals.status }).from(externalDeals).where(eq(externalDeals.id, dealId));
  if (!deal) throw notFound('الصفقة');
  if (deal.buyerId !== userId) throw forbidden();
  if (deal.status !== 'DELIVERED') return null;
  const [otp] = await db.select().from(dealDeliveryOtps).where(ACTIVE_OTP(dealId));
  if (!otp || otp.buyerId !== userId) return { active: false as const };
  const expired = otp.expiresAt <= new Date();
  return {
    active: !expired,
    expiresAt: otp.expiresAt,
    attemptsLeft: otp.maxAttempts - otp.attempts,
    testCode: !expired && deliveryOtpTestMode() && otp.testCodeEnc ? decryptJson<string>(otp.testCodeEnc) : null,
  };
}

/**
 * The authenticated BUYER's in-app view of the CURRENT handover code (Phase 1 product decision: the code is available
 * inside the EDMN Customer App; SMS stays a fallback channel). Buyer only — never the seller, staff or support (a staff
 * actor is refused even with every permission). Rate-limited per buyer and per deal; the reveal is audited WITHOUT the
 * code. Returns null when there is no usable code (not shipped yet, used, expired, locked or a legacy code issued
 * before the sealed copy existed — the buyer then uses SMS or asks for a new code).
 */
export async function revealDeliveryOtpForBuyer(actor: Actor, dealId: string) {
  if (actor.type !== 'CUSTOMER') throw forbidden('رمز الاستلام متاح للمشتري نفسه فقط');
  const userId = requireUser(actor);
  const [d] = await db.select({ buyerId: externalDeals.buyerId }).from(externalDeals).where(eq(externalDeals.id, dealId));
  if (!d) throw notFound('الصفقة');
  if (d.buyerId !== userId) throw forbidden('رمز الاستلام متاح للمشتري نفسه فقط');
  await enforce(`deal-otp-reveal-user:${userId}`, 20, 900);
  await enforce(`deal-otp-reveal:${dealId}`, 10, 900);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId));
    if (deal.status !== 'DELIVERED') return null;
    const [otp] = await tx.select().from(dealDeliveryOtps).where(ACTIVE_OTP(deal.id));
    if (!otp || otp.buyerId !== userId || !otp.buyerCodeEnc || otp.expiresAt <= new Date()) return null;
    const code = openBuyerCode(deal.id, otp.id, otp.buyerCodeEnc);
    await audit(tx, actor, { action: 'deal.delivery_otp_viewed_by_buyer', entityType: 'external_deal', entityId: deal.id, newValues: { otpId: otp.id } });
    return { code, expiresAt: otp.expiresAt, attemptsLeft: otp.maxAttempts - otp.attempts };
  });
}

/** Handover evidence for parties / staff — never includes the code or its hash. */
export async function deliveryOtpEvents(dealId: string) {
  return db
    .select({
      id: dealDeliveryOtps.id,
      deliveryAttempt: dealDeliveryOtps.deliveryAttempt,
      createdAt: dealDeliveryOtps.createdAt,
      expiresAt: dealDeliveryOtps.expiresAt,
      attempts: dealDeliveryOtps.attempts,
      maxAttempts: dealDeliveryOtps.maxAttempts,
      lastAttemptAt: dealDeliveryOtps.lastAttemptAt,
      usedAt: dealDeliveryOtps.usedAt,
      invalidatedAt: dealDeliveryOtps.invalidatedAt,
      invalidReason: dealDeliveryOtps.invalidReason,
    })
    .from(dealDeliveryOtps)
    .where(eq(dealDeliveryOtps.dealId, dealId))
    .orderBy(asc(dealDeliveryOtps.createdAt));
}

/** Job: mark lapsed handover codes EXPIRED (audited). */
export async function expireDeliveryOtps(now = new Date()) {
  const rows = await db.select({ id: dealDeliveryOtps.id, dealId: dealDeliveryOtps.dealId }).from(dealDeliveryOtps).where(and(isNull(dealDeliveryOtps.usedAt), isNull(dealDeliveryOtps.invalidatedAt), lt(dealDeliveryOtps.expiresAt, now)));
  for (const r of rows) {
    await db.transaction(async (tx) => {
      const n = await tx.update(dealDeliveryOtps).set({ invalidatedAt: now, invalidReason: 'EXPIRED' }).where(and(eq(dealDeliveryOtps.id, r.id), isNull(dealDeliveryOtps.usedAt), isNull(dealDeliveryOtps.invalidatedAt))).returning({ id: dealDeliveryOtps.id });
      if (n.length) await audit(tx, SYSTEM_ACTOR, { action: 'deal.delivery_otp_expired', entityType: 'external_deal', entityId: r.dealId, newValues: { otpId: r.id } });
    });
  }
  return rows.length;
}

const HOLD_FLAG_CODES = ['DELIVERY_CONFLICT', 'DELIVERY_EXCEPTION', 'ADMIN_HOLD'];

async function openDeliveryReview(tx: DbOrTx, actor: Actor, deal: Deal, kind: 'DELIVERY_CONFLICT' | 'DELIVERY_EXCEPTION', description: string) {
  const { openDisputeTx } = await import('@/server/modules/postpurchase/disputes');
  const dispute = await openDisputeTx(tx, actor, { dealId: deal.id, reasonCode: kind, description, claimantUserId: actor.userId! });
  await tx.insert(riskFlags).values({
    entityType: 'external_deal',
    entityId: deal.id,
    code: kind,
    severity: 'HIGH',
    note: kind === 'DELIVERY_CONFLICT' ? 'المشتري أفاد بعدم الاستلام رغم التحقق برمز الاستلام' : 'تعذر إتمام التحقق برمز الاستلام',
    meta: { disputeId: dispute.id, handoverOtpId: deal.handoverOtpId, handoverVerifiedAt: deal.handoverVerifiedAt?.toISOString() ?? null },
    createdBy: actor.userId ?? null,
  });
  await audit(tx, actor, { action: kind === 'DELIVERY_CONFLICT' ? 'deal.delivery_conflict' : 'deal.delivery_exception', entityType: 'external_deal', entityId: deal.id, newValues: { disputeId: dispute.id } });
  await notify(tx, { event: 'DEAL_DELIVERY_REVIEW', userIds: [deal.buyerId, deal.sellerUserId], vars: { deal: dealRef(deal.number) }, link: `/account/deals/${deal.id}` });
  return dispute;
}

/**
 * Buyer: "لم أستلم المنتج فعليًا". After a verified handover this is a DELIVERY_CONFLICT: the OTP is
 * evidence, not a judgment — funds stay held and Operations decides through the dispute.
 */
export async function reportNotReceived(actor: Actor, dealId: string, description: string) {
  const why = requireReason(description);
  const graceHours = await getSetting('safeDeals.deliveryGraceHours');
  return db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    // SERVICE/ADVANCE: a seller who never declares delivery would leave the money held forever, so after
    // `deliverBy + grace` the buyer may report non-delivery straight from ACTIVE. PRODUCT is unchanged.
    const escalationAt = deliveryEscalationAt({ dealType: deal.dealType, deliveryDeadline: deal.deliveryDeadline, handoverAt: deal.handoverAt, graceHours });
    const escalated = canEscalateNotReceived({ dealType: deal.dealType, status: deal.status, deliveredAt: deal.deliveredAt, escalationAt, now: new Date() });
    if (!escalated && !['DELIVERED', 'DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING'].includes(deal.status)) throw invalidState('مينفعش تبلّغ عن عدم الاستلام في حالة الصفقة دي');
    await tx.update(dealDeliveryOtps).set({ invalidatedAt: new Date(), invalidReason: 'CLOSED' }).where(ACTIVE_OTP(deal.id));
    if (deal.handoverVerifiedAt) {
      await tx.update(externalDeals).set({ deliveryConflictAt: new Date() }).where(eq(externalDeals.id, deal.id));
      return { conflict: true, dispute: await openDeliveryReview(tx, actor, deal, 'DELIVERY_CONFLICT', why) };
    }
    const { openDisputeTx } = await import('@/server/modules/postpurchase/disputes');
    return { conflict: false, dispute: await openDisputeTx(tx, actor, { dealId: deal.id, reasonCode: 'NOT_RECEIVED', description: why, claimantUserId: actor.userId! }) };
  });
}

/** Buyer or seller: the code cannot be used (no phone / lost / courier issue) → Operations review. Never releases funds. */
export async function reportDeliveryException(actor: Actor, dealId: string, description: string) {
  const userId = requireUser(actor);
  const why = requireReason(description);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.buyerId !== userId && deal.sellerUserId !== userId) throw forbidden();
    const legacyPending = deal.status === 'BUYER_CONFIRMATION_PENDING' && !deal.handoverVerifiedAt;
    if (deal.status !== 'DELIVERED' && !legacyPending) throw invalidState('طلب المراجعة بيبقى متاح بعد الشحن وقبل التحقق من التسليم');
    await tx.update(dealDeliveryOtps).set({ invalidatedAt: new Date(), invalidReason: 'CLOSED' }).where(ACTIVE_OTP(deal.id));
    return openDeliveryReview(tx, actor, deal, 'DELIVERY_EXCEPTION', why);
  });
}

/** Operations hold on a deal (admin, step-up). While held, the buyer's confirmation cannot release the payout. */
export async function setDealFinancialHold(actor: Actor, dealId: string, hold: boolean, reason: string) {
  if (!hasPermission(actor, 'deals.manage')) throw forbidden();
  requireStepUp(actor);
  const why = requireReason(reason);
  await db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    // Conflict of interest: a party to the deal can neither place nor lift its hold.
    if (deal.buyerId === actor.userId || deal.sellerUserId === actor.userId) throw forbidden('لا يمكنك تعديل تجميد صفقة أنت طرف فيها');
    if (deal.financialHold === hold) return;
    await tx.update(externalDeals).set({ financialHold: hold }).where(eq(externalDeals.id, deal.id));
    await audit(tx, actor, { action: hold ? 'deal.hold_set' : 'deal.hold_released', entityType: 'external_deal', entityId: deal.id, reason: why });
  });
}

async function postDealCompletion(tx: DbOrTx, actor: Actor, deal: Deal, refundToBuyer: number, approvalId: string) {
  const held = deal.buyerPays!;
  const remaining = held - refundToBuyer;
  const fee = Math.min(deal.feeAmount, remaining);
  const payout = remaining - fee;
  const lines = [
    { account: { code: 'DEAL_FUNDS_HELD' as const }, debit: held },
    ...(refundToBuyer > 0 ? [{ account: { code: 'CUSTOMER_REFUNDS_PAYABLE' as const }, credit: refundToBuyer }] : []),
    ...(payout > 0 ? [{ account: { code: 'DEAL_PAYOUTS_PAYABLE' as const }, credit: payout }] : []),
    ...(fee > 0
      ? refundToBuyer === 0 && deal.buyerFeeAmount + deal.sellerFeeAmount === fee && deal.buyerFeeAmount > 0
        ? [
            { account: { code: 'DEAL_FEE_REVENUE' as const }, credit: deal.buyerFeeAmount, memo: 'buyer guarantee fee' },
            ...(deal.sellerFeeAmount > 0 ? [{ account: { code: 'DEAL_FEE_REVENUE' as const }, credit: deal.sellerFeeAmount, memo: 'seller guarantee fee' }] : []),
          ]
        : [{ account: { code: 'DEAL_FEE_REVENUE' as const }, credit: fee }]
      : []),
  ];
  await postEntry(tx, actor, {
    entryType: 'DEAL_SETTLEMENT',
    sourceType: 'external_deal',
    sourceId: deal.id,
    idempotencyKey: `deal-settle:${deal.id}`,
    description: `تسوية الصفقة المحمية #${deal.number} بموافقة الإدارة`,
    approvalId,
    lines,
  });
  if (payout > 0) {
    await tx.insert(dealPayouts).values({ dealId: deal.id, payeeUserId: deal.sellerUserId, amount: payout }).onConflictDoNothing();
  }
  if (refundToBuyer > 0) {
    // Approved together with the release (one approval, enumerated balanced legs). The destination is the
    // ORIGINAL deal payment, frozen now: the payout can only go there.
    const destination = await dealPaymentDestination(tx, deal.id);
    if (!destination) throw invalidState('لا توجد دفعة أصلية للصفقة لتحديد وجهة الاسترداد');
    await tx
      .insert(refunds)
      .values({
        sourceType: 'DEAL',
        sourceId: deal.id,
        customerId: deal.buyerId,
        dealId: deal.id,
        amount: refundToBuyer,
        principalAmount: refundToBuyer,
        status: 'APPROVED',
        approvalId,
        approvedBy: actor.userId,
        approvedAt: new Date(),
        reason: 'قرار نزاع صفقة محمية (استرداد جزئي)',
        idempotencyKey: `DEAL:${deal.id}`,
        destinationSnapshot: destination,
        approvedDestination: destination,
        destinationApprovedBy: actor.userId,
        createdBy: actor.userId,
      })
      .onConflictDoNothing();
  }
  return { payout, fee };
}

/**
 * Buyer: "استلمت والمنتج مطابق" (explicit, after a VERIFIED OTP handover). Establishes the seller's
 * ENTITLEMENT only (receipt basis BUYER_CONFIRMED). Nothing is paid or released: the funds stay held
 * until an Admin approves the release. Exactly once (row lock).
 */
export async function confirmDealReceipt(actor: Actor, dealId: string) {
  return db.transaction(async (tx) => {
    const deal = await lockBuyerDeal(tx, actor, dealId);
    if (deal.status === 'COMPLETED' || deal.status === 'BUYER_CONFIRMED_RECEIPT' || deal.status === 'ENTITLED_AWAITING_RELEASE') return { alreadyCompleted: deal.status === 'COMPLETED', alreadyConfirmed: true };
    if (deal.status !== 'DELIVERY_HANDOVER_VERIFIED' && deal.status !== 'BUYER_CONFIRMATION_PENDING') {
      throw invalidState(usesHandoverOtp(deal.dealType) && deal.status === 'DELIVERED' ? 'لازم التسليم يتأكد برمز الاستلام الأول' : 'مينفعش تأكد الاستلام في حالة الصفقة دي');
    }
    // PRODUCT: the verified handover OTP is the evidence. SERVICE/ADVANCE: the seller's declaration is.
    if (usesHandoverOtp(deal.dealType)) {
      if (!deal.handoverVerifiedAt || !deal.handoverOtpId) throw invalidState('لازم التسليم يتأكد برمز الاستلام الأول');
    } else if (!deal.deliveredAt || !releaseBasisMatches(deal.dealType, deal.deliveryBasis)) {
      throw invalidState('لازم الطرف اللي سلّم يسجّل التسليم الأول');
    }
    const [pay] = await tx.select({ status: payments.status }).from(payments).where(eq(payments.dealId, deal.id));
    if (pay?.status !== 'CONFIRMED') throw invalidState('الدفع للصفقة دي لسه متأكدش');
    const now = new Date();
    await moveDeal(tx, actor, deal, 'BUYER_CONFIRMED_RECEIPT', { buyerConfirmedAt: now, receiptBasis: 'BUYER_CONFIRMED', entitledAt: now });
    await audit(tx, actor, { action: 'deal.receipt_confirmed', entityType: 'external_deal', entityId: deal.id, newValues: { receiptBasis: 'BUYER_CONFIRMED', released: false } });
    await notify(tx, { event: 'DEAL_ENTITLED', userIds: [deal.buyerId, deal.sellerUserId], vars: { deal: deal.number }, link: `/account/deals/${deal.id}`, dedupeKey: `deal:${deal.id}:entitled` });
    return { alreadyCompleted: false, alreadyConfirmed: false };
  });
}

/** Everything that blocks a deal release (fail closed). */
async function dealReleaseBlockers(tx: DbOrTx, deal: Deal): Promise<string[]> {
  const out: string[] = [];
  if (deal.financialHold) out.push('تجميد من العمليات');
  const holds = await tx.select({ id: riskFlags.id }).from(riskFlags).where(and(eq(riskFlags.entityType, 'external_deal'), eq(riskFlags.entityId, deal.id), eq(riskFlags.status, 'OPEN'), inArray(riskFlags.code, HOLD_FLAG_CODES)));
  if (holds.length) out.push('مراجعة تسليم مفتوحة');
  const open = await tx.execute(sql`select 1 from disputes where deal_id = ${deal.id} and status in ('OPEN','UNDER_REVIEW','AWAITING_INFORMATION') limit 1`);
  if (open.rows.length) out.push('نزاع مفتوح');
  const [pay] = await tx.select({ status: payments.status }).from(payments).where(eq(payments.dealId, deal.id));
  if (pay?.status !== 'CONFIRMED') out.push('الدفع غير مؤكد');
  return out;
}

/**
 * Admin release of a protected deal: settles the held funds (seller payout payable + EDMN fee, and any
 * dispute-decided buyer refund) under ONE operation-specific approval. Requires an entitlement basis
 * (buyer confirmation, timeout after a verified OTP handover, or a dispute decision). Idempotent.
 * Never pays the seller — the payout is recorded separately.
 */
export async function releaseDeal(actor: Actor, dealId: string, input: { expectedPayout: number; reason: string }) {
  if (!hasPermission(actor, 'finance.release')) throw forbidden();
  requireStepUp(actor);
  const why = requireReason(input.reason);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.status === 'COMPLETED') return { alreadyReleased: true };
    const { assertNotPaused } = await import('@/server/modules/finance/controls');
    await assertNotPaused(tx, 'killswitch.dealRelease');
    if (deal.buyerId === actor.userId || deal.sellerUserId === actor.userId) throw forbidden('لا يمكنك اعتماد صفقة أنت طرف فيها');
    if (deal.status !== 'BUYER_CONFIRMED_RECEIPT' && deal.status !== 'ENTITLED_AWAITING_RELEASE') throw invalidState('الإتاحة ممكنة بعد تأكيد المشتري أو انتهاء مهلته بدون اعتراض أو قرار نزاع فقط');
    if (!deal.receiptBasis) throw invalidState('لا يوجد أساس استحقاق مسجل');
    // The evidence must match the deal type: never release a declaration-backed deal on an OTP basis or
    // the other way round. A legacy PRODUCT row without a recorded basis keeps working as before.
    // A dispute decision is its own basis: a NOT_RECEIVED dispute opened from ACTIVE (no declaration yet)
    // may still be decided for the seller, and that decision must stay payable.
    if (!usesHandoverOtp(deal.dealType) && deal.receiptBasis !== 'DISPUTE_DECISION' && !releaseBasisMatches(deal.dealType, deal.deliveryBasis)) {
      throw invalidState('التسليم لازم يكون مسجّل بإقرار الطرف اللي سلّم قبل الإتاحة');
    }
    if (usesHandoverOtp(deal.dealType) && deal.deliveryBasis && !releaseBasisMatches(deal.dealType, deal.deliveryBasis)) {
      throw invalidState('الصفقة دي أساس استحقاقها إقرار تسليم، مش رمز استلام');
    }
    const blockers = await dealReleaseBlockers(tx, deal);
    if (blockers.length) throw invalidState(`لا يمكن الإتاحة الآن: ${blockers.join('، ')}`);
    const remaining = deal.buyerPays! - deal.pendingBuyerRefund;
    const payout = remaining - Math.min(deal.feeAmount, remaining);
    if (payout !== input.expectedPayout) throw invalidState('المبلغ تغيّر بعد فتح الصفحة. راجع المبلغ واعتمد تاني');
    // SAFE-DEALS (SERVICE/ADVANCE only): large payouts need an APPROVED identity on the receiving side.
    // PRODUCT release rules are unchanged.
    if (!usesHandoverOtp(deal.dealType) && deal.sellerUserId) {
      const threshold = await getSetting('safeDeals.kycReleaseThreshold');
      const { identityStatus } = await import('@/server/modules/identity/service');
      const payeeIdentity = await identityStatus(tx, deal.sellerUserId);
      if (kycReleaseRequired(payout, threshold, payeeIdentity === 'APPROVED')) {
        throw invalidState('المستلم لازم يوثّق هويته قبل استلام مبلغ بالحجم ده');
      }
    }
    const { grantApproval } = await import('@/server/modules/finance/approvals');
    const { takeMovementRequest, completeMovementRequest } = await import('@/server/modules/finance/movements');
    const mreq = await takeMovementRequest(tx, actor, 'DEAL_RELEASE', deal.id, payout);
    const approval = await grantApproval(tx, actor, {
      dualControl: { requestedBy: mreq.requestedBy },
      action: 'DEAL_RELEASE',
      entityType: 'external_deal',
      entityId: deal.id,
      amount: deal.buyerPays!,
      economicVersion: `held:${deal.buyerPays}:refund:${deal.pendingBuyerRefund}:fee:${deal.feeAmount}:basis:${deal.receiptBasis}`,
      reason: why,
      idempotencyKey: `deal-release:${deal.id}`,
      destinationSnapshot: { payoutMasked: deal.sellerPayoutMasked, payoutType: deal.sellerPayoutType },
    });
    await postDealCompletion(tx, actor, deal, deal.pendingBuyerRefund, approval.id);
    await completeMovementRequest(tx, actor, mreq, approval.id);
    await moveDeal(tx, actor, deal, 'COMPLETED', { completedAt: new Date(), releaseApprovalId: approval.id }, why);
    await audit(tx, actor, { action: 'deal.released', entityType: 'external_deal', entityId: deal.id, newValues: { approvalId: approval.id, payout, buyerRefund: deal.pendingBuyerRefund, receiptBasis: deal.receiptBasis }, reason: why });
    await notify(tx, { event: 'EXTERNAL_DEAL_COMPLETED', userIds: [deal.buyerId, deal.sellerUserId], vars: { deal: deal.number }, link: `/account/deals/${deal.id}`, dedupeKey: `deal:${deal.id}:completed` });
    return { alreadyReleased: false, approvalId: approval.id };
  });
}

/**
 * Dispute decision on a deal. Decides the outcome only: every money movement still needs its own
 * Admin approval (refund approval, or release approval for the seller / partial-refund settlement).
 */
export async function applyDealDecision(tx: DbOrTx, actor: Actor, dealId: string, decision: DisputeDecision, amount: number | null, disputeId: string, note: string) {
  const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
  if (deal.status !== 'DISPUTED') return;
  // The dispute decision is the Operations review: it closes the delivery review flags it was opened for.
  await tx
    .update(riskFlags)
    .set({ status: 'RESOLVED', resolvedBy: actor.userId ?? null, resolvedAt: new Date() })
    .where(and(eq(riskFlags.entityType, 'external_deal'), eq(riskFlags.entityId, deal.id), eq(riskFlags.status, 'OPEN'), inArray(riskFlags.code, ['DELIVERY_CONFLICT', 'DELIVERY_EXCEPTION'])));
  const now = new Date();
  if (decision === 'FULL_REFUND') {
    await moveDeal(tx, actor, deal, 'REFUND_PENDING', {}, note);
    await tx
      .insert(refunds)
      .values({
        sourceType: 'DEAL',
        sourceId: deal.id,
        customerId: deal.buyerId,
        dealId: deal.id,
        amount: deal.buyerPays!,
        principalAmount: deal.buyerPays!,
        status: 'REQUESTED',
        reason: `قرار نزاع ${disputeId}: ${note}`.slice(0, 1000),
        idempotencyKey: `DEAL:${deal.id}`,
        destinationSnapshot: await dealPaymentDestination(tx, deal.id),
        requestedBy: actor.userId,
        createdBy: actor.userId,
      })
      .onConflictDoNothing();
  } else if (decision === 'PARTIAL_REFUND') {
    if (!amount || amount <= 0 || amount >= deal.buyerPays!) throw validation('مبلغ الاسترداد الجزئي غير صحيح');
    await moveDeal(tx, actor, deal, 'ENTITLED_AWAITING_RELEASE', { pendingBuyerRefund: amount, receiptBasis: deal.receiptBasis ?? 'DISPUTE_DECISION', entitledAt: deal.entitledAt ?? now }, note);
  } else if (decision === 'RELEASE_TO_SELLER' || decision === 'REJECT_CLAIM') {
    await moveDeal(tx, actor, deal, 'ENTITLED_AWAITING_RELEASE', { receiptBasis: deal.receiptBasis ?? 'DISPUTE_DECISION', entitledAt: deal.entitledAt ?? now }, note);
  } else {
    // RETURN_REQUIRED / REPLACEMENT → the deal continues with a fresh delivery (new handover code on re-ship).
    await tx.update(dealDeliveryOtps).set({ invalidatedAt: new Date(), invalidReason: 'CLOSED' }).where(ACTIVE_OTP(deal.id));
    await moveDeal(tx, actor, deal, 'ACTIVE', { handoverVerifiedAt: null, handoverOtpId: null, deliveryConflictAt: null, buyerResponseDueAt: null }, note);
  }
}

/** Authoritative refund destination of a deal: its original (confirmed) payment. */
async function dealPaymentDestination(tx: DbOrTx, dealId: string) {
  const { originalPaymentDestination } = await import('@/server/modules/finance/refunds');
  const [pay] = await tx.select().from(payments).where(eq(payments.dealId, dealId));
  const d = await originalPaymentDestination(tx, pay);
  return d ? { source: 'ORIGINAL_PAYMENT', ...d } : null;
}

/** Admin approval of a deal refund (FULL_REFUND decision): posts DEAL_REFUND and closes the deal REFUNDED. */
export async function approveDealRefundTx(tx: DbOrTx, actor: Actor, refund: typeof refunds.$inferSelect, approvalId: string) {
  const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, refund.dealId!)).for('update');
  if (deal.status !== 'REFUND_PENDING') throw invalidState('حالة الصفقة لا تسمح بالاسترداد');
  if (refund.amount !== deal.buyerPays) throw invalidState('مبلغ الاسترداد لا يطابق المبلغ المحجوز');
  // PKG-WALLET-02: a wallet-paid deal is refunded to the wallet (SPEND_REVERSAL), not a payable + staff transfer.
  const toWallet = (refund.destinationSnapshot as { method?: string } | null)?.method === 'WALLET';
  const { entryId: dealRefundEntryId } = await postEntry(tx, actor, {
    entryType: 'DEAL_REFUND',
    sourceType: 'external_deal',
    sourceId: deal.id,
    idempotencyKey: `deal-refund:${deal.id}`,
    description: `استرداد كامل للصفقة #${deal.number} بموافقة الإدارة`,
    approvalId,
    lines: [
      { account: { code: 'DEAL_FUNDS_HELD' }, debit: deal.buyerPays! },
      { account: { code: toWallet ? 'CUSTOMER_WALLETS' : 'CUSTOMER_REFUNDS_PAYABLE' }, credit: deal.buyerPays! },
    ],
  });
  if (toWallet) {
    const { lockWalletUser } = await import('@/server/modules/finance/wallet-spend');
    await lockWalletUser(tx, refund.customerId);
    const { customerWalletEntries } = await import('@/server/db/schema');
    await tx.insert(customerWalletEntries).values({ userId: refund.customerId, journalEntryId: dealRefundEntryId, amount: refund.amount, kind: 'SPEND_REVERSAL' });
  }
  await moveDeal(tx, actor, deal, 'REFUNDED', {}, 'اعتماد الاسترداد');
}

export async function onDealRefundPaid(_tx: DbOrTx, _actor: Actor, _dealId: string) {
  // Refund status is tracked on the refund record itself; deal is already REFUNDED/COMPLETED.
}

/** Kept for existing callers; the PRODUCT window now lives in the SAFE-DEALS rules module. */
export const BUYER_RESPONSE_HOURS = PRODUCT_RESPONSE_HOURS;

/**
 * Job: buyer response window over after the delivery evidence that this deal type requires, with no
 * objection, dispute, hold or open review → TIMEOUT_ENTITLEMENT (recorded once, never backdated).
 * Never releases money. PRODUCT keeps its rule exactly: no verified OTP handover, no window at all.
 */
export async function flagDealsAwaitingConfirmation() {
  const rows = await db.select().from(externalDeals).where(inArray(externalDeals.status, ['DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING']));
  const responseWindowHours = await getSetting('safeDeals.responseWindowHours');
  let n = 0;
  for (const deal of rows) {
    await db.transaction(async (tx) => {
      const [d] = await tx.select().from(externalDeals).where(eq(externalDeals.id, deal.id)).for('update');
      if (d.status !== 'DELIVERY_HANDOVER_VERIFIED' && d.status !== 'BUYER_CONFIRMATION_PENDING') return;
      if (usesHandoverOtp(d.dealType)) {
        if (!d.handoverVerifiedAt || !d.handoverOtpId) return;
      } else if (!d.deliveredAt) {
        return;
      }
      const due = d.buyerResponseDueAt ?? dealResponseDueAt({
        dealType: d.dealType,
        handoverVerifiedAt: d.handoverVerifiedAt,
        deliveredAt: d.deliveredAt,
        handoverAt: d.handoverAt,
        inspectionDays: d.inspectionDays,
        responseWindowHours,
      });
      if (!due) return;
      const [{ expired }] = (await tx.execute<{ expired: boolean }>(sql`select now() >= ${due.toISOString()}::timestamptz as expired`)).rows;
      if (!expired) return;
      const blockers = await dealReleaseBlockers(tx, d);
      if (blockers.length) {
        if (d.status === 'DELIVERY_HANDOVER_VERIFIED') await moveDeal(tx, SYSTEM_ACTOR, d, 'BUYER_CONFIRMATION_PENDING', {}, `انتهت المهلة لكن: ${blockers.join('، ')}`);
        return;
      }
      const [{ now }] = (await tx.execute<{ now: Date }>(sql`select now() as now`)).rows;
      await moveDeal(tx, SYSTEM_ACTOR, d, 'ENTITLED_AWAITING_RELEASE', { receiptBasis: 'TIMEOUT_ENTITLEMENT', entitledAt: new Date(now), buyerResponseDueAt: due }, 'انتهت مهلة المشتري بدون اعتراض');
      await audit(tx, SYSTEM_ACTOR, { action: 'deal.timeout_entitlement', entityType: 'external_deal', entityId: d.id, newValues: { due: due.toISOString(), released: false } });
      await notify(tx, { event: 'DEAL_ENTITLED', userIds: [d.buyerId, d.sellerUserId], vars: { deal: d.number }, link: `/account/deals/${d.id}`, dedupeKey: `deal:${d.id}:entitled` });
      n++;
    });
  }
  return n;
}

/**
 * Job: a SERVICE/ADVANCE deal whose buyer never paid expires instead of sitting in PAYMENT_PENDING for
 * ever. PRODUCT is never touched here. A submitted / reviewed / confirmed payment proof always wins: the
 * deal is left alone and Operations keeps reviewing it. Idempotent by state (row lock + re-check).
 */
export async function expireUnpaidDeals(now = new Date()) {
  const windowHours = await getSetting('payments.paymentWindowHours');
  const candidates = await db
    .select({ id: externalDeals.id })
    .from(externalDeals)
    .where(and(eq(externalDeals.status, 'PAYMENT_PENDING'), inArray(externalDeals.dealType, ['SERVICE', 'ADVANCE'])));
  let n = 0;
  for (const c of candidates) {
    const expired = await db.transaction(async (tx) => {
      const [d] = await tx.select().from(externalDeals).where(eq(externalDeals.id, c.id)).for('update');
      if (!d || d.status !== 'PAYMENT_PENDING') return false;
      if (d.dealType === 'PRODUCT') return false;
      const [pay] = await tx.select({ id: payments.id, status: payments.status, dueAt: payments.dueAt }).from(payments).where(eq(payments.dealId, d.id)).for('update');
      if (pay) {
        // The buyer says they paid: never cancel under a proof that is still being reviewed.
        if (pay.status !== 'AWAITING_PAYMENT' && pay.status !== 'REJECTED') return false;
        if (!pay.dueAt || pay.dueAt.getTime() > now.getTime()) return false;
        await transition(tx, SYSTEM_ACTOR, paymentMachine, pay.id, pay.status, 'CANCELLED', 'انتهت مهلة الدفع');
        await tx.update(payments).set({ status: 'CANCELLED' }).where(eq(payments.id, pay.id));
      } else {
        // No payment row yet (the buyer accepted the terms and stopped): measure from PAYMENT_PENDING.
        const since = d.acceptedAt ?? d.updatedAt;
        if (!since || since.getTime() + windowHours * 3_600_000 > now.getTime()) return false;
      }
      await moveDeal(tx, SYSTEM_ACTOR, d, 'CANCELLED', { cancelledAt: now, cancelReason: 'انتهت مهلة الدفع بدون دفع' }, 'انتهت مهلة الدفع');
      await tx.update(dealInvitations).set({ status: 'REVOKED' }).where(and(eq(dealInvitations.dealId, d.id), eq(dealInvitations.status, 'PENDING')));
      await audit(tx, SYSTEM_ACTOR, { action: 'deal.payment_expired', entityType: 'external_deal', entityId: d.id, newValues: { windowHours } });
      await notify(tx, { event: 'EXTERNAL_DEAL_CANCELLED', userIds: [d.buyerId, d.sellerUserId], vars: { deal: dealRef(d.number), reason: 'انتهت مهلة الدفع' }, link: `/account/deals/${d.id}` });
      return true;
    });
    if (expired) n++;
  }
  return n;
}

export const dealReportSchema = z.object({
  reason: z.enum(DEAL_REPORT_REASONS),
  note: z.string().trim().max(2000).optional().default(''),
});

/**
 * A participant reports a problem on the deal. It is a complaint record only: no money moves, and the
 * dispute path stays the only way funds are released or refunded. Operations can add a financial hold
 * (setDealFinancialHold) straight from the report.
 */
export async function reportDeal(actor: Actor, dealId: string, input: z.input<typeof dealReportSchema>) {
  const userId = requireUser(actor);
  const d = parse(dealReportSchema, input);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(externalDeals).where(eq(externalDeals.id, dealId)).for('update');
    if (!deal) throw notFound('الصفقة');
    if (deal.buyerId !== userId && deal.sellerUserId !== userId) throw forbidden();
    if (deal.status === 'DRAFT' || deal.status === 'CANCELLED') throw invalidState('مينفعش تبلّغ عن صفقة في الحالة دي');
    const [row] = await tx.insert(dealReports).values({ dealId: deal.id, reporterUserId: userId, reason: d.reason, note: d.note || null }).returning();
    await audit(tx, actor, { action: 'deal.reported', entityType: 'external_deal', entityId: deal.id, newValues: { reportId: row.id, reason: d.reason } });
    return { reportId: row.id };
  });
}

/* ───────── Reads ───────── */

export async function dealsForUser(userId: string) {
  return db.select().from(externalDeals).where(or(eq(externalDeals.buyerId, userId), eq(externalDeals.sellerUserId, userId))).orderBy(desc(externalDeals.createdAt));
}

export async function dealGraph(actor: Actor, dealId: string) {
  const userId = requireUser(actor);
  const [deal] = await db.select().from(externalDeals).where(eq(externalDeals.id, dealId));
  if (!deal) throw notFound('الصفقة');
  // SAFE-DEALS: before the link is claimed a provider-started deal stores the creator as `buyerId`
  // (the two roles swap on claim), so the creator must be shown as the SELLER — never as the buyer.
  const preClaim = deal.status === 'DRAFT' || deal.status === 'INVITED';
  const providerHolding = preClaim && deal.initiatedBy === 'SELLER' && (deal.initiatorUserId === userId || deal.buyerId === userId);
  const role = providerHolding ? 'SELLER' : deal.buyerId === userId ? 'BUYER' : deal.sellerUserId === userId ? 'SELLER' : hasPermission(actor, 'deals.view') ? 'ADMIN' : null;
  if (!role) throw forbidden();
  const [payment] = await db.select().from(payments).where(eq(payments.dealId, deal.id));
  const evidence = await db.select().from(dealEvidence).where(eq(dealEvidence.dealId, deal.id));
  const [payout] = await db.select().from(dealPayouts).where(eq(dealPayouts.dealId, deal.id));
  const [buyer] = await db.select({ fullName: users.fullName }).from(users).where(eq(users.id, deal.buyerId));
  // Location privacy: each party always sees their own location; the counterparty's location only
  // once the buyer's payment is confirmed (ACTIVE onwards); staff with deals.view see both.
  const paidStage = ['ACTIVE', 'DELIVERED', 'DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING', 'BUYER_CONFIRMED_RECEIPT', 'COMPLETED', 'DISPUTED', 'REFUNDED'].includes(deal.status);
  const buyerLocation = role === 'BUYER' || role === 'ADMIN' || (role === 'SELLER' && paidStage) ? decryptLocation(deal.buyerLocationEnc) : null;
  const sellerLocation = role === 'SELLER' || role === 'ADMIN' || (role === 'BUYER' && paidStage) ? decryptLocation(deal.sellerLocationEnc) : null;
  // Never hand encrypted blobs or payout ciphertext to the page layer.
  const safeDeal = { ...deal, buyerLocationEnc: null, sellerLocationEnc: null, sellerPayoutEnc: null };
  // Before payment the seller only sees the buyer's first name (no unnecessary PII).
  const buyerName = role === 'SELLER' && !paidStage ? (buyer.fullName.split(/\s+/)[0] ?? 'المشتري') : buyer.fullName;
  return { deal: safeDeal, role, ref: dealRef(deal.number), payment: payment ?? null, evidence, payout: payout ?? null, buyerName, buyerLocation, sellerLocation };
}

/**
 * Operations closes a deal report (SAFE-DEALS). A report is a complaint record: closing it never moves
 * money. Freezing the deal stays a separate, audited call (setDealFinancialHold) so the two decisions
 * are never confused with each other.
 */
export const DEAL_REPORT_ACTIONS = ['REVIEWED', 'CLOSED'] as const;
export type DealReportAction = (typeof DEAL_REPORT_ACTIONS)[number];

export async function reviewDealReport(actor: Actor, reportId: string, action: DealReportAction, note: string) {
  if (!hasPermission(actor, 'deals.manage')) throw forbidden();
  const why = requireReason(note);
  return db.transaction(async (tx) => {
    const [r] = await tx.select().from(dealReports).where(eq(dealReports.id, reportId)).for('update');
    if (!r) throw notFound('البلاغ');
    if (r.status === 'CLOSED') throw invalidState('البلاغ ده مقفول خلاص');
    await tx.update(dealReports).set({ status: action, reviewedBy: actor.userId ?? null, reviewedAt: new Date(), reviewNote: why }).where(eq(dealReports.id, reportId));
    await audit(tx, actor, { action: 'deal.report_reviewed', entityType: 'external_deal', entityId: r.dealId, newValues: { reportId, status: action }, reason: why });
    return { status: action };
  });
}
