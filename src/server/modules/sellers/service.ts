import { and, asc, desc, eq, inArray, isNull, lt, ne } from 'drizzle-orm';
import { z } from 'zod';
import { RETURN_CONDITION_KEYS, RETURN_SHIPPING_PAYERS } from '@/domain/return-policy';
import { sellerMachine, type SellerStatus, type SellerType, type SellerDocumentKind } from '@/domain/machines';
import { audit } from '@/server/audit/audit';
import { requirePermission, requireSeller, requireUser, type Actor, requireStepUp } from '@/server/core/actor';
import { decryptJson, encrypt, encryptJson, mask, sha256 } from '@/server/core/crypto';
import { conflict, DomainError, forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { isValidEgyptNationalId, normalizeEgyptMobile, slugify } from '@/server/core/text';
import { db, type DbOrTx } from '@/server/db/client';
import {
  governorates,
  legalAcceptances,
  legalDocuments,
  sellerDocuments,
  sellerMemberInvitations,
  sellerMembers,
  sellerPayoutMethods,
  sellerShippingRates,
  sellers,
  stores,
  users,
  files,
} from '@/server/db/schema';
import { notify } from '@/server/modules/notifications/notify';
import { getSetting } from '@/server/modules/settings';
import { storeUpload } from '@/server/storage/uploads';
import { parse, requireReason, transition } from '../_shared';
import { label, statusLabel } from '@/lib/i18n/labels';
import { assertNotSelfDealing } from '@/server/modules/finance/self-dealing';
import { SELLER_ROLE_PERMISSIONS, type SellerPermission } from '@/server/rbac/permissions';

export type Seller = typeof sellers.$inferSelect;

/* ─────────────────────────── Seller context (for Seller Center authorization) ─────────────────────────── */

export interface SellerContext {
  seller: Seller;
  role: string;
  permissions: ReadonlySet<SellerPermission>;
}

export async function sellerContextForUser(userId: string, conn: DbOrTx = db): Promise<SellerContext | null> {
  const [owned] = await conn.select().from(sellers).where(eq(sellers.ownerUserId, userId));
  if (owned) return { seller: owned, role: 'STORE_OWNER', permissions: new Set(SELLER_ROLE_PERMISSIONS.STORE_OWNER) };
  const [m] = await conn
    .select({ seller: sellers, role: sellerMembers.role })
    .from(sellerMembers)
    .innerJoin(sellers, eq(sellers.id, sellerMembers.sellerId))
    .where(and(eq(sellerMembers.userId, userId), eq(sellerMembers.isActive, true)))
    .orderBy(asc(sellerMembers.createdAt))
    .limit(1);
  if (!m) return null;
  return { seller: m.seller, role: m.role, permissions: new Set(SELLER_ROLE_PERMISSIONS[m.role] ?? []) };
}

/** Throws unless the seller is APPROVED (RESTRICTED sellers may fulfil but not list new products). */
export async function requireActiveSeller(conn: DbOrTx, sellerId: string, opts: { allowRestricted?: boolean } = {}): Promise<Seller> {
  const [s] = await conn.select().from(sellers).where(eq(sellers.id, sellerId));
  if (!s) throw notFound('البائع');
  const ok = s.status === 'APPROVED' || (opts.allowRestricted && s.status === 'RESTRICTED');
  if (!ok) throw new DomainError('FORBIDDEN', 'حساب البائع غير مفعّل لهذا الإجراء');
  return s;
}

/* ─────────────────────────── Onboarding ─────────────────────────── */

export async function startApplication(actor: Actor, type: SellerType): Promise<Seller> {
  const userId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [existing] = await tx.select().from(sellers).where(eq(sellers.ownerUserId, userId));
    if (existing) return existing;
    const [u] = await tx.select().from(users).where(eq(users.id, userId));
    const [s] = await tx
      .insert(sellers)
      .values({
        ownerUserId: userId,
        type,
        legalName: u.fullName,
        mobile: u.phone,
        mobileVerifiedAt: u.phoneVerifiedAt,
        email: u.email,
        emailVerifiedAt: u.emailVerifiedAt,
      })
      .returning();
    await audit(tx, actor, { action: 'seller.application_started', entityType: 'seller', entityId: s.id, newValues: { type } });
    return s;
  });
}

async function loadEditable(tx: DbOrTx, actor: Actor): Promise<Seller> {
  const userId = requireUser(actor);
  const [s] = await tx.select().from(sellers).where(eq(sellers.ownerUserId, userId)).for('update');
  if (!s) throw notFound('طلب البائع');
  if (!['DRAFT', 'MORE_INFO_REQUIRED'].includes(s.status)) throw invalidState('لا يمكن تعديل الطلب بعد إرساله للمراجعة');
  return s;
}

export const identitySchema = z.object({
  type: z.enum(['INDIVIDUAL', 'BUSINESS']),
  legalName: z.string().trim().min(5, 'الاسم القانوني الكامل مطلوب').max(150),
  // FIX-NATIONALID-OPTIONAL-01: optional, because the application can be saved again after the number is on file and the
  // server never hands it back — a form that cannot prefill it must not be forced to retype it. A value that is sent is
  // still validated, and the first save still needs one (see saveIdentity).
  nationalId: z.string().trim().refine(isValidEgyptNationalId, 'الرقم القومي يجب أن يتكون من 14 رقماً صحيحاً').optional(),
  mobile: z.string().trim().min(8),
  email: z.string().trim().toLowerCase().email('البريد الإلكتروني غير صحيح'),
  addressLine: z.string().trim().min(5, 'العنوان مطلوب').max(300),
  city: z.string().trim().min(2, 'المدينة مطلوبة').max(100),
  governorateId: z.coerce.number().int().positive('اختر المحافظة'),
});

/** The governorate must exist in the authoritative list and be active; an unknown id would otherwise fail as a foreign-key error. */
async function assertActiveGovernorate(tx: DbOrTx, id: number, field: string) {
  const [g] = await tx.select({ isActive: governorates.isActive }).from(governorates).where(eq(governorates.id, id));
  if (!g || !g.isActive) throw validation('المحافظة غير متاحة. اختر محافظة من القائمة', { [field]: ['المحافظة غير متاحة'] });
}

