import { z } from 'zod';
import {
  adminMobileStepUp,
  adminMobileTotpEnrollment,
  adminMobileVerifyMfa,
  adminRevokeUserSessions,
  listMySessions,
  logoutCurrentSession,
  mobileLogin,
  myProfile,
  refreshMobileSession,
  revokeMyOtherSessions,
  revokeMySession,
} from '@/server/auth/mobile';
import { adminDashboard, rangeFromPreset } from '@/server/modules/reports/service';
import { realMoneyEnabled } from '@/server/modules/settings';
import { pushTokenStatus, registerPushToken, unregisterPushToken } from '@/server/modules/notifications/device-push';
import { adminCouponList, adminCouponUsage, couponApiRow, COUPON_STATUSES } from '@/server/modules/promo/coupons';
import { adminFlashDealQueue, FLASH_DEAL_STATUSES } from '@/server/modules/promo/flash';
import { defineRoute } from '../http';
import { deviceInfo, isoDateTime, ok, profile, revokedCount, sessionList, sessionResult, tokenPair, uuid, piastres } from '../schemas';

/**
 * Admin App (separate binary, separate audience). Sessions are ADMIN_MOBILE: staff only, mandatory TOTP before any
 * admin API, staff idle timeout, fresh 2FA (step-up) for sensitive actions — the same rules as the web console.
 * Phase 1 deliberately exposes NO financial mutation (no withdrawal approval, settlement, refund or ledger action).
 */
const totp = z.object({ code: z.string().regex(/^\d{6}$/) });

export const adminLogin = defineRoute({
  id: 'adminLogin',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/login',
  summary: 'Staff sign-in (returns a pre-MFA session)',
  tags: ['Admin Auth'],
  auth: 'none',
  rate: 'auth',
  errors: ['unauthenticated', 'rate_limited'],
  body: z.object({ identifier: z.string().trim().min(3).max(200), password: z.string().min(1).max(200), device: deviceInfo, captchaToken: z.string().max(4096).optional() }),
  response: sessionResult,
  handler: ({ body, meta }) => mobileLogin({ ...body, app: 'ADMIN' }, meta),
});

export const adminRefresh = defineRoute({
  id: 'adminRefreshToken',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/token/refresh',
  summary: 'Rotate the Admin App refresh token',
  tags: ['Admin Auth'],
  auth: 'none',
  rate: 'auth',
  errors: ['unauthenticated'],
  body: z.object({ refreshToken: z.string().min(20).max(100), installationId: deviceInfo.shape.installationId }),
  response: tokenPair,
  handler: ({ body, meta }) => refreshMobileSession(body.refreshToken, body.installationId, 'ADMIN_MOBILE', meta),
});

export const adminMfaEnroll = defineRoute({
  id: 'adminMfaEnroll',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/mfa/enroll',
  summary: 'Start TOTP enrolment (staff without an authenticator yet)',
  tags: ['Admin Auth'],
  auth: 'admin-pre-mfa',
  rate: 'sensitive',
  response: z.object({ secret: z.string(), otpauthUri: z.string() }),
  handler: ({ actor }) => adminMobileTotpEnrollment(actor!),
});

export const adminMfaVerify = defineRoute({
  id: 'adminMfaVerify',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/mfa/verify',
  summary: 'Verify TOTP for this session (required before any admin API)',
  tags: ['Admin Auth'],
  auth: 'admin-pre-mfa',
  rate: 'sensitive',
  errors: ['unauthenticated', 'rate_limited'],
  body: totp,
  response: z.object({ mfaVerifiedAt: isoDateTime }),
  handler: ({ actor, body, meta }) => adminMobileVerifyMfa(actor!, body.code, meta),
});

export const adminStepUp = defineRoute({
  id: 'adminStepUp',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/step-up',
  summary: 'Fresh 2FA for sensitive actions (valid 10 minutes)',
  tags: ['Admin Auth'],
  auth: 'admin',
  rate: 'sensitive',
  errors: ['unauthenticated', 'rate_limited'],
  body: totp,
  response: z.object({ stepUpAt: isoDateTime }),
  handler: ({ actor, body, meta }) => adminMobileStepUp(actor!, body.code, meta),
});

export const adminLogout = defineRoute({
  id: 'adminLogout',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/auth/logout',
  summary: 'Sign out this device',
  tags: ['Admin Auth'],
  auth: 'admin-pre-mfa',
  rate: 'write',
  response: ok,
  handler: async ({ actor }) => {
    await logoutCurrentSession(actor!);
    return { ok: true as const };
  },
});

export const adminMe = defineRoute({
  id: 'adminGetMe',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/me',
  summary: 'The signed-in staff member and effective permissions',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'read',
  response: profile,
  handler: ({ actor }) => myProfile(actor!),
});

export const adminMySessions = defineRoute({
  id: 'adminListMySessions',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/me/sessions',
  summary: 'My staff sessions (admin web and Admin App)',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'read',
  response: sessionList,
  handler: async ({ actor }) => ({ items: await listMySessions(actor!) }),
});

