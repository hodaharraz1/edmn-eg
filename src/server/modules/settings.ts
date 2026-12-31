import { and, eq, sql } from 'drizzle-orm';
import { z } from 'zod';
import { audit } from '@/server/audit/audit';
import { requirePermission, type Actor, requireStepUp } from '@/server/core/actor';
import { validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import { paymentDestinations, systemSettings } from '@/server/db/schema';
import { DEFAULT_SAFETY_RULES, safetyRulesSchema } from '@/domain/used';

/**
 * Typed business configuration. Defaults below are DEVELOPMENT/BENCHMARK values and are editable
 * by authorized admins at runtime (audited). Nothing here is a final business or legal decision.
 */
export const SETTINGS_SCHEMA = {
  'marketplace.name': z.string().min(1).default('اضمن | EDMN'),
  'marketplace.supportEmail': z.string().default(''),
  'marketplace.supportPhone': z.string().default(''),
  // ── Company / contact details (OWNER INPUT: empty until the owner supplies them — never invented).
  'marketplace.whatsapp': z.string().max(30).default(''),
  'marketplace.businessHours': z.string().max(200).default(''),
  'company.legalName': z.string().max(200).default(''),
  'company.commercialRegistration': z.string().max(60).default(''),
  'company.taxId': z.string().max(60).default(''),
  'company.address': z.string().max(300).default(''),
  'company.socialLinks': z.array(z.object({ label: z.string().max(40), href: z.string().url().startsWith('https://') })).max(8).default([]),
  /** true = new orders / deal invitations / deal payments are refused (site, accounts, support and history stay up). */
  'marketplace.maintenanceMode': z.boolean().default(false),
  /**
   * Notification circuit breaker (PKG-SEC-069). DISABLED by default: with enabled=false the outbox behaves exactly
   * as before. failureThreshold = consecutive provider send failures that open a channel; cooldownSeconds = time
   * OPEN before one probe send is allowed (HALF_OPEN); probeLeaseSeconds = how long a probe may hold the HALF_OPEN slot.
   */
  'notifications.circuitBreaker': z
    .object({
      enabled: z.boolean().default(false),
      failureThreshold: z.number().int().min(2).max(50).default(5),
      cooldownSeconds: z.number().int().min(30).max(3600).default(300),
      probeLeaseSeconds: z.number().int().min(30).max(600).default(60),
    })
    .default({ enabled: false, failureThreshold: 5, cooldownSeconds: 300, probeLeaseSeconds: 60 }),
  /** Hours a customer has to pay (or submit proof) before an unpaid order expires and stock is released. */
  /**
   * REAL MONEY switch. Off by default: payment destinations and seller withdrawals are TEST only and
   * clearly labelled as such. Can never be enabled on a staging deployment (EDMN_ENVIRONMENT=staging).
   */
  'payments.realMoneyEnabled': z.boolean().default(false),
  'payments.paymentWindowHours': z.number().int().min(1).max(168).default(48),
  /** Max total of receipts one customer may upload in one Cairo day (piasters; 250,000 EGP). SENSITIVE: changing it needs step-up. */
  'payments.dailyReceiptLimit': z.number().int().min(0).default(25_000_000),
  /**
   * PKG-WALLET-01: customer wallet top-up (deposit by InstaPay / bank transfer with receipt, credited by two staff).
   * OFF by default: a prepaid balance is stored value and stays closed until counsel confirms. SENSITIVE (step-up).
   * Daily cap is shared with receipts: it reuses payments.dailyReceiptLimit.
   */
  'wallet.topUpEnabled': z.boolean().default(false),
  /** PKG-ENGAGE-01: show «قسّطها على X شهر» (UI + mock provider only; no real provider exists). OFF in every environment. SENSITIVE. */
  'payments.installmentsEnabled': z.boolean().default(false),
  /** Cash on delivery (market orders only, never protected deals). OFF by default. SENSITIVE. */
  'orders.codEnabled': z.boolean().default(false),
  /** Max order value payable cash on delivery (piasters; 5,000 EGP). SENSITIVE. */
  'orders.codMaxAmount': z.number().int().min(0).default(500_000),
  /** Optional COD fee charged to the customer on collection (piasters; starts at zero). SENSITIVE. */
  'orders.codFee': z.number().int().min(0).default(0),
  'withdrawals.minimumAmount': z.number().int().min(0).default(10000), // 100 EGP in piasters
  'withdrawals.slaBusinessHours': z.number().int().min(1).max(240).default(48),
  /** Withdrawals at/above this amount require approver ≠ payer (maker/checker). */
  'withdrawals.dualControlThreshold': z.number().int().min(0).default(5_000_000), // 50,000 EGP
  /** Ledger adjustments at/above this absolute amount require a second approver (all adjustments do by default). */
  'ledger.adjustmentDualControlThreshold': z.number().int().min(0).default(0),
  'settlement.mode': z.enum(['ON_REQUEST', 'SCHEDULED', 'HYBRID']).default('HYBRID'),
  'settlement.daysOfMonth': z.array(z.number().int().min(1).max(28)).default([1, 15]),
  'settlement.minimumAmount': z.number().int().min(0).default(10000),
  'payout.changeRequiresReview': z.boolean().default(true),
  'payout.changeHoldHours': z.number().int().min(0).max(720).default(24),
  'sellers.requireEmailVerification': z.boolean().default(false),
  'sellers.businessRequiredDocuments': z
    .array(z.enum(['COMMERCIAL_REGISTRATION', 'TAX_CARD', 'AUTHORIZATION_LETTER']))
    .default(['COMMERCIAL_REGISTRATION', 'TAX_CARD']),
  'products.requireModeration': z.boolean().default(true),
  'products.minImages': z.number().int().min(1).max(10).default(1),
  'products.minActualImagesForUsed': z.number().int().min(1).max(10).default(2),
  /** Statutory return window shown to customers — SUBJECT TO LEGAL REVIEW, do not treat as legal advice. */
  /** Neutral notice shown with every return policy (legal-counsel controlled wording). */
  'returns.mandatoryRightsNotice': z.string().min(5).max(500).default('مع عدم الإخلال بأي حقوق إلزامية للمستهلك تنطبق وفق القانون.'),
  'returns.statutoryWindowDays': z.number().int().min(0).max(90).default(14),
  /** Days after shipment without buyer confirmation before the order is flagged for operations follow-up. */
  'orders.deliveryFollowUpDays': z.number().int().min(1).max(60).default(10),
  /** Days after delivery confirmation before a seller order is marked COMPLETED. */
  /** Days after delivery during which the buyer can still open a dispute on a marketplace order. */
  'disputes.windowDays': z.number().int().min(1).max(180).default(30),
  'orders.completionDays': z.number().int().min(0).max(60).default(14),
  'deals.feeBps': z.number().int().min(0).max(5000).default(0),
  'deals.feePayer': z.enum(['SELLER', 'BUYER']).default('SELLER'),
  /**
   * SAFE-DEALS (SERVICE/ADVANCE only — PRODUCT keeps its own numbers). Commission per type and who pays
   * it; the winning values are frozen on the deal at terms acceptance, so changing a setting never
   * changes a deal already under way. SENSITIVE (money).
   */
  'safeDeals.serviceCommissionBps': z.number().int().min(0).max(5000).default(0),
  'safeDeals.advanceCommissionBps': z.number().int().min(0).max(5000).default(0),
  'safeDeals.commissionPayer': z.enum(['SELLER', 'BUYER', 'SPLIT']).default('SELLER'),
  /** Buyer response window after a declared delivery (SERVICE/ADVANCE). PRODUCT stays at max(24h, inspectionDays). */
  'safeDeals.responseWindowHours': z.number().int().min(1).max(336).default(48),
  /** Grace after the agreed delivery moment before the buyer may report non-delivery from an ACTIVE deal. */
  'safeDeals.deliveryGraceHours': z.number().int().min(0).max(720).default(24),
  /** Payouts above this amount require the payee's identity to be APPROVED before the admin release (piasters; 20,000 EGP). */
  'safeDeals.kycReleaseThreshold': z.number().int().min(0).default(2_000_000),
  /** Explainable Deal Safety Score (used commerce): factor weights and level thresholds. Information only — never a release rule. */
  'used.safetyScore': safetyRulesSchema.default(DEFAULT_SAFETY_RULES),
  'deals.invitationTtlHours': z.number().int().min(1).max(720).default(168),
  /** Delivery handover OTP lifetime and wrong-code limit (a new code can be requested afterwards). */
  'deals.deliveryOtpTtlHours': z.number().int().min(1).max(336).default(72),
  'deals.deliveryOtpMaxAttempts': z.number().int().min(3).max(10).default(5),
  /**
   * Buyer ↔ seller messaging stays writable this many days after the order/deal reaches a final state
   * (completed / cancelled / refunded), then becomes read-only. A product default, NOT a legal retention
   * period: conversations themselves are never deleted (evidence), whatever this value is.
   */
  'messaging.postCloseWriteDays': z.number().int().min(0).max(365).default(30),
  /**
   * Message notification routing (UX only — never connected to money, delivery evidence or disputes).
   * Email fallback waits this long and is skipped if the recipient has read the message by then; at most one
   * message email per conversation and recipient per cooldown window; push is rate-limited per conversation.
   */
  'messaging.emailFallbackDelayMinutes': z.number().int().min(0).max(1440).default(15),
  'messaging.emailCooldownMinutes': z.number().int().min(0).max(10080).default(60),
  'messaging.pushCooldownSeconds': z.number().int().min(0).max(3600).default(60),
  /** A user seen with a visible EDMN tab within this window is "active": live badge + toast instead of push. */
  'messaging.presenceActiveSeconds': z.number().int().min(5).max(600).default(30),
  /**
   * Transparent shared EDMN fee: share (bps of the total fee F) paid by the BUYER; the seller pays F − Fb.
   * No default: null = not configured → new checkouts are blocked. Existing deployments carry over the
   * historical configuration (buyer 0%, seller 100%) recorded as NOT owner-approved (migration 0008).
   */
  'fees.buyerShareBps': z.number().int().min(0).max(10000).nullable().default(null),
  /** Set only by the owner after approving the fee configuration. Real money stays blocked while false. */
  'fees.ownerApproved': z.boolean().default(false),
  /** Set only after jurisdiction-specific legal approval of the published policies. Never automatic. */
  'legal.policiesApproved': z.boolean().default(false),
  /** Operational SLA (hours) for the seller to confirm a paid order. OPERATIONAL DEFAULT — owner approval pending. */
  'sla.sellerConfirmHours': z.number().int().min(1).max(240).default(48),
  /** Extra days after the seller's own processing promise before a shipment is flagged overdue. */
  'sla.shipGraceDays': z.number().int().min(0).max(30).default(1),
  /** Days after the shipping ETA without an authoritative delivery event before Operations is alerted. */
  'delivery.eventMissingGraceDays': z.number().int().min(0).max(60).default(3),
  // ── Financial kill switches (true = PAUSED). Server-side, audited, safe-by-default: the money gate reads them
  //    strictly (killSwitchEngaged) — a missing, malformed or unreadable switch is treated as PAUSED; the schema
  //    defaults below are display-only. They stop NEW actions only; history is never touched.
  'killswitch.paymentConfirmation': z.boolean().default(false),
  'killswitch.sellerRelease': z.boolean().default(false),
  'killswitch.refunds': z.boolean().default(false),
  'killswitch.withdrawals': z.boolean().default(false),
  'killswitch.payouts': z.boolean().default(false),
  'killswitch.dealRelease': z.boolean().default(false),
  'killswitch.adjustments': z.boolean().default(false),
  /**
   * Batch 2 EMERGENCY FINANCIAL KILL SWITCH: blocks EVERY new money movement (all of the above at once) while
   * login, support, order/deal history, disputes and investigation keep working. Engaging is immediate
   * (finance.controls + fresh 2FA + reason, audited); releasing needs a SECOND person (Maker/Checker).
   */
  'killswitch.global': z.boolean().default(false),
  'killswitch.globalReleaseRequest': z.object({ requestedBy: z.string().uuid(), requestedAt: z.string(), reason: z.string() }).nullable().default(null),
  /**
   * Batch 2 CONTROLLED PILOT. When enabled, only allow-listed users may place orders / create Protected Deals and
   * (optionally) amounts are capped. No limit is invented: a null cap means "no cap configured" — the owner sets them.
   */
  'pilot.enabled': z.boolean().default(false),
  'pilot.allowedUserIds': z.array(z.string().uuid()).max(500).default([]),
  'pilot.maxOrderAmount': z.number().int().positive().nullable().default(null),
  'pilot.maxDealAmount': z.number().int().positive().nullable().default(null),
  /**
   * Operational alert thresholds (counts). Zero-tolerance defaults for failures that are never normal; backlog
   * thresholds are null (= not alerted) until Operations sets them from observed traffic.
   */
  'ops.thresholds': z
    .object({
      deadLetters: z.number().int().min(0).nullable().default(0),
      failedJobs: z.number().int().min(0).nullable().default(0),
      staleSchedules: z.number().int().min(0).nullable().default(0),
      outboxBacklog: z.number().int().min(0).nullable().default(null),
      errorEventsPerHour: z.number().int().min(0).nullable().default(null),
      quarantinedFiles: z.number().int().min(0).nullable().default(null),
    })
    .default({ deadLetters: 0, failedJobs: 0, staleSchedules: 0, outboxBacklog: null, errorEventsPerHour: null, quarantinedFiles: null }),
  /**
   * Support SLA per priority, in hours. NO default values (none were approved): while unset, tickets carry no
   * due dates and SLA alerts stay silent. Example: {"HIGH":{"firstResponseHours":4,"resolutionHours":48}}.
   */
  'support.sla': z.record(z.string(), z.object({ firstResponseHours: z.number().positive().max(720).optional(), resolutionHours: z.number().positive().max(2160).optional() })).default({}),
  /**
   * Proactive alert timing overrides per rule code: {"RULE":{"preHours":24,"cooldownHours":12,"agingHours":48,"enabled":true}}.
   * Rules without an override use their documented operational default (see alerts/rules.ts).
   */
  'alerts.rules': z.record(z.string(), z.object({ preHours: z.number().min(0).max(720).optional(), cooldownHours: z.number().min(1).max(720).optional(), agingHours: z.number().min(0).max(2160).optional(), enabled: z.boolean().optional() })).default({}),
  /**
   * Device push notifications master switch (PKG-PUSH-01). OFF by default: while false, no push is sent to any
   * registered device (the sender short-circuits). Token registration itself stays available so apps can enroll.
   * SENSITIVE: toggling goes through the settings step-up confirmation.
   */
  'notifications.devicePushEnabled': z.boolean().default(false),
  /**
   * Device push sender driver (PKG-PUSH-02). 'log' (default): send intents are logged, nothing leaves the server.
   * 'live': real FCM/APNs sending using the ENCRYPTED credentials from the admin notifications screen; a provider
   * without valid credentials fails closed. Keys are never in code or env — server settings only.
   */
  'notifications.devicePushDriver': z.enum(['log', 'live']).default('log'),
  /** Mobile apps (Phase 1): builds below these versions are told to update (GET /api/v1/app/config). */
  'mobile.minVersion.customer': z.string().regex(/^\d+\.\d+\.\d+$/).default('1.0.0'),
  'mobile.minVersion.admin': z.string().regex(/^\d+\.\d+\.\d+$/).default('1.0.0'),
  /**
   * SEC-194 (L3): escalating login delay. After this many CONSECUTIVE wrong passwords on one account, the account waits
   * 30s, 60s, 120s ... (doubling) before the next attempt is even checked. Replaces the old 8-failure / 15-minute hard lock.
   */
  'auth.loginDelayAfterFailures': z.number().int().min(3).max(20).default(5),
  /** SEC-194 (L3): ceiling of the escalating login delay, in seconds (default 15 minutes). */
  'auth.loginDelayMaxSeconds': z.number().int().min(30).max(3600).default(900),
  /**
   * SEC-194 (L3): CAPTCHA on login. 'off' (default); 'after_failures' = required after N attempts on the same
   * identifier within 15 minutes (same N as the delay); 'always' = every login. Needs CAPTCHA_PROVIDER / CAPTCHA_SECRET
   * in the environment (turning it on without them is refused). SENSITIVE.
   */
  'auth.captchaMode': z.enum(['off', 'after_failures', 'always']).default('off'),
  /**
   * PKG-FOLLOWUP-02: the PUBLIC site key of the CAPTCHA provider (the one chosen by CAPTCHA_PROVIDER). It is shown to every
   * visitor on the login page and in the mobile CAPTCHA page by design, so it is not a secret; the secret stays in
   * CAPTCHA_SECRET. Required before 'auth.captchaMode' can leave 'off'. SENSITIVE (a wrong key locks everyone out).
   */
  'auth.captchaSiteKey': z.string().max(200).regex(/^[A-Za-z0-9_-]*$/).default(''),
  'uploads.maxImageMb': z.number().min(1).max(25).default(8),
  'uploads.maxDocumentMb': z.number().min(1).max(25).default(10),
} as const;

/**
 * SAFE-DEALS settings the Admin App reads and changes, with the bounds the schema enforces. The bounds are published
 * here so the screen shows exactly what `updateSetting` accepts: a value outside them is refused by the schema, not by
 * the client. Every key here is SENSITIVE (money), so a change also needs step-up and a written reason.
 */
export const SAFE_DEALS_SETTING_KEYS = [
  'safeDeals.serviceCommissionBps',
  'safeDeals.advanceCommissionBps',
  'safeDeals.commissionPayer',
  'safeDeals.responseWindowHours',
  'safeDeals.deliveryGraceHours',
  'safeDeals.kycReleaseThreshold',
] as const;
export type SafeDealsSettingKey = (typeof SAFE_DEALS_SETTING_KEYS)[number];

export interface SafeDealsSettingMeta {
  kind: 'int' | 'enum';
  min: number | null;
  max: number | null;
  /** The accepted values of an enum setting; empty for an integer. */
  options: readonly string[];
}

export const SAFE_DEALS_SETTING_META: Record<SafeDealsSettingKey, SafeDealsSettingMeta> = {
  'safeDeals.serviceCommissionBps': { kind: 'int', min: 0, max: 5000, options: [] },
  'safeDeals.advanceCommissionBps': { kind: 'int', min: 0, max: 5000, options: [] },
  'safeDeals.commissionPayer': { kind: 'enum', min: null, max: null, options: ['SELLER', 'BUYER', 'SPLIT'] },
  'safeDeals.responseWindowHours': { kind: 'int', min: 1, max: 336, options: [] },
  'safeDeals.deliveryGraceHours': { kind: 'int', min: 0, max: 720, options: [] },
  'safeDeals.kycReleaseThreshold': { kind: 'int', min: 0, max: null, options: [] },
};

export type SettingKey = keyof typeof SETTINGS_SCHEMA;
export type SettingValue<K extends SettingKey> = z.infer<(typeof SETTINGS_SCHEMA)[K]>;

export const SENSITIVE_SETTINGS: readonly SettingKey[] = [
  'payments.realMoneyEnabled',
  'payments.dailyReceiptLimit',
  'wallet.topUpEnabled',
  'payments.installmentsEnabled',
  'orders.codEnabled',
  'orders.codMaxAmount',
  'orders.codFee',
  'pilot.enabled',
  'pilot.allowedUserIds',
  'pilot.maxOrderAmount',
  'pilot.maxDealAmount',
  'ops.thresholds',
  'withdrawals.dualControlThreshold',
  'ledger.adjustmentDualControlThreshold',
  'withdrawals.minimumAmount',
  'payout.changeRequiresReview',
  'payout.changeHoldHours',
  'deals.feeBps',
  'deals.feePayer',
  'safeDeals.serviceCommissionBps',
  'safeDeals.advanceCommissionBps',
  'safeDeals.commissionPayer',
  'safeDeals.responseWindowHours',
  'safeDeals.deliveryGraceHours',
  'safeDeals.kycReleaseThreshold',
  'notifications.devicePushDriver',
  'settlement.mode',
  'settlement.daysOfMonth',
  'settlement.minimumAmount',
  'withdrawals.slaBusinessHours',
  'fees.buyerShareBps',
  'fees.ownerApproved',
  'legal.policiesApproved',
  'used.safetyScore',
  'notifications.circuitBreaker',
  'notifications.devicePushEnabled',
  'auth.captchaMode',
  'auth.captchaSiteKey',
  'auth.loginDelayAfterFailures',
  'auth.loginDelayMaxSeconds',
];

/** Owner policy: with real money, EVERY payout needs a second person (threshold 0 EGP). */
export const REAL_MONEY_DUAL_CONTROL_THRESHOLD = 0;

/** Keys that can never be changed through the generic settings screen (dedicated, separately-authorized flows). */
export const RESTRICTED_SETTINGS: readonly SettingKey[] = [
  'killswitch.paymentConfirmation',
  'killswitch.sellerRelease',
  'killswitch.refunds',
  'killswitch.withdrawals',
  'killswitch.payouts',
  'killswitch.dealRelease',
  'killswitch.adjustments',
  'killswitch.global',
  'killswitch.globalReleaseRequest',
  'fees.ownerApproved',
  'legal.policiesApproved',
];

export function settingDefault<K extends SettingKey>(key: K): SettingValue<K> {
  return SETTINGS_SCHEMA[key].parse(undefined) as SettingValue<K>;
}

export async function getSetting<K extends SettingKey>(key: K, conn: DbOrTx = db): Promise<SettingValue<K>> {
  const [row] = await conn.select().from(systemSettings).where(eq(systemSettings.key, key));
  if (!row) return settingDefault(key);
  const parsed = SETTINGS_SCHEMA[key].safeParse(row.value);
  return (parsed.success ? parsed.data : settingDefault(key)) as SettingValue<K>;
}

export async function getAllSettings(conn: DbOrTx = db): Promise<{ [K in SettingKey]: SettingValue<K> }> {
  const rows = await conn.select().from(systemSettings);
  const map = new Map(rows.map((r) => [r.key, r.value]));
  const out: Record<string, unknown> = {};
  for (const key of Object.keys(SETTINGS_SCHEMA) as SettingKey[]) {
    const parsed = SETTINGS_SCHEMA[key].safeParse(map.get(key));
    out[key] = parsed.success ? parsed.data : settingDefault(key);
  }
  return out as { [K in SettingKey]: SettingValue<K> };
}

/** Admin settings screen read: every setting including sensitive ones, behind settings.manage. */
export async function adminSettingsView(actor: Actor) {
  requirePermission(actor, 'settings.manage');
  return getAllSettings();
}

export async function updateSetting(actor: Actor, key: SettingKey, value: unknown, reason: string): Promise<void> {
  requirePermission(actor, 'settings.manage');
  if (SENSITIVE_SETTINGS.includes(key)) requireStepUp(actor);
  const schema = SETTINGS_SCHEMA[key];
  if (!schema) throw validation('إعداد غير معروف');
  if (RESTRICTED_SETTINGS.includes(key)) throw validation('هذا الإعداد يتغير من شاشته المخصصة فقط');
  const parsed = schema.safeParse(value);
  if (!parsed.success) throw validation('قيمة غير صالحة لهذا الإعداد');
  if (!reason || reason.trim().length < 3) throw validation('يجب ذكر سبب التعديل');
  if (key === 'auth.captchaMode' && parsed.data !== 'off') {
    const { captchaConfig } = await import('@/server/auth/login-throttle');
    if (!captchaConfig()) throw validation('اضبط CAPTCHA_PROVIDER و CAPTCHA_SECRET في بيئة التشغيل قبل تفعيل CAPTCHA، وإلا الدخول هيتقفل على الكل.');
    // The widget cannot render without the public key: the login pages and the apps would ask for a CAPTCHA nobody can solve.
    if (!(await getSetting('auth.captchaSiteKey'))) throw validation('اضبط المفتاح العام للـCAPTCHA (auth.captchaSiteKey) قبل التفعيل، وإلا الدخول هيتقفل على الكل.');
  }
  if (key === 'auth.captchaSiteKey' && parsed.data === '' && (await getSetting('auth.captchaMode')) !== 'off') {
    throw validation('اقفل وضع الـCAPTCHA الأول (auth.captchaMode = off) قبل مسح المفتاح العام.');
  }
  if (key === 'payments.realMoneyEnabled' && parsed.data === true) {
    if (process.env.EDMN_ENVIRONMENT === 'staging') throw validation('لا يمكن تفعيل الأموال الحقيقية على بيئة تجريبية (Staging).');
    // Fail closed: every mandatory go-live control must pass (and the owner must still decide).
    const { goLiveGate } = await import('@/server/modules/finance/controls');
    const gate = await goLiveGate();
    if (!gate.pass) throw validation(`لا يمكن تفعيل الأموال الحقيقية: ${gate.blockers.map((b) => b.label).join('، ')}`);
    const [real] = await db.select({ id: paymentDestinations.id }).from(paymentDestinations).where(and(eq(paymentDestinations.isEnabled, true), eq(paymentDestinations.isTest, false))).limit(1);
    if (!real) throw validation('أضف أولاً وجهة دفع حقيقية مفعّلة (غير تجريبية) من «طرق وحسابات الدفع».');
    // Test money must never become real: go-live requires a clean financial state (no test payment,
    // withdrawal, refund or deal still open, and no balance left in any seller or deal account).
    const r = await db.execute<{ open_payments: string; open_withdrawals: string; open_refunds: string; open_deal_payouts: string; balances: string }>(sql`select
      (select count(*) from payments where is_test and status in ('AWAITING_PAYMENT','PAYMENT_SUBMITTED','UNDER_REVIEW'))::text open_payments,
      (select count(*) from withdrawal_requests where status in ('REQUESTED','UNDER_REVIEW','APPROVED','PROCESSING','TRANSFER_UNCERTAIN'))::text open_withdrawals,
      (select count(*) from refunds where status = 'PENDING')::text open_refunds,
      (select count(*) from deal_payouts where status = 'PENDING')::text open_deal_payouts,
      (select count(*) from ledger_accounts where balance <> 0 and (seller_id is not null or code = 'DEAL_FUNDS_HELD'))::text balances`);
    const c = r.rows[0];
    const blockers = Object.entries(c).filter(([, v]) => Number(v) > 0).map(([k, v]) => `${k}=${v}`);
    if (blockers.length) throw validation(`لا يمكن التفعيل وما زالت توجد أموال/عمليات تجريبية مفتوحة (${blockers.join('، ')}). يجب إقفالها أولاً أو البدء بقاعدة بيانات إنتاج جديدة.`);
  }
  await db.transaction(async (tx) => {
    const old = await getSetting(key, tx);
    // C6: weakening maker/checker re-closes the real-money gate in the same transaction (re-enabling it
    // re-runs the full go-live gate, which requires the approved production threshold).
    if (key === 'withdrawals.dualControlThreshold' && parsed.data !== REAL_MONEY_DUAL_CONTROL_THRESHOLD && (await getSetting('payments.realMoneyEnabled', tx))) {
      await tx.update(systemSettings).set({ value: false, updatedBy: actor.userId, updatedAt: new Date() }).where(eq(systemSettings.key, 'payments.realMoneyEnabled'));
      await audit(tx, actor, { action: 'settings.real_money_gate_reclosed', entityType: 'system_setting', entityId: 'payments.realMoneyEnabled', oldValues: { value: true }, newValues: { value: false, cause: key, threshold: parsed.data }, reason });
    }
    await tx
      .insert(systemSettings)
      .values({ key, value: parsed.data as object, updatedBy: actor.userId })
      .onConflictDoUpdate({ target: systemSettings.key, set: { value: parsed.data as object, updatedBy: actor.userId, updatedAt: new Date() } });
    await audit(tx, actor, {
      action: 'settings.update',
      entityType: 'system_setting',
      entityId: key,
      oldValues: { value: old },
      newValues: { value: parsed.data },
      reason,
    });
  });
}

/**
 * Maker/checker threshold actually enforced (C6). With real money enabled it is ALWAYS 0 (every payout needs
 * a second person), whatever the stored setting says: configuration drift can never weaken dual control.
 */
export async function effectiveDualControlThreshold(_conn: DbOrTx = db): Promise<number> {
  // Owner rule (Batch 1.5): every actual financial movement is two-person — the effective threshold is 0 EGP
  // in every environment; the stored setting can never weaken it.
  return REAL_MONEY_DUAL_CONTROL_THRESHOLD;
}

/** True only when an authorized admin has explicitly enabled real money on a non-staging deployment. */
export async function realMoneyEnabled(conn: DbOrTx = db): Promise<boolean> {
  if (process.env.EDMN_ENVIRONMENT === 'staging') return false;
  if (!(await getSetting('payments.realMoneyEnabled', conn))) return false;
  // Fail closed on configuration drift (C6): the go-live conditions that live in settings must still hold.
  return (await getSetting('withdrawals.dualControlThreshold', conn)) === REAL_MONEY_DUAL_CONTROL_THRESHOLD && (await getSetting('fees.ownerApproved', conn)) === true;
}