export async function saveIdentity(actor: Actor, input: z.input<typeof identitySchema>) {
  const d = parse(identitySchema, input);
  const mobile = normalizeEgyptMobile(d.mobile);
  if (!mobile) throw validation('رقم الموبايل غير صحيح', { mobile: ['رقم الموبايل غير صحيح'] });
  await db.transaction(async (tx) => {
    const s = await loadEditable(tx, actor);
    await assertActiveGovernorate(tx, d.governorateId, 'governorateId');
    // The number is only ever written when the request carries it: absent means "keep the one on file".
    if (d.nationalId === undefined && !s.nationalIdEnc) throw validation('الرقم القومي مطلوب', { nationalId: ['الرقم القومي مطلوب'] });
    const [u] = await tx.select().from(users).where(eq(users.id, s.ownerUserId));
    await tx
      .update(sellers)
      .set({
        type: d.type,
        legalName: d.legalName,
        ...(d.nationalId !== undefined ? { nationalIdEnc: encrypt(d.nationalId), nationalIdLast4: d.nationalId.slice(-4) } : {}),
        mobile,
        // Mobile/email count as verified only if they match the account's verified contact.
        mobileVerifiedAt: u.phone === mobile ? u.phoneVerifiedAt : null,
        email: d.email,
        emailVerifiedAt: u.email === d.email ? u.emailVerifiedAt : null,
        addressLine: d.addressLine,
        city: d.city,
        governorateId: d.governorateId,
        onboardingStep: Math.max(s.onboardingStep, 2),
      })
      .where(eq(sellers.id, s.id));
    await audit(tx, actor, { action: 'seller.identity_saved', entityType: 'seller', entityId: s.id, newValues: { nationalIdLast4: d.nationalId !== undefined ? d.nationalId.slice(-4) : s.nationalIdLast4, type: d.type } });
  });
}

export const businessSchema = z.object({
  businessLegalName: z.string().trim().min(3, 'الاسم القانوني للنشاط مطلوب').max(200),
  commercialRegistrationNo: z.string().trim().max(50).optional().default(''),
  taxRegistrationNo: z.string().trim().max(50).optional().default(''),
  businessAddress: z.string().trim().min(5, 'عنوان النشاط مطلوب').max(300),
  authorizedRepresentative: z.string().trim().min(3, 'اسم الممثل القانوني مطلوب').max(150),
});

export async function saveBusiness(actor: Actor, input: z.input<typeof businessSchema>) {
  const d = parse(businessSchema, input);
  await db.transaction(async (tx) => {
    const s = await loadEditable(tx, actor);
    if (s.type !== 'BUSINESS') throw invalidState('هذه الخطوة خاصة بالشركات فقط');
    // A blank registration number keeps the one on file. The mobile apps cannot read these numbers back, so a
    // re-save from the app sent them empty and wiped the commercial and tax registration the seller had given.
    await tx
      .update(sellers)
      .set({
        ...d,
        commercialRegistrationNo: d.commercialRegistrationNo || s.commercialRegistrationNo,
        taxRegistrationNo: d.taxRegistrationNo || s.taxRegistrationNo,
        onboardingStep: Math.max(s.onboardingStep, 3),
      })
      .where(eq(sellers.id, s.id));
    await audit(tx, actor, { action: 'seller.business_saved', entityType: 'seller', entityId: s.id });
  });
}

export const storeSchema = z.object({
  name: z.string().trim().min(3, 'اسم المتجر مطلوب').max(80),
  description: z.string().trim().max(2000).optional().default(''),
  returnAddress: z.string().trim().min(5, 'عنوان الإرجاع مطلوب').max(300),
  returnGovernorateId: z.coerce.number().int().positive('اختر محافظة عنوان الإرجاع'),
  supportPhone: z.string().trim().max(20).optional().default(''),
});

async function uniqueStoreSlug(tx: DbOrTx, name: string, sellerId: string): Promise<string> {
  const base = slugify(name);
  for (let i = 0; i < 50; i++) {
    const slug = i === 0 ? base : `${base}-${i + 1}`;
    const [hit] = await tx.select({ id: stores.id }).from(stores).where(and(eq(stores.slug, slug), ne(stores.sellerId, sellerId)));
    if (!hit) return slug;
  }
  return `${base}-${sellerId.slice(0, 8)}`;
}

export async function saveStore(actor: Actor, input: z.input<typeof storeSchema>, logo?: { data: Buffer; name: string } | null) {
  const d = parse(storeSchema, input);
  await db.transaction(async (tx) => {
    const s = await loadEditable(tx, actor);
    await assertActiveGovernorate(tx, d.returnGovernorateId, 'returnGovernorateId');
    const logoFile = logo ? await storeUpload(tx, actor, { purpose: 'STORE_LOGO', data: logo.data, originalName: logo.name }) : null;
    const [existing] = await tx.select().from(stores).where(eq(stores.sellerId, s.id));
    const values = {
      name: d.name,
      description: d.description || null,
      returnAddress: d.returnAddress,
      returnGovernorateId: d.returnGovernorateId,
      supportPhone: d.supportPhone || null,
      ...(logoFile ? { logoFileId: logoFile.id } : {}),
    };
    if (existing) await tx.update(stores).set(values).where(eq(stores.id, existing.id));
    else await tx.insert(stores).values({ ...values, sellerId: s.id, slug: await uniqueStoreSlug(tx, d.name, s.id) });
    await tx.update(sellers).set({ onboardingStep: Math.max(s.onboardingStep, 4) }).where(eq(sellers.id, s.id));
    await audit(tx, actor, { action: 'seller.store_saved', entityType: 'seller', entityId: s.id, newValues: { store: d.name } });
  });
}

export async function uploadSellerDocument(actor: Actor, kind: SellerDocumentKind, file: { data: Buffer; name: string }) {
  await db.transaction(async (tx) => {
    const s = await loadEditable(tx, actor);
    const stored = await storeUpload(tx, actor, { purpose: 'SELLER_DOCUMENT', data: file.data, originalName: file.name });
    await tx
      .update(sellerDocuments)
      .set({ supersededAt: new Date() })
      .where(and(eq(sellerDocuments.sellerId, s.id), eq(sellerDocuments.kind, kind), isNull(sellerDocuments.supersededAt)));
    await tx.insert(sellerDocuments).values({ sellerId: s.id, kind, fileId: stored.id });
    await audit(tx, actor, { action: 'seller.document_uploaded', entityType: 'seller', entityId: s.id, newValues: { kind } });
  });
}