export const adminRevokeMySession = defineRoute({
  id: 'adminRevokeMySession',
  api: 'admin',
  method: 'DELETE',
  path: '/api/v1/admin/me/sessions/{sessionId}',
  summary: 'Sign out one of my staff sessions remotely',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  errors: ['not_found'],
  params: z.object({ sessionId: z.string().regex(/^[a-f0-9]{32}$/) }),
  response: ok,
  handler: async ({ actor, params }) => {
    await revokeMySession(actor!, params.sessionId);
    return { ok: true as const };
  },
});

export const adminRevokeMyOthers = defineRoute({
  id: 'adminRevokeMyOtherSessions',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/me/sessions/revoke-others',
  summary: 'Sign out all my other staff sessions',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  response: revokedCount,
  handler: ({ actor }) => revokeMyOtherSessions(actor!),
});

export const adminRevokeUser = defineRoute({
  id: 'adminRevokeUserSessions',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/users/{userId}/sessions/revoke',
  summary: "Revoke every session of another account (lost device, compromise, offboarding)",
  description: 'Requires customers.manage (customer accounts) or roles.manage (staff accounts), fresh 2FA and a reason. Audited.',
  tags: ['Admin Security'],
  auth: 'admin',
  rate: 'sensitive',
  idempotency: 'required',
  errors: ['forbidden', 'step_up_required', 'not_found'],
  params: z.object({ userId: z.uuid() }),
  body: z.object({ reason: z.string().trim().min(5).max(500) }),
  response: revokedCount,
  handler: ({ actor, params, body }) => adminRevokeUserSessions(actor!, params.userId, body.reason),
});

const named = z.array(z.object({ name: z.string(), gmv: z.number().int() }));

/**
 * Operational dashboard: the same figures and the same permission (dashboard.view) as the web console's /admin page.
 * Read-only. Amounts are integer piastres; `realMoney: false` tells the app every figure comes from test payments.
 */
export const adminDashboardRoute = defineRoute({
  id: 'adminGetDashboard',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/dashboard',
  summary: 'Executive KPIs and operational queues (read-only)',
  tags: ['Admin Operations'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ range: z.enum(['today', '7d', '30d', '90d', '365d']).optional() }),
  response: z.object({
    range: z.enum(['today', '7d', '30d', '90d', '365d']),
    realMoney: z.boolean(),
    kpis: z.object({
      gmv: z.number().int(), revenue: z.number().int(), ordersTotal: z.number().int(), ordersPaid: z.number().int(), aov: z.number().int(),
      deals: z.number().int(), dealsValue: z.number().int(), activeBuyers: z.number().int(), activeSellers: z.number().int(),
      returnRate: z.number(), disputeRate: z.number(),
    }),
    queues: z.object({
      pendingSellers: z.number().int(), pendingProducts: z.number().int(), pendingPayments: z.number().int(),
      pendingWithdrawals: z.number().int(), pendingWithdrawalsAmount: z.number().int(), pendingRefunds: z.number().int(),
      openDisputes: z.number().int(), openTickets: z.number().int(), unconfirmedDeliveries: z.number().int(),
    }),
    topCategories: named,
    topSellers: named,
    daily: z.array(z.object({ day: z.string(), gmv: z.number().int(), orders: z.number().int() })),
  }),
  handler: async ({ actor, query }) => {
    const range = query.range ?? '30d';
    const d = await adminDashboard(actor!, rangeFromPreset(range));
    return {
      range,
      realMoney: await realMoneyEnabled(),
      kpis: { gmv: d.gmv, revenue: d.revenue, ordersTotal: d.ordersTotal, ordersPaid: d.ordersPaid, aov: d.aov, deals: d.deals, dealsValue: d.dealsValue, activeBuyers: d.activeBuyers, activeSellers: d.activeSellers, returnRate: d.returnRate, disputeRate: d.disputeRate },
      queues: { pendingSellers: d.pendingSellers, pendingProducts: d.pendingProducts, pendingPayments: d.pendingPayments, pendingWithdrawals: d.pendingWithdrawals, pendingWithdrawalsAmount: d.pendingWithdrawalsAmount, pendingRefunds: d.pendingRefunds, openDisputes: d.openDisputes, openTickets: d.openTickets, unconfirmedDeliveries: d.unconfirmedDeliveries },
      topCategories: d.topCategories.map(({ name, gmv }) => ({ name, gmv })),
      topSellers: d.topSellers.map(({ name, gmv }) => ({ name, gmv })),
      daily: d.daily,
    };
  },
});

/** Admin App push-token registration (PKG-PUSH-01): same service, bound to the staff session's own installation. */
export const adminRegisterPushToken = defineRoute({
  id: 'adminSaveMyPushToken',
  api: 'admin',
  method: 'POST',
  path: '/api/v1/admin/me/devices/push-token',
  summary: 'Register/refresh the push token of THIS staff installation (stores only; nothing is sent while the flag is off)',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  errors: ['validation_failed'],
  body: z.object({ token: z.string().trim().min(16).max(512) }),
  response: z.object({ registered: z.literal(true), platform: z.string() }),
  handler: async ({ actor, body }) => registerPushToken(actor!, body.token),
});

