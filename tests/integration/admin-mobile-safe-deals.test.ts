import { randomBytes, randomUUID } from 'node:crypto';
import { and, desc, eq } from 'drizzle-orm';
import { beforeAll, describe, expect, it } from 'vitest';
import { POST as adminLoginRoute } from '@/app/api/v1/admin/auth/login/route';
import { POST as adminMfaEnrollRoute } from '@/app/api/v1/admin/auth/mfa/enroll/route';
import { POST as adminMfaVerifyRoute } from '@/app/api/v1/admin/auth/mfa/verify/route';
import { GET as releaseQueueRoute } from '@/app/api/v1/admin/deals/queue/route';
import { GET as reportsRoute } from '@/app/api/v1/admin/deals/reports/route';
import { POST as reviewReportRoute } from '@/app/api/v1/admin/deals/reports/[reportId]/review/route';
import { GET as settingsRoute, POST as updateSettingRoute } from '@/app/api/v1/admin/settings/safe-deals/route';
import { verifyAccessToken } from '@/server/auth/mobile';
import { totpCode } from '@/server/auth/totp';
import { customerActor } from '@/server/auth/actors';
import type { Actor } from '@/server/core/actor';
import { db } from '@/server/db/client';
import { auditLogs, externalDeals, rolePermissions, roles, sessions } from '@/server/db/schema';
import {
  claimInvitation,
  confirmDealReceipt,
  createDeal,
  inviteSeller,
  markDealDelivered,
  reportDeal,
  respondToOffer,
  saveDealStep,
  startDealPayment,
  submitSellerOffer,
} from '@/server/modules/deals/service';
import { confirmPayment, startReview, submitProof } from '@/server/modules/payments/service';
import { ensurePaymentSetup, makeAdmin, makeUser, png } from '../helpers/factory';

/**
 * SAFE-DEALS in the Admin App, through the real route handlers: the release queue, the deal-report queue and its review,
 * and the six SAFE-DEALS settings. Each one is checked for its permission, its shape and the audit it leaves.
 */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const BASE = 'http://localhost/api/v1';
const inst = () => randomBytes(18).toString('base64url');
const device = () => ({ installationId: inst(), platform: 'IOS' as const, deviceName: 'iPhone', appVersion: '1.0.0' });