/* ─────────────────────────── Payout methods ─────────────────────────── */

export const payoutSchema = z.discriminatedUnion('type', [
  z.object({
    type: z.literal('BANK_ACCOUNT'),
    holderName: z.string().trim().min(3, 'اسم صاحب الحساب مطلوب'),
    bankName: z.string().trim().min(2, 'اسم البنك مطلوب'),
    accountNumber: z.string().trim().regex(/^\d{6,30}$/, 'رقم الحساب غير صحيح'),
    iban: z.string().trim().toUpperCase().regex(/^(EG\d{27})?$/, 'رقم IBAN المصري يبدأ بـ EG ويتكون من 29 حرفاً').optional().default(''),
  }),
  z.object({
    type: z.literal('INSTAPAY'),
    holderName: z.string().trim().min(3, 'الاسم مطلوب'),
    instapayAddress: z.string().trim().min(3, 'عنوان إنستاباي مطلوب').max(100),
  }),
  z.object({
    type: z.literal('MOBILE_WALLET'),
    holderName: z.string().trim().min(3, 'الاسم مطلوب'),
    walletProvider: z.string().trim().min(2, 'مزود المحفظة مطلوب'),
    walletNumber: z.string().trim().min(8, 'رقم المحفظة مطلوب'),
  }),
]);
export type PayoutInput = z.input<typeof payoutSchema>;

export function payoutMask(p: z.infer<typeof payoutSchema>): string {
  switch (p.type) {
    case 'BANK_ACCOUNT':
      return `${p.bankName} ${mask(p.iban || p.accountNumber)}`;
    case 'INSTAPAY':
      return `InstaPay ${mask(p.instapayAddress, 5)}`;
    case 'MOBILE_WALLET':
      return `${p.walletProvider} ${mask(p.walletNumber)}`;
  }
}

/**
 * Add a payout destination. During onboarding it is verified together with the application.
 * For an approved seller, a change is audited, notified and (per settings) held for review
 * and a withdrawal hold is applied — the classic account-takeover defence.
 */
export async function addPayoutMethod(actor: Actor, input: PayoutInput) {
  const p = parse(payoutSchema, input);
  if (p.type === 'MOBILE_WALLET' && !normalizeEgyptMobile(p.walletNumber)) throw validation('رقم المحفظة غير صحيح');
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'PAYOUT_DESTINATION');
  return db.transaction(async (tx) => {
    let sellerId: string;
    if (actor.type === 'SELLER') sellerId = requireSeller(actor, 'payout.manage');
    else sellerId = (await loadEditable(tx, actor)).id;
    const [s] = await tx.select().from(sellers).where(eq(sellers.id, sellerId)).for('update');
    const onboarding = s.status === 'DRAFT' || s.status === 'MORE_INFO_REQUIRED';
    // Safe policy: a new destination is NEVER active before a payout verifier checks it (whatever the
    // legacy `payout.changeRequiresReview` setting says). The previously verified method stays in use.
    const requiresReview = true;
    const holdHours = onboarding ? 0 : await getSetting('payout.changeHoldHours', tx);
    const details = p.type === 'MOBILE_WALLET' ? { ...p, walletNumber: normalizeEgyptMobile(p.walletNumber)! } : p;
    const maskedLabel = payoutMask(details);
    if (onboarding) {
      await tx.update(sellerPayoutMethods).set({ status: 'ARCHIVED', isDefault: false }).where(eq(sellerPayoutMethods.sellerId, sellerId));
    }
    const [pm] = await tx
      .insert(sellerPayoutMethods)
      .values({
        sellerId,
        type: p.type,
        detailsEnc: encryptJson(details),
        maskedLabel,
        holderName: p.holderName,
        status: onboarding || requiresReview ? 'PENDING_VERIFICATION' : 'ACTIVE',
        isDefault: onboarding || !requiresReview,
        createdBy: actor.userId,
      })
      .returning();
    if (!onboarding && !requiresReview) {
      await tx.update(sellerPayoutMethods).set({ isDefault: false }).where(and(eq(sellerPayoutMethods.sellerId, sellerId), ne(sellerPayoutMethods.id, pm.id)));
    }
    const sets: Partial<Seller> = {};
    if (holdHours > 0) sets.payoutHoldUntil = new Date(Date.now() + holdHours * 3600_000);
    if (onboarding) sets.onboardingStep = Math.max(s.onboardingStep, 6);
    if (Object.keys(sets).length) await tx.update(sellers).set(sets).where(eq(sellers.id, sellerId));
    await audit(tx, actor, {
      action: 'seller.payout_method_added',
      entityType: 'seller',
      entityId: sellerId,
      newValues: { payoutMethodId: pm.id, type: p.type, masked: maskedLabel, status: pm.status, holdHours },
    });
    if (!onboarding) await notify(tx, { event: 'PAYOUT_METHOD_CHANGED', userIds: [s.ownerUserId], link: '/seller/settings' });
    return pm;
  });
}

/** Fingerprint of the exact destination details (type + holder + decrypted details), never the details themselves. */
export function payoutFingerprint(pm: { type: string; holderName: string; detailsEnc: string }) {
  const d = decryptJson<Record<string, unknown>>(pm.detailsEnc);
  const canonical = JSON.stringify(Object.keys(d).sort().map((k) => [k, d[k]]));
  return sha256(`payout:${pm.type}:${pm.holderName}:${canonical}`);
}