export const adminUnregisterPushToken = defineRoute({
  id: 'adminDeleteMyPushToken',
  api: 'admin',
  method: 'DELETE',
  path: '/api/v1/admin/me/devices/push-token',
  summary: "Remove THIS staff installation's push token (idempotent)",
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'write',
  idempotency: 'required',
  response: z.object({ registered: z.literal(false) }),
  handler: async ({ actor }) => unregisterPushToken(actor!),
});

export const adminPushTokenStatus = defineRoute({
  id: 'adminMyPushTokenStatus',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/me/devices/push-token',
  summary: 'Does THIS staff installation have a registered push token, and is sending enabled server-side',
  tags: ['Admin Account'],
  auth: 'admin',
  rate: 'read',
  response: z.object({ registered: z.boolean(), enabled: z.boolean() }),
  handler: async ({ actor }) => pushTokenStatus(actor!),
});


/**
 * PKG-PROMO-01: READ-ONLY promotions on the Admin App — coupon list, per-coupon usage & cost report, flash queue.
 * Coupon creation and the maker→checker approval stay on the web admin console: the Admin App API is deliberately
 * scoped to no financial mutation, and activating a platform coupon commits marketing budget.
 */
export const adminListCoupons = defineRoute({
  id: 'adminListCoupons',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/promotions/coupons',
  summary: 'All coupons (usage oversight), optional status filter — read-only',
  tags: ['Admin Operations'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.enum(COUPON_STATUSES).optional(), page: z.coerce.number().int().min(1).max(500).optional() }),
  response: z.object({ items: z.array(z.record(z.string(), z.unknown())), total: z.number().int(), page: z.number().int(), pageSize: z.number().int() }).meta({ id: 'AdminListCouponsResponse' }),
  handler: async ({ actor, query }) => {
    const r = await adminCouponList(actor!, { status: query.status, page: query.page });
    return { items: r.items.map(couponApiRow), total: r.total, page: r.page, pageSize: r.pageSize };
  },
});

export const adminGetCouponUsage = defineRoute({
  id: 'adminGetCouponUsage',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/promotions/coupons/{couponId}/usage',
  summary: 'Redemption counts and the actual discount cost of one coupon — read-only',
  tags: ['Admin Operations'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden', 'not_found'],
  params: z.object({ couponId: uuid }),
  response: z.object({
    coupon: z.record(z.string(), z.unknown()),
    applied: z.object({ count: z.number().int(), discountPiastres: piastres }),
    reserved: z.object({ count: z.number().int(), discountPiastres: piastres }),
    released: z.object({ count: z.number().int(), discountPiastres: piastres }),
    budgetCapPiastres: piastres.nullable(),
    remainingBudgetPiastres: piastres.nullable(),
  }).meta({ id: 'AdminCouponUsageResponse' }),
  handler: async ({ actor, params }) => {
    const r = await adminCouponUsage(actor!, params.couponId);
    const spent = r.applied.discountPiastres + r.reserved.discountPiastres;
    return {
      coupon: couponApiRow(r.coupon),
      applied: r.applied,
      reserved: r.reserved,
      released: r.released,
      budgetCapPiastres: r.coupon.budgetCapPiastres,
      remainingBudgetPiastres: r.coupon.budgetCapPiastres === null ? null : Math.max(0, r.coupon.budgetCapPiastres - spent),
    };
  },
});

export const adminListFlashDeals = defineRoute({
  id: 'adminListFlashDeals',
  api: 'admin',
  method: 'GET',
  path: '/api/v1/admin/promotions/flash-deals',
  summary: 'Flash deal submissions queue with product/store context — read-only',
  tags: ['Admin Operations'],
  auth: 'admin',
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.enum(FLASH_DEAL_STATUSES).optional() }),
  response: z.object({
    items: z.array(
      z.object({
        id: uuid,
        status: z.string(),
        dealPricePiastres: piastres,
        baselineMinPricePiastres: piastres,
        quantityTotal: z.number().int(),
        quantitySold: z.number().int(),
        startsAt: isoDateTime,
        endsAt: isoDateTime,
        decisionNote: z.string().nullable(),
        createdAt: isoDateTime,
        productId: uuid,
        productTitleAr: z.string(),
        productSlug: z.string(),
        storeName: z.string(),
      }).meta({ id: 'AdminFlashDealRow' }),
    ),
  }).meta({ id: 'AdminListFlashDealsResponse' }),
  handler: async ({ actor, query }) => ({
    items: (await adminFlashDealQueue(actor!, { status: query.status })).map((d) => ({ ...d, startsAt: d.startsAt.toISOString(), endsAt: d.endsAt.toISOString(), createdAt: d.createdAt.toISOString() })),
  }),
});

export const adminRoutes = [adminDashboardRoute, adminLogin, adminRefresh, adminMfaEnroll, adminMfaVerify, adminStepUp, adminLogout, adminMe, adminMySessions, adminRevokeMySession, adminRevokeMyOthers, adminRevokeUser, adminRegisterPushToken, adminUnregisterPushToken, adminPushTokenStatus, adminListCoupons, adminGetCouponUsage, adminListFlashDeals];