async function call(h: Handler, path: string, o: { body?: unknown; token?: string; params?: Record<string, string>; idem?: string } = {}) {
  const headers: Record<string, string> = { 'x-edmn-installation': inst() };
  if (o.body !== undefined) headers['content-type'] = 'application/json';
  if (o.token) headers.authorization = `Bearer ${o.token}`;
  if (o.idem) headers['idempotency-key'] = o.idem;
  const res = await h(new Request(`${BASE}${path}`, { method: o.body !== undefined ? 'POST' : 'GET', headers, body: o.body !== undefined ? JSON.stringify(o.body) : undefined }), {
    params: Promise.resolve(o.params ?? {}),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

/** A staff session with MFA verified (which also counts as a fresh step-up). */
async function staff(roleCodes: string[]) {
  const u = await makeUser({ staff: true, roles: roleCodes });
  const login = await call(adminLoginRoute as Handler, '/admin/auth/login', { body: { identifier: u.email, password: 'Test@12345', device: device() } });
  expect(login.status, JSON.stringify(login.body)).toBe(200);
  const token = login.body.tokens.accessToken as string;
  const enroll = await call(adminMfaEnrollRoute as Handler, '/admin/auth/mfa/enroll', { body: {}, token });
  const v = await call(adminMfaVerifyRoute as Handler, '/admin/auth/mfa/verify', { body: { code: totpCode(enroll.body.secret) }, token });
  expect(v.status, JSON.stringify(v.body)).toBe(200);
  return { user: u, token };
}

/** A staff role holding one unrelated permission, to prove each denial. */
async function unrelatedRole() {
  const code = `T_SD_${randomBytes(4).toString('hex').toUpperCase()}`;
  await db.insert(roles).values({ code, nameAr: 'دور اختبار', nameEn: 'Test role' });
  await db.insert(rolePermissions).values({ roleCode: code, permission: 'reviews.moderate' });
  return code;
}

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

/** A SERVICE deal paid, declared delivered with proof, and confirmed by the buyer: it is now waiting for its payout. */
async function confirmedServiceDeal() {
  const buyer = customerActor((await makeUser()).id);
  const seller = customerActor((await makeUser()).id);
  const deal = await createDeal(buyer, { title: 'تصميم شعار لمحل في المنصورة', description: 'تصميم شعار مع ملفات المصدر النهائية', condition: 'NEW', quantity: 1, dealType: 'SERVICE' });
  await saveDealStep(buyer, deal.id, 2, { unitPrice: '3000' });
  await saveDealStep(buyer, deal.id, 3, { deliveryMethod: 'تسليم ملفات أونلاين', deliveryDeadline: new Date(Date.now() + 3 * 86400_000), inspectionDays: 2 });
  await saveDealStep(buyer, deal.id, 5, { loc_governorateId: '1', loc_building: '5', loc_city: 'القاهرة', loc_street: 'شارع قصر النيل' });
  const { link } = await inviteSeller(buyer, deal.id, true);
  await claimInvitation(seller, link.split('/').pop()!);
  const { version } = await submitSellerOffer(
    seller,
    deal.id,
    {
      details: { fullName: 'مصمم مستقل' },
      location: { governorateId: 2, city: 'الجيزة', street: 'شارع فيصل', building: '7' },
      payout: { type: 'INSTAPAY', holderName: 'مصمم مستقل', instapayAddress: 'designer@instapay' },
      offer: { shippingFee: '0', deliveryMethod: 'تسليم ملفات أونلاين', deliveryMinDays: 1, deliveryMaxDays: 3, processingDays: 1, defects: 'لا يوجد' },
      returnPolicy: { type: 'NONE' },
    },
    true,
  );
  await respondToOffer(buyer, deal.id, version, 'ACCEPT');
  const p = await startDealPayment(buyer, deal.id, 'INSTAPAY');
  const { submission } = await submitProof(buyer, p.id, { claimedAmount: String(p.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'p.png' });
  await startReview(await makeAdmin(['PAYMENT_REVIEWER']), p.id);
  await confirmPayment(admin, p.id, submission.id);
  await markDealDelivered(seller, deal.id, 'تم تسليم ملفات الشعار على الإيميل المتفق عليه', [{ data: await png(), name: 'delivery.png' }]);
  await confirmDealReceipt(buyer, deal.id);
  return { buyer, seller, dealId: deal.id };
}

describe('admin app: SAFE-DEALS release queue', () => {
  it('lists a confirmed deal with the payout the release will pay, in integer piastres', async () => {
    const { dealId } = await confirmedServiceDeal();
    const { token } = await staff(['SUPER_ADMIN']);
    const r = await call(releaseQueueRoute as Handler, '/admin/deals/queue', { token });
    expect(r.status, JSON.stringify(r.body)).toBe(200);
    expect(Number.isInteger(r.body.kycThreshold)).toBe(true);
    const item = r.body.items.find((i: { dealId: string }) => i.dealId === dealId);
    expect(item).toBeDefined();
    const [d] = await db.select().from(externalDeals).where(eq(externalDeals.id, dealId));
    const remaining = d.buyerPays! - d.pendingBuyerRefund;
    // The same formula releaseDeal pays: what the buyer paid, less the commission frozen on the deal.
    expect(item.payout).toBe(remaining - Math.min(d.feeAmount, remaining));
    expect(item.dealType).toBe('SERVICE');
    expect(item.feeAmount).toBe(d.feeAmount);
    for (const v of [item.buyerPays, item.feeAmount, item.payout, item.buyerFeeAmount, item.sellerFeeAmount]) expect(Number.isInteger(v)).toBe(true);
    // Locked exactly when the payout is above the threshold and the payee is not verified.
    expect(item.releaseLocked).toBe(item.payout > r.body.kycThreshold && item.payeeIdentity !== 'APPROVED');
    expect(item.lockReason === null).toBe(!item.releaseLocked);
  });

  it('is refused (403) to a staff role without a finance or deals permission', async () => {
    const { token } = await staff([await unrelatedRole()]);
    const r = await call(releaseQueueRoute as Handler, '/admin/deals/queue', { token });
    expect(r.status).toBe(403);
    expect(r.body.code).toBe('forbidden');
  });
});

describe('admin app: SAFE-DEALS reports', () => {
  it('a report is listed, filtered by type, reviewed with a reason, closed, and audited', async () => {
    const { buyer, dealId } = await confirmedServiceDeal();
    const { reportId } = await reportDeal(buyer, dealId, { reason: 'OTHER', note: 'الملفات ناقصة نسخة الطباعة' });
    const { user, token } = await staff(['SUPER_ADMIN']);

    const open = await call(reportsRoute as Handler, '/admin/deals/reports?type=SERVICE', { token });
    expect(open.status, JSON.stringify(open.body)).toBe(200);
    const row = open.body.items.find((i: { id: string }) => i.id === reportId);
    expect(row).toMatchObject({ dealId, dealType: 'SERVICE', reason: 'OTHER', status: 'OPEN' });
    expect(row.reporterName).toBeTruthy();
    // The type filter is applied on the deal, not ignored.
    const product = await call(reportsRoute as Handler, '/admin/deals/reports?type=PRODUCT', { token });
    expect(product.body.items.some((i: { id: string }) => i.id === reportId)).toBe(false);

    const path = `/admin/deals/reports/${reportId}/review`;
    const params = { reportId };
    // A reason is mandatory.
    const noNote = await call(reviewReportRoute as Handler, path, { body: { action: 'REVIEWED', note: '' }, token, params, idem: inst() });
    expect(noNote.status).toBe(422);
    const reviewed = await call(reviewReportRoute as Handler, path, { body: { action: 'REVIEWED', note: 'اتواصلنا مع الطرفين' }, token, params, idem: inst() });
    expect(reviewed.status, JSON.stringify(reviewed.body)).toBe(200);
    expect(reviewed.body.status).toBe('REVIEWED');
    const tab = await call(reportsRoute as Handler, '/admin/deals/reports?status=REVIEWED', { token });
    expect(tab.body.items.some((i: { id: string }) => i.id === reportId)).toBe(true);

    const closed = await call(reviewReportRoute as Handler, path, { body: { action: 'CLOSED', note: 'اتحلت بين الطرفين' }, token, params, idem: inst() });
    expect(closed.status).toBe(200);
    // A closed report stays closed.
    const again = await call(reviewReportRoute as Handler, path, { body: { action: 'REVIEWED', note: 'محاولة تانية' }, token, params, idem: inst() });
    expect(again.status).toBe(409);
    expect(again.body.code).toBe('invalid_state');

    const trail = await db
      .select()
      .from(auditLogs)
      .where(and(eq(auditLogs.entityId, dealId), eq(auditLogs.action, 'deal.report_reviewed')))
      .orderBy(desc(auditLogs.createdAt));
    expect(trail).toHaveLength(2);
    expect(trail[0].actorUserId).toBe(user.id);
    expect(trail[0].reason).toBe('اتحلت بين الطرفين');
    // Reviewing a report never moves the deal or its money.
    const [d] = await db.select().from(externalDeals).where(eq(externalDeals.id, dealId));
    expect(d.status).toBe('BUYER_CONFIRMED_RECEIPT');
  });

  it('the queue and the review are refused (403) without deals.manage', async () => {
    const { buyer, dealId } = await confirmedServiceDeal();
    const { reportId } = await reportDeal(buyer, dealId, { reason: 'OTHER' });
    const { token } = await staff([await unrelatedRole()]);
    expect((await call(reportsRoute as Handler, '/admin/deals/reports', { token })).status).toBe(403);
    const r = await call(reviewReportRoute as Handler, `/admin/deals/reports/${reportId}/review`, {
      body: { action: 'CLOSED', note: 'غير مصرح' },
      token,
      params: { reportId },
      idem: inst(),
    });
    expect(r.status).toBe(403);
  });
});

describe('admin app: SAFE-DEALS settings', () => {
  const KEY = 'safeDeals.responseWindowHours';

  it('lists exactly the six keys with the bounds the server enforces', async () => {
    const { token } = await staff(['SUPER_ADMIN']);
    const r = await call(settingsRoute as Handler, '/admin/settings/safe-deals', { token });
    expect(r.status, JSON.stringify(r.body)).toBe(200);
    expect(r.body.items.map((i: { key: string }) => i.key).sort()).toEqual(
      [
        'safeDeals.advanceCommissionBps',
        'safeDeals.commissionPayer',
        'safeDeals.deliveryGraceHours',
        'safeDeals.kycReleaseThreshold',
        'safeDeals.responseWindowHours',
        'safeDeals.serviceCommissionBps',
      ].sort(),
    );
    const payer = r.body.items.find((i: { key: string }) => i.key === 'safeDeals.commissionPayer');
    expect(payer).toMatchObject({ kind: 'enum', options: ['SELLER', 'BUYER', 'SPLIT'] });
    expect(r.body.items.find((i: { key: string }) => i.key === KEY)).toMatchObject({ kind: 'int', min: 1, max: 336 });
  });

  it('a change needs a reason and a fresh step-up, stays inside the bounds and the six keys, and is audited', async () => {
    const { user, token } = await staff(['SUPER_ADMIN']);
    // `null` means "send no Idempotency-Key"; a default parameter would turn `undefined` back into a fresh key.
    const post = (body: unknown, idem: string | null = inst()) =>
      call(updateSettingRoute as Handler, '/admin/settings/safe-deals', { body, token, idem: idem ?? undefined });

    const noKey = await post({ key: KEY, intValue: 72, enumValue: null, reason: 'تمديد مهلة الرد للعيد' }, null);
    expect(noKey.status).toBe(400);
    expect(noKey.body.code).toBe('idempotency_key_required');
    expect((await post({ key: KEY, intValue: 72, enumValue: null, reason: '' })).status).toBe(422);
    expect((await post({ key: KEY, intValue: 0, enumValue: null, reason: 'قيمة برا الحدود' })).status).toBe(422);
    expect((await post({ key: 'payments.realMoneyEnabled', intValue: null, enumValue: 'true', reason: 'محاولة لإعداد تاني' })).status).toBe(422);

    const ok = await post({ key: KEY, intValue: 72, enumValue: null, reason: 'تمديد مهلة الرد للعيد' });
    expect(ok.status, JSON.stringify(ok.body)).toBe(200);
    expect(ok.body).toMatchObject({ key: KEY, kind: 'int', intValue: 72 });
    const [a] = await db
      .select()
      .from(auditLogs)
      .where(and(eq(auditLogs.entityId, KEY), eq(auditLogs.action, 'settings.update')))
      .orderBy(desc(auditLogs.createdAt));
    expect(a.actorUserId).toBe(user.id);
    expect(a.reason).toBe('تمديد مهلة الرد للعيد');
    expect(a.newValues).toEqual({ value: 72 });

    // A stale step-up is refused before anything is written.
    const sid = verifyAccessToken(token)!.sid;
    await db.update(sessions).set({ stepUpAt: new Date(Date.now() - 3600_000) }).where(eq(sessions.id, sid));
    const stale = await post({ key: KEY, intValue: 96, enumValue: null, reason: 'من غير تأكيد جديد' });
    expect(stale.status).toBe(401);
    expect(stale.body.code).toBe('step_up_required');
    const now = await call(settingsRoute as Handler, '/admin/settings/safe-deals', { token });
    expect(now.body.items.find((i: { key: string }) => i.key === KEY).intValue).toBe(72);
  });

  it('is refused (403) without settings.manage', async () => {
    const { token } = await staff([await unrelatedRole()]);
    expect((await call(settingsRoute as Handler, '/admin/settings/safe-deals', { token })).status).toBe(403);
    const r = await call(updateSettingRoute as Handler, '/admin/settings/safe-deals', {
      body: { key: KEY, intValue: 24, enumValue: null, reason: 'غير مصرح' },
      token,
      idem: inst(),
    });
    expect(r.status).toBe(403);
  });
});