/** The ONLY way a seller payout destination becomes ACTIVE (C3): dedicated permission, fresh 2FA, audited. */
export async function verifyPayoutMethod(actor: Actor, payoutMethodId: string, approve: boolean, reason?: string) {
  requirePermission(actor, 'sellers.payout.verify');
  requireStepUp(actor); // decides where seller money is sent
  if (!approve) requireReason(reason);
  await db.transaction(async (tx) => {
    const [pm] = await tx.select().from(sellerPayoutMethods).where(eq(sellerPayoutMethods.id, payoutMethodId)).for('update');
    if (!pm) throw notFound('بيانات استلام الأموال');
    const [owner] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, pm.sellerId));
    if (owner?.ownerUserId === actor.userId) throw forbidden('لا يمكنك اعتماد بيانات استلام أموال خاصة بمتجرك');
    await assertNotSelfDealing(tx, actor, pm.sellerId);
    if (pm.status !== 'PENDING_VERIFICATION') throw invalidState('تمت مراجعة بيانات استلام الأموال بالفعل');
    const [seller] = await tx.select({ status: sellers.status }).from(sellers).where(eq(sellers.id, pm.sellerId));
    if (approve && !['APPROVED', 'RESTRICTED'].includes(seller?.status ?? '')) throw invalidState('اعتماد بيانات استلام الأموال يتم بعد اعتماد البائع');
    const fingerprint = payoutFingerprint(pm);
    if (approve) {
      await tx.update(sellerPayoutMethods).set({ isDefault: false }).where(eq(sellerPayoutMethods.sellerId, pm.sellerId));
      await tx
        .update(sellerPayoutMethods)
        .set({ status: 'ACTIVE', isDefault: true, verifiedBy: actor.userId, verifiedAt: new Date(), verifiedFingerprint: fingerprint, verificationReason: reason?.trim() || null })
        .where(eq(sellerPayoutMethods.id, pm.id));
    } else {
      await tx.update(sellerPayoutMethods).set({ status: 'REJECTED', verificationReason: reason?.trim() || null }).where(eq(sellerPayoutMethods.id, pm.id));
    }
    await audit(tx, actor, {
      action: approve ? 'seller.payout_method_verified' : 'seller.payout_method_rejected',
      entityType: 'seller',
      entityId: pm.sellerId,
      newValues: { payoutMethodId: pm.id, type: pm.type, masked: pm.maskedLabel, fingerprint },
      reason: reason ?? null,
    });
  });
}

/**
 * A destination money may be sent to: ACTIVE, verified by a payout verifier, and (when recorded) still exactly
 * the details that were verified. Fail closed for anything else.
 */
export function assertVerifiedDestination(pm: typeof sellerPayoutMethods.$inferSelect | null | undefined): asserts pm is typeof sellerPayoutMethods.$inferSelect {
  if (!pm || pm.status !== 'ACTIVE' || !pm.verifiedAt || !pm.verifiedBy) throw invalidState('بيانات استلام الأموال غير معتمدة بعد');
  if (pm.verifiedFingerprint && pm.verifiedFingerprint !== payoutFingerprint(pm)) throw invalidState('بيانات استلام الأموال لا تطابق ما تم اعتماده — يلزم اعتماد جديد');
}

export async function activePayoutMethod(conn: DbOrTx, sellerId: string) {
  const [pm] = await conn
    .select()
    .from(sellerPayoutMethods)
    .where(and(eq(sellerPayoutMethods.sellerId, sellerId), eq(sellerPayoutMethods.status, 'ACTIVE'), eq(sellerPayoutMethods.isDefault, true)));
  return pm ?? null;
}

/** Full payout details are decrypted only for finance staff executing a payment (audited by caller). */
export function decryptPayout(pm: { detailsEnc: string }) {
  return decryptJson<Record<string, string>>(pm.detailsEnc);
}

/* ─────────────────────────── Submission ─────────────────────────── */

export async function currentLegalVersion(conn: DbOrTx, code: string): Promise<string> {
  const [doc] = await conn
    .select({ version: legalDocuments.version })
    .from(legalDocuments)
    .where(and(eq(legalDocuments.code, code), eq(legalDocuments.isCurrent, true)));
  return doc?.version ?? 'unversioned-draft';
}

export async function applicationChecklist(conn: DbOrTx, seller: Seller) {
  const docs = await conn
    .select({ kind: sellerDocuments.kind })
    .from(sellerDocuments)
    .where(and(eq(sellerDocuments.sellerId, seller.id), isNull(sellerDocuments.supersededAt)));
  const kinds = new Set(docs.map((d) => d.kind));
  const [store] = await conn.select().from(stores).where(eq(stores.sellerId, seller.id));
  const [payout] = await conn
    .select({ id: sellerPayoutMethods.id })
    .from(sellerPayoutMethods)
    .where(and(eq(sellerPayoutMethods.sellerId, seller.id), inArray(sellerPayoutMethods.status, ['PENDING_VERIFICATION', 'ACTIVE'])));
  const businessDocs = seller.type === 'BUSINESS' ? await getSetting('sellers.businessRequiredDocuments', conn) : [];
  const requireEmail = await getSetting('sellers.requireEmailVerification', conn);
  const items = [
    { key: 'identity', label: 'بيانات الهوية والعنوان', ok: !!(seller.legalName && seller.nationalIdEnc && seller.mobile && seller.addressLine && seller.governorateId) },
    { key: 'mobile', label: 'رقم موبايل مؤكد', ok: !!seller.mobileVerifiedAt },
    ...(requireEmail ? [{ key: 'email', label: 'بريد إلكتروني مؤكد', ok: !!seller.emailVerifiedAt }] : []),
    ...(seller.type === 'BUSINESS'
      ? [{ key: 'business', label: 'بيانات النشاط التجاري', ok: !!(seller.businessLegalName && seller.businessAddress && seller.authorizedRepresentative) }]
      : []),
    { key: 'store', label: 'بيانات المتجر وعنوان الإرجاع', ok: !!(store && store.returnAddress) },
    { key: 'id_front', label: 'صورة البطاقة (الوجه)', ok: kinds.has('NATIONAL_ID_FRONT') },
    { key: 'id_back', label: 'صورة البطاقة (الظهر)', ok: kinds.has('NATIONAL_ID_BACK') },
    ...businessDocs.map((k) => ({ key: k, label: k === 'COMMERCIAL_REGISTRATION' ? 'السجل التجاري' : k === 'TAX_CARD' ? 'البطاقة الضريبية' : 'خطاب التفويض', ok: kinds.has(k) })),
    { key: 'payout', label: 'بيانات استلام الأموال', ok: !!payout },
  ];
  return items;
}

export async function submitApplication(actor: Actor, acceptAgreement: boolean) {
  if (!acceptAgreement) throw validation('يجب الموافقة على اتفاقية البائع');
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'SELLER_APPLICATION');
  return db.transaction(async (tx) => {
    const s = await loadEditable(tx, actor);
    const checklist = await applicationChecklist(tx, s);
    const missing = checklist.filter((c) => !c.ok);
    if (missing.length) throw validation(`الطلب غير مكتمل: ${missing.map((m) => m.label).join('، ')}`);
    const version = await currentLegalVersion(tx, 'SELLER_AGREEMENT');
    await transition(tx, actor, sellerMachine, s.id, s.status, 'PENDING_REVIEW');
    await tx
      .update(sellers)
      .set({ status: 'PENDING_REVIEW', statusReason: null, submittedAt: new Date(), agreementVersion: version, agreementAcceptedAt: new Date() })
      .where(eq(sellers.id, s.id));
    await tx.insert(legalAcceptances).values({ userId: actor.userId!, documentCode: 'SELLER_AGREEMENT', version, context: `seller:${s.id}`, ip: actor.ip ?? null });
    await audit(tx, actor, { action: 'seller.application_submitted', entityType: 'seller', entityId: s.id, newValues: { agreementVersion: version } });
    const [store] = await tx.select({ name: stores.name }).from(stores).where(eq(stores.sellerId, s.id));
    await notify(tx, { event: 'SELLER_APPLICATION_SUBMITTED', userIds: [s.ownerUserId], vars: { store: store?.name }, link: '/seller' });
  });
}

/* ─────────────────────────── Admin decisions ─────────────────────────── */

export type SellerDecision = 'APPROVE' | 'REJECT' | 'REQUEST_MORE_INFORMATION' | 'SUSPEND' | 'RESTRICT' | 'REINSTATE';
const DECISION_TARGET: Record<SellerDecision, SellerStatus> = {
  APPROVE: 'APPROVED',
  REJECT: 'REJECTED',
  REQUEST_MORE_INFORMATION: 'MORE_INFO_REQUIRED',
  SUSPEND: 'SUSPENDED',
  RESTRICT: 'RESTRICTED',
  REINSTATE: 'APPROVED',
};

export async function decideSeller(actor: Actor, sellerId: string, decision: SellerDecision, reason?: string | null) {
  requirePermission(actor, decision === 'SUSPEND' || decision === 'RESTRICT' || decision === 'REINSTATE' ? 'sellers.suspend' : 'sellers.review');
  // Every decision except a plain approval is "sensitive" and requires a recorded reason.
  const why = decision === 'APPROVE' ? (reason?.trim() || null) : requireReason(reason);
  return db.transaction(async (tx) => {
    const [s] = await tx.select().from(sellers).where(eq(sellers.id, sellerId)).for('update');
    if (!s) throw notFound('البائع');
    if (s.ownerUserId === actor.userId) throw forbidden('لا يمكنك اتخاذ قرار على طلب بائع خاص بك');
    const to = DECISION_TARGET[decision];
    if (decision === 'APPROVE' && s.status !== 'PENDING_REVIEW') throw invalidState('يمكن الموافقة فقط على الطلبات قيد المراجعة');
    await transition(tx, actor, sellerMachine, s.id, s.status, to, why);
    const sets: Partial<Seller> = { status: to, statusReason: why };
    if (decision === 'APPROVE') {
      sets.approvedAt = new Date();
      sets.approvedBy = actor.userId;
      await tx.update(stores).set({ isVerified: true }).where(eq(stores.sellerId, s.id));
      // SELLER APPROVED ≠ PAYOUT DESTINATION VERIFIED: the onboarding payout method stays PENDING_VERIFICATION
      // until a holder of `sellers.payout.verify` verifies it (fresh 2FA) through verifyPayoutMethod.
      await tx.update(sellerDocuments).set({ status: 'ACCEPTED' }).where(and(eq(sellerDocuments.sellerId, s.id), isNull(sellerDocuments.supersededAt)));
      await ensureDefaultShippingRows(tx, s.id);
    }
    await tx.update(sellers).set(sets).where(eq(sellers.id, s.id));
    await audit(tx, actor, {
      action: `seller.${decision.toLowerCase()}`,
      entityType: 'seller',
      entityId: s.id,
      oldValues: { status: s.status },
      newValues: { status: to },
      reason: why,
    });
    const [store] = await tx.select({ name: stores.name }).from(stores).where(eq(stores.sellerId, s.id));
    const event =
      decision === 'APPROVE' ? 'SELLER_APPROVED' : decision === 'REJECT' ? 'SELLER_REJECTED' : decision === 'REQUEST_MORE_INFORMATION' ? 'SELLER_MORE_INFO_REQUIRED' : 'SELLER_STATUS_CHANGED';
    await notify(tx, { event, userIds: [s.ownerUserId], vars: { store: store?.name, reason: why, status: statusLabel(to) }, link: '/seller' });
    return to;
  });
}

/** Creates disabled shipping rows for every governorate so the seller only has to enable + price them. */
export async function ensureDefaultShippingRows(tx: DbOrTx, sellerId: string) {
  const govs = await tx.select({ id: governorates.id }).from(governorates);
  if (!govs.length) return;
  await tx
    .insert(sellerShippingRates)
    .values(govs.map((g) => ({ sellerId, governorateId: g.id, enabled: false, fee: 0, etaMinDays: 2, etaMaxDays: 5 })))
    .onConflictDoNothing();
}

/* ─────────────────────────── Seller settings ─────────────────────────── */

export const shippingRateSchema = z.object({
  governorateId: z.number().int().positive(),
  enabled: z.boolean(),
  fee: z.number().int().min(0).max(10_000_00),
  etaMinDays: z.number().int().min(0).max(60),
  etaMaxDays: z.number().int().min(0).max(60),
});

export async function setShippingRates(actor: Actor, rates: z.input<typeof shippingRateSchema>[]) {
  const sellerId = requireSeller(actor, 'store.manage');
  const parsed = rates.map((r) => parse(shippingRateSchema, r));
  for (const r of parsed) if (r.etaMaxDays < r.etaMinDays) throw validation('مدة التوصيل القصوى يجب أن تكون أكبر من أو تساوي الدنيا');
  await db.transaction(async (tx) => {
    const ids = [...new Set(parsed.map((r) => r.governorateId))];
    const known = ids.length ? await tx.select({ id: governorates.id, isActive: governorates.isActive }).from(governorates).where(inArray(governorates.id, ids)) : [];
    const active = new Map(known.map((g) => [g.id, g.isActive]));
    // Unknown governorates are refused; an inactive one may only be switched off, never offered for delivery.
    if (parsed.some((r) => !active.has(r.governorateId) || (r.enabled && !active.get(r.governorateId)))) throw validation('المحافظة غير متاحة. اختر محافظة من القائمة');
    for (const r of parsed) {
      await tx
        .insert(sellerShippingRates)
        .values({ sellerId, ...r })
        .onConflictDoUpdate({
          target: [sellerShippingRates.sellerId, sellerShippingRates.governorateId],
          set: { enabled: r.enabled, fee: r.fee, etaMinDays: r.etaMinDays, etaMaxDays: r.etaMaxDays, updatedAt: new Date() },
        });
    }
    await audit(tx, actor, { action: 'seller.shipping_rates_updated', entityType: 'seller', entityId: sellerId, newValues: { count: parsed.length, enabled: parsed.filter((r) => r.enabled).length } });
  });
}

export const storeSettingsSchema = z.object({
  name: z.string().trim().min(3).max(80),
  description: z.string().trim().max(2000).optional().default(''),
  returnAddress: z.string().trim().min(5).max(300),
  supportPhone: z.string().trim().max(20).optional().default(''),
  acceptsVoluntaryReturns: z.boolean(),
  voluntaryReturnDays: z.number().int().min(1).max(365).nullable(),
  returnConditions: z.string().trim().max(2000).optional().default(''),
  returnConditionKeys: z.array(z.enum(RETURN_CONDITION_KEYS)).max(RETURN_CONDITION_KEYS.length).optional().default([]),
  returnShippingPayer: z.enum(RETURN_SHIPPING_PAYERS).optional().default('BY_REASON'),
  shippingPolicy: z.string().trim().max(2000).optional().default(''),
  defaultProcessingDays: z.number().int().min(0).max(30),
  freeShippingThreshold: z.number().int().min(0).nullable(),
});

export async function updateStoreSettings(
  actor: Actor,
  input: z.input<typeof storeSettingsSchema>,
  uploads: { logo?: { data: Buffer; name: string } | null; banner?: { data: Buffer; name: string } | null } = {},
) {
  const sellerId = requireSeller(actor, 'store.manage');
  const d = parse(storeSettingsSchema, input);
  if (d.acceptsVoluntaryReturns && !d.voluntaryReturnDays) throw validation('حدد مدة الإرجاع الاختياري بالأيام');
  await db.transaction(async (tx) => {
    const [store] = await tx.select().from(stores).where(eq(stores.sellerId, sellerId)).for('update');
    if (!store) throw notFound('المتجر');
    const logo = uploads.logo ? await storeUpload(tx, actor, { purpose: 'STORE_LOGO', data: uploads.logo.data, originalName: uploads.logo.name }) : null;
    const banner = uploads.banner ? await storeUpload(tx, actor, { purpose: 'STORE_BANNER', data: uploads.banner.data, originalName: uploads.banner.name }) : null;
    await tx
      .update(stores)
      .set({
        name: d.name,
        description: d.description || null,
        returnAddress: d.returnAddress,
        supportPhone: d.supportPhone || null,
        acceptsVoluntaryReturns: d.acceptsVoluntaryReturns,
        voluntaryReturnDays: d.acceptsVoluntaryReturns ? d.voluntaryReturnDays : null,
        returnConditions: d.returnConditions || null,
        returnConditionKeys: d.acceptsVoluntaryReturns ? d.returnConditionKeys : [],
        returnShippingPayer: d.returnShippingPayer,
        shippingPolicy: d.shippingPolicy || null,
        defaultProcessingDays: d.defaultProcessingDays,
        freeShippingThreshold: d.freeShippingThreshold,
        ...(logo ? { logoFileId: logo.id } : {}),
        ...(banner ? { bannerFileId: banner.id } : {}),
      })
      .where(eq(stores.id, store.id));
    await audit(tx, actor, { action: 'seller.store_updated', entityType: 'store', entityId: store.id, oldValues: { name: store.name }, newValues: { name: d.name } });
  });
}

/**
 * Replace the store logo and/or banner only (Seller Center media; the Customer App's store screen). Same storage path as
 * updateStoreSettings: storeUpload with STORE_LOGO / STORE_BANNER (content sniffing, size caps, re-encoding, public
 * visibility only after the malware gate in production). store.manage; the seller is the session's, never a client id.
 */
export async function updateStoreMedia(actor: Actor, uploads: { logo?: { data: Buffer; name: string } | null; banner?: { data: Buffer; name: string } | null }) {
  const sellerId = requireSeller(actor, 'store.manage');
  if (!uploads.logo && !uploads.banner) throw validation('اختار صورة الشعار أو الغلاف');
  await db.transaction(async (tx) => {
    const [store] = await tx.select().from(stores).where(eq(stores.sellerId, sellerId)).for('update');
    if (!store) throw notFound('المتجر');
    const logo = uploads.logo ? await storeUpload(tx, actor, { purpose: 'STORE_LOGO', data: uploads.logo.data, originalName: uploads.logo.name }) : null;
    const banner = uploads.banner ? await storeUpload(tx, actor, { purpose: 'STORE_BANNER', data: uploads.banner.data, originalName: uploads.banner.name }) : null;
    await tx
      .update(stores)
      .set({ ...(logo ? { logoFileId: logo.id } : {}), ...(banner ? { bannerFileId: banner.id } : {}) })
      .where(eq(stores.id, store.id));
    await audit(tx, actor, {
      action: 'seller.store_media_updated',
      entityType: 'store',
      entityId: store.id,
      oldValues: { logoFileId: store.logoFileId, bannerFileId: store.bannerFileId },
      newValues: { logoFileId: logo?.id ?? store.logoFileId, bannerFileId: banner?.id ?? store.bannerFileId },
    });
  });
}

/* ─────────────────────────── Seller staff ─────────────────────────── */

/* ─────────────────────────── Store team invitations (F-6) ───────────────────────────
 * Nobody becomes a store member without explicitly accepting. An invitation is bound to the invited account
 * (no bearer token to leak or forward); store permissions exist only once a seller_members row is written,
 * which happens solely inside acceptStaffInvitation. Accept/decline/revoke are row-locked and idempotent. */

export const STAFF_INVITATION_TTL_MS = 7 * 24 * 60 * 60 * 1000;
export const STAFF_INVITATIONS_PATH = '/account/store-invitations';

/** Checks that keep one Seller Center identity per person; re-run at acceptance time (things change while pending). */
async function assertInvitable(tx: DbOrTx, sellerId: string, userId: string) {
  const [u] = await tx.select().from(users).where(eq(users.id, userId));
  if (!u) throw notFound('الحساب');
  // Staff of EDMN can never be made members of a store (their access must stay separate from any seller).
  if (u.isStaff) throw validation('الحساب ده تابع لفريق عمل اضمن ومينفعش يتضاف لمتجر');
  const [owner] = await tx.select({ id: sellers.id }).from(sellers).where(eq(sellers.ownerUserId, u.id));
  if (owner) throw validation('صاحب الحساب ده عنده متجر بالفعل');
  const [member] = await tx.select({ sellerId: sellerMembers.sellerId }).from(sellerMembers).where(and(eq(sellerMembers.userId, u.id), eq(sellerMembers.isActive, true)));
  if (member) throw validation(member.sellerId === sellerId ? 'صاحب الحساب ده عضو بالفعل في فريق المتجر' : 'صاحب الحساب ده عضو بالفعل في متجر تاني');
}

/** New team access only for a store in good standing (not suspended, restricted, rejected or still in review). */
async function assertStoreAcceptsTeam(tx: DbOrTx, sellerId: string) {
  const [s] = await tx.select({ status: sellers.status }).from(sellers).where(eq(sellers.id, sellerId)).for('update');
  if (!s) throw notFound('المتجر');
  if (s.status !== 'APPROVED') throw invalidState('المتجر مش مفعّل حاليًا، فمينفعش يضيف أعضاء جداد لفريقه');
}

export async function inviteStaffMember(actor: Actor, email: string, role: string) {
  const sellerId = requireSeller(actor, 'staff.manage');
  if (!(role in SELLER_ROLE_PERMISSIONS) || role === 'STORE_OWNER') throw validation('دور غير صالح');
  return db.transaction(async (tx) => {
    await assertStoreAcceptsTeam(tx, sellerId);
    const [u] = await tx.select({ id: users.id }).from(users).where(eq(users.email, email.trim().toLowerCase()));
    if (!u) throw validation('مفيش حساب على اضمن بالبريد ده. اطلب منه يعمل حساب الأول');
    if (u.id === actor.userId) throw validation('مينفعش تدعو نفسك');
    await assertInvitable(tx, sellerId, u.id);
    const now = new Date();
    // A stale open invitation for the same person is closed as EXPIRED before a fresh one is issued.
    await tx
      .update(sellerMemberInvitations)
      .set({ status: 'EXPIRED', respondedAt: now })
      .where(and(eq(sellerMemberInvitations.sellerId, sellerId), eq(sellerMemberInvitations.invitedUserId, u.id), eq(sellerMemberInvitations.status, 'PENDING'), lt(sellerMemberInvitations.expiresAt, now)));
    const [inv] = await tx
      .insert(sellerMemberInvitations)
      .values({ sellerId, invitedUserId: u.id, role: role as 'STORE_MANAGER', invitedBy: actor.userId!, expiresAt: new Date(now.getTime() + STAFF_INVITATION_TTL_MS) })
      .onConflictDoNothing()
      .returning();
    if (!inv) throw conflict('فيه دعوة مفتوحة بالفعل للشخص ده');
    await audit(tx, actor, { action: 'seller.staff_invited', entityType: 'seller_member_invitation', entityId: inv.id, newValues: { sellerId, userId: u.id, role } });
    const [store] = await tx.select({ name: stores.name }).from(stores).where(eq(stores.sellerId, sellerId));
    await notify(tx, {
      event: 'ACCOUNT_SECURITY',
      userIds: [u.id],
      vars: { message: `متجر «${store?.name ?? 'على اضمن'}» بيدعوك تنضم لفريقه بدور ${label('sellerRole', role)}. مفيش أي صلاحية هتتفعّل غير لما توافق بنفسك من صفحة دعوات المتاجر. لو مش متوقع الدعوة دي، ارفضها.` },
      link: STAFF_INVITATIONS_PATH,
      dedupeKey: `store-invite:${inv.id}`,
    });
    return inv;
  });
}

export async function revokeStaffInvitation(actor: Actor, invitationId: string) {
  const sellerId = requireSeller(actor, 'staff.manage');
  if (!z.string().uuid().safeParse(invitationId).success) throw notFound('الدعوة');
  return db.transaction(async (tx) => {
    const [inv] = await tx.select().from(sellerMemberInvitations).where(and(eq(sellerMemberInvitations.id, invitationId), eq(sellerMemberInvitations.sellerId, sellerId))).for('update');
    if (!inv) throw notFound('الدعوة');
    if (inv.status === 'REVOKED') return inv; // idempotent retry
    if (inv.status !== 'PENDING') throw invalidState('الدعوة دي اتردّ عليها بالفعل ومينفعش تتلغي. لو العضو اتضاف، تقدر تشيله من الفريق.');
    const [row] = await tx.update(sellerMemberInvitations).set({ status: 'REVOKED', revokedBy: actor.userId!, respondedAt: new Date() }).where(and(eq(sellerMemberInvitations.id, inv.id), eq(sellerMemberInvitations.status, 'PENDING'))).returning();
    await audit(tx, actor, { action: 'seller.staff_invitation_revoked', entityType: 'seller_member_invitation', entityId: inv.id, oldValues: { status: 'PENDING' }, newValues: { status: 'REVOKED', sellerId, userId: inv.invitedUserId } });
    return row;
  });
}

/** The invited user (and only them) accepts or declines. Unknown and foreign invitations look the same (404). */
export async function respondToStaffInvitation(actor: Actor, invitationId: string, decision: 'ACCEPT' | 'DECLINE') {
  const userId = requireUser(actor);
  if (actor.type === 'ADMIN') throw forbidden();
  if (!z.string().uuid().safeParse(invitationId).success) throw notFound('الدعوة');
  const target = decision === 'ACCEPT' ? 'ACCEPTED' : 'DECLINED';
  const result = await db.transaction(async (tx) => {
    const [inv] = await tx.select().from(sellerMemberInvitations).where(eq(sellerMemberInvitations.id, invitationId)).for('update');
    if (!inv || inv.invitedUserId !== userId) throw notFound('الدعوة');
    if (inv.status === target) return { inv, expired: false }; // idempotent retry
    if (inv.status === 'REVOKED') throw invalidState('صاحب المتجر لغى الدعوة دي');
    if (inv.status !== 'PENDING') throw invalidState('الدعوة دي اتردّ عليها أو انتهت');
    const now = new Date();
    if (inv.expiresAt.getTime() <= now.getTime()) {
      await tx.update(sellerMemberInvitations).set({ status: 'EXPIRED', respondedAt: now }).where(eq(sellerMemberInvitations.id, inv.id));
      await audit(tx, actor, { action: 'seller.staff_invitation_expired', entityType: 'seller_member_invitation', entityId: inv.id, newValues: { sellerId: inv.sellerId, userId } });
      return { inv, expired: true };
    }
    if (decision === 'ACCEPT') {
      await assertStoreAcceptsTeam(tx, inv.sellerId);
      await assertInvitable(tx, inv.sellerId, userId);
      // The only place a membership is written: permissions start now, never before.
      await tx
        .insert(sellerMembers)
        .values({ sellerId: inv.sellerId, userId, role: inv.role })
        .onConflictDoUpdate({ target: [sellerMembers.sellerId, sellerMembers.userId], set: { role: inv.role, isActive: true } });
    }
    const [row] = await tx.update(sellerMemberInvitations).set({ status: target, respondedAt: now }).where(and(eq(sellerMemberInvitations.id, inv.id), eq(sellerMemberInvitations.status, 'PENDING'))).returning();
    await audit(tx, actor, { action: decision === 'ACCEPT' ? 'seller.staff_invitation_accepted' : 'seller.staff_invitation_declined', entityType: 'seller_member_invitation', entityId: inv.id, oldValues: { status: 'PENDING' }, newValues: { status: target, sellerId: inv.sellerId, userId, role: inv.role } });
    const [s] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, inv.sellerId));
    const [u] = await tx.select({ fullName: users.fullName }).from(users).where(eq(users.id, userId));
    if (s) await notify(tx, { event: 'ACCOUNT_SECURITY', userIds: [s.ownerUserId], vars: { message: decision === 'ACCEPT' ? `${u?.fullName ?? 'العضو'} قبل الدعوة وانضم لفريق متجرك.` : `${u?.fullName ?? 'الشخص'} رفض الدعوة للانضمام لفريق متجرك.` }, link: '/seller/settings', dedupeKey: `store-invite-${target}:${inv.id}` });
    return { inv: row, expired: false };
  });
  if (result.expired) throw invalidState('الدعوة دي انتهت صلاحيتها. اطلب من صاحب المتجر يبعت دعوة جديدة.');
  return result.inv;
}

/** Open = still PENDING and not past its expiry (an unanswered expired invitation is shown as expired). */
export function splitInvitations<T extends { inv: { status: string; expiresAt: Date } }>(rows: T[], now = Date.now()) {
  const isOpen = (r: T) => r.inv.status === 'PENDING' && r.inv.expiresAt.getTime() > now;
  return { open: rows.filter(isOpen), past: rows.filter((r) => !isOpen(r)) };
}

export async function staffInvitationsForUser(userId: string) {
  return db
    .select({ inv: sellerMemberInvitations, storeName: stores.name })
    .from(sellerMemberInvitations)
    .leftJoin(stores, eq(stores.sellerId, sellerMemberInvitations.sellerId))
    .where(eq(sellerMemberInvitations.invitedUserId, userId))
    .orderBy(desc(sellerMemberInvitations.createdAt))
    .limit(50);
}

export async function staffInvitationsForSeller(actor: Actor) {
  const sellerId = requireSeller(actor, 'staff.manage');
  return db
    .select({ inv: sellerMemberInvitations, name: users.fullName, email: users.email })
    .from(sellerMemberInvitations)
    .innerJoin(users, eq(users.id, sellerMemberInvitations.invitedUserId))
    .where(eq(sellerMemberInvitations.sellerId, sellerId))
    .orderBy(desc(sellerMemberInvitations.createdAt))
    .limit(50);
}

export async function removeStaffMember(actor: Actor, userId: string) {
  const sellerId = requireSeller(actor, 'staff.manage');
  await db.transaction(async (tx) => {
    await tx.update(sellerMembers).set({ isActive: false }).where(and(eq(sellerMembers.sellerId, sellerId), eq(sellerMembers.userId, userId)));
    await audit(tx, actor, { action: 'seller.staff_removed', entityType: 'seller', entityId: sellerId, newValues: { userId } });
  });
}

/* ─────────────────────────── Admin reads ─────────────────────────── */

/** Reveal a seller's national ID to an authorized reviewer. Every reveal is audited. */
export async function revealNationalId(actor: Actor, sellerId: string): Promise<string> {
  requirePermission(actor, 'sellers.documents.view');
  requireStepUp(actor);
  return db.transaction(async (tx) => {
    const [s] = await tx.select().from(sellers).where(eq(sellers.id, sellerId));
    if (!s?.nationalIdEnc) throw notFound('الرقم القومي');
    await audit(tx, actor, { action: 'seller.national_id_revealed', entityType: 'seller', entityId: sellerId });
    const { decrypt } = await import('@/server/core/crypto');
    return decrypt(s.nationalIdEnc);
  });
}

export async function sellerDocumentsFor(actor: Actor, sellerId: string) {
  requirePermission(actor, 'sellers.documents.view');
  return db
    .select({ doc: sellerDocuments, file: { id: files.id, mimeType: files.mimeType, sizeBytes: files.sizeBytes } })
    .from(sellerDocuments)
    .innerJoin(files, eq(files.id, sellerDocuments.fileId))
    .where(and(eq(sellerDocuments.sellerId, sellerId), isNull(sellerDocuments.supersededAt)));
}

export function assertSellerOwns(actor: Actor, sellerId: string) {
  if (actor.type !== 'SELLER' || actor.sellerId !== sellerId) throw forbidden();
}
