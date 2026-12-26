import { sql } from 'drizzle-orm';
import { audit } from '@/server/audit/audit';
import { requirePermission, requireStepUp, type Actor } from '@/server/core/actor';
import { DomainError, conflict, validation } from '@/server/core/errors';
import { applyBps } from '@/server/core/money';
import { db, type DbOrTx } from '@/server/db/client';
import { financialCloses, systemSettings } from '@/server/db/schema';
import { getSetting, REAL_MONEY_DUAL_CONTROL_THRESHOLD, type SettingKey } from '@/server/modules/settings';
import { reconcile } from './ledger';

/* ═══════════════ Kill switches ═══════════════ */

export const KILL_SWITCHES = {
  'killswitch.global': 'إيقاف طوارئ: كل الحركات المالية الجديدة',
  'killswitch.paymentConfirmation': 'تأكيد المدفوعات اليدوية',
  'killswitch.sellerRelease': 'إتاحة مستحقات البائعين (Seller release)',
  'killswitch.refunds': 'اعتماد الاستردادات',
  'killswitch.withdrawals': 'اعتماد وحجز طلبات السحب',
  'killswitch.payouts': 'تسجيل صرف السحب والاستردادات ومستحقات الصفقات',
  'killswitch.dealRelease': 'تسوية وإتاحة مستحقات الصفقات المحمية',
  'killswitch.adjustments': 'التسويات المالية اليدوية',
} as const satisfies Partial<Record<SettingKey, string>>;
export type KillSwitch = keyof typeof KILL_SWITCHES;

/**
 * Batch 2 MONEY GATE, evaluated before every new money movement (each path already calls assertNotPaused):
 *   1. the environment fingerprint (database / storage / key of the right kind) — fail closed on a violation
 *   2. the emergency global kill switch
 *   3. the latest read-only ledger health snapshot is not CRITICAL
 * Login, support, history, disputes and investigation never pass through here, so they keep working.
 */
export async function assertFinancialSafety(conn: DbOrTx): Promise<void> {
  const { ensureFingerprint } = await import('@/server/db/fingerprint');
  // On the caller's connection, not a fresh one from the pool. The money paths call this inside their transaction,
  // after taking row locks; when the cached fingerprint needed a refresh, the pool call waited for a free connection
  // while every other connection waited on this transaction's lock, and the callers failed with a lock timeout
  // (tests/integration/money-races.test.ts: 10 confirmations of one payment on a pool of 10).
  const fp = await ensureFingerprint(conn);
  if (fp.status === 'VIOLATION' || (fp.status === 'UNVERIFIED' && fp.runtime === 'PRODUCTION')) {
    throw new DomainError('INVALID_STATE', 'الحركات المالية موقوفة: إعدادات البيئة (قاعدة البيانات/التخزين/مفاتيح التشفير) غير متطابقة. مفيش أي حركة اتعملت.');
  }
  if (await killSwitchEngaged(conn, 'killswitch.global')) throw new DomainError('INVALID_STATE', 'كل الحركات المالية الجديدة موقوفة مؤقتًا (إيقاف طوارئ من الإدارة). مفيش أي حركة اتعملت — الدخول والدعم والسجل والنزاعات شغالين عادي.');
  const { assertLedgerHealthy } = await import('./ledger-health');
  await assertLedgerHealthy(conn);
}

/**
 * Strict kill-switch read. Only an explicit stored JSON `false` means "running": a missing row, any other value
 * (malformed, string, null…) or a read failure means PAUSED. Safety configuration never falls back to a lenient
 * default (migration 0020 stores the explicit running state for every switch).
 */
export async function killSwitchEngaged(conn: DbOrTx, key: KillSwitch): Promise<boolean> {
  try {
    // Decided in SQL on the stored JSON itself: the driver's jsonb mapping would turn a JSON string "false" into false.
    const r = await conn.execute<{ running: unknown }>(sql`select (jsonb_typeof(value) = 'boolean' and value = 'false'::jsonb) running from system_settings where key = ${key}`);
    return r.rows[0]?.running !== true;
  } catch {
    return true;
  }
}

/** Throws when a financial kill switch is engaged. Fails CLOSED: a missing/unreadable/ambiguous switch counts as paused. */
export async function assertNotPaused(conn: DbOrTx, key: KillSwitch): Promise<void> {
  await assertFinancialSafety(conn);
  if (await killSwitchEngaged(conn, key)) {
    throw new DomainError('INVALID_STATE', `«${KILL_SWITCHES[key]}» موقوف مؤقتًا من الإدارة. مفيش أي حركة مالية اتعملت — حاول تاني بعد إعادة التشغيل.`);
  }
}

export async function killSwitchStates(conn: DbOrTx = db) {
  const out: { key: KillSwitch; label: string; paused: boolean }[] = [];
  for (const key of Object.keys(KILL_SWITCHES) as KillSwitch[]) {
    out.push({ key, label: KILL_SWITCHES[key], paused: await killSwitchEngaged(conn, key) });
  }
  return out;
}

/**
 * Engage / release a kill switch. Stops NEW sensitive actions only; never touches history.
 * The emergency global switch engages at once, but its release is two-person: the first call records a release
 * request, a DIFFERENT authorized person (fresh 2FA) completes it. Returns what happened.
 */
export async function setKillSwitch(actor: Actor, key: KillSwitch, paused: boolean, reason: string): Promise<'ENGAGED' | 'RELEASED' | 'RELEASE_REQUESTED'> {
  requirePermission(actor, 'finance.controls');
  requireStepUp(actor);
  if (!(key in KILL_SWITCHES)) throw validation('مفتاح غير معروف');
  if (!reason || reason.trim().length < 3) throw validation('يجب ذكر السبب');
  if (key === 'killswitch.global') return setGlobalKillSwitch(actor, paused, reason.trim());
  await db.transaction(async (tx) => {
    const old = await killSwitchEngaged(tx, key);
    await tx
      .insert(systemSettings)
      .values({ key, value: paused as unknown as object, updatedBy: actor.userId })
      .onConflictDoUpdate({ target: systemSettings.key, set: { value: paused as unknown as object, updatedBy: actor.userId, updatedAt: new Date() } });
    await audit(tx, actor, { action: paused ? 'killswitch.engaged' : 'killswitch.released', entityType: 'kill_switch', entityId: key, oldValues: { paused: old }, newValues: { paused }, reason });
  });
  return paused ? 'ENGAGED' : 'RELEASED';
}

async function writeSetting(tx: DbOrTx, actor: Actor, key: SettingKey, value: unknown) {
  // A JSON null (e.g. "no pending release request") must be stored as jsonb 'null', not SQL NULL.
  const v = (value === null ? sql`'null'::jsonb` : value) as object;
  await tx
    .insert(systemSettings)
    .values({ key, value: v, updatedBy: actor.userId })
    .onConflictDoUpdate({ target: systemSettings.key, set: { value: v, updatedBy: actor.userId, updatedAt: new Date() } });
}

async function setGlobalKillSwitch(actor: Actor, paused: boolean, reason: string): Promise<'ENGAGED' | 'RELEASED' | 'RELEASE_REQUESTED'> {
  return db.transaction(async (tx) => {
    await tx.execute(sql`select pg_advisory_xact_lock(hashtext('killswitch.global'))`);
    const engaged = await killSwitchEngaged(tx, 'killswitch.global');
    const request = await getSetting('killswitch.globalReleaseRequest', tx);
    if (paused) {
      await writeSetting(tx, actor, 'killswitch.global', true);
      await writeSetting(tx, actor, 'killswitch.globalReleaseRequest', null); // a new emergency cancels a pending release
      await audit(tx, actor, { action: 'killswitch.global_engaged', entityType: 'kill_switch', entityId: 'killswitch.global', oldValues: { paused: engaged }, newValues: { paused: true }, reason });
      return 'ENGAGED';
    }
    if (!engaged) throw conflict('إيقاف الطوارئ مش مفعّل أصلًا');
    if (!request) {
      await writeSetting(tx, actor, 'killswitch.globalReleaseRequest', { requestedBy: actor.userId!, requestedAt: new Date().toISOString(), reason });
      await audit(tx, actor, { action: 'killswitch.global_release_requested', entityType: 'kill_switch', entityId: 'killswitch.global', newValues: { pendingSecondApproval: true }, reason });
      return 'RELEASE_REQUESTED';
    }
    if (request.requestedBy === actor.userId) throw new DomainError('FORBIDDEN', 'رفع إيقاف الطوارئ محتاج موافقة شخص تاني غير اللي طلب الرفع (Maker/Checker).');
    await writeSetting(tx, actor, 'killswitch.global', false);
    await writeSetting(tx, actor, 'killswitch.globalReleaseRequest', null);
    await audit(tx, actor, { action: 'killswitch.global_released', entityType: 'kill_switch', entityId: 'killswitch.global', oldValues: { paused: true, requestedBy: request.requestedBy, requestReason: request.reason }, newValues: { paused: false, approvedBy: actor.userId }, reason });
    return 'RELEASED';
  });
}

/* ═══════════════ Transparent shared fee ═══════════════ */

export interface FeeConfig {
  buyerShareBps: number;
  ownerApproved: boolean;
}

/** Current fee split. Missing/invalid configuration blocks new financial checkout (never guessed). */
export async function requireFeeConfig(conn: DbOrTx = db): Promise<FeeConfig> {
  const buyerShareBps = await getSetting('fees.buyerShareBps', conn);
  if (buyerShareBps === null || !Number.isInteger(buyerShareBps) || buyerShareBps < 0 || buyerShareBps > 10000) {
    throw new DomainError('INVALID_STATE', 'الشراء متوقف مؤقتًا: إعدادات رسوم الخدمة لسه ما اتحددتش من الإدارة.');
  }
  return { buyerShareBps, ownerApproved: await getSetting('fees.ownerApproved', conn) };
}

/**
 * Split the total fee F of one item between buyer and seller in minor units:
 * Fb = round_half_up(F × buyerShareBps / 10000), Fs = F − Fb. So Fb + Fs = F exactly, always.
 */
export function splitFee(total: number, buyerShareBps: number): { buyer: number; seller: number } {
  const buyer = applyBps(total, buyerShareBps);
  return { buyer, seller: total - buyer };
}
export const FEE_ROUNDING_RULE = 'PER_ITEM_BUYER_SHARE_HALF_UP_SELLER_REMAINDER';

/* ═══════════════ Financial invariants (never repaired automatically) ═══════════════ */

export interface InvariantResult {
  code: string;
  label: string;
  count: number;
  sample: unknown[];
}

async function rows<T>(conn: DbOrTx, q: ReturnType<typeof sql>): Promise<T[]> {
  return (await conn.execute(q)).rows as T[];
}

/** Every check returns the offending rows (drill-down to the source business event). Expected: 0 each. */
export async function financialInvariants(conn: DbOrTx = db): Promise<{ ok: boolean; totals: { debits: number; credits: number; difference: number }; checks: InvariantResult[] }> {
  const rec = await reconcile(conn);
  const checks: InvariantResult[] = [];
  const add = (code: string, label: string, sample: unknown[]) => checks.push({ code, label, count: sample.length, sample: sample.slice(0, 20) });

  add('TRIAL_BALANCE', 'مجموع المدين ≠ مجموع الدائن', rec.trialBalanceOk ? [] : [{ debits: rec.totalDebits, credits: rec.totalCredits }]);
  add('PROJECTION_DRIFT', 'رصيد حساب مخزَّن لا يطابق القيود', rec.mismatches);
  add(
    'UNBALANCED_ENTRY',
    'قيد غير متوازن',
    await rows(conn, sql`select e.id, e.entry_type, e.source_type, e.source_id, sum(l.debit) dr, sum(l.credit) cr from journal_entries e join journal_lines l on l.entry_id = e.id group by e.id having sum(l.debit) <> sum(l.credit) or count(*) < 2`),
  );
  add(
    'DUPLICATE_BUSINESS_EVENT',
    'حدث مالي مسجل أكثر من مرة',
    await rows(
      conn,
      sql`select entry_type, source_id, count(*) n from journal_entries
        where entry_type in ('ORDER_PAYMENT','SELLER_RELEASE','DEAL_PAYMENT','DEAL_SETTLEMENT','DEAL_REFUND','WITHDRAWAL_RESERVE','WITHDRAWAL_PAID','WITHDRAWAL_REVERSAL','WITHDRAWAL_RETURNED','DEAL_PAYOUT_PAID','REFUND_REVERSAL','WALLET_TOPUP_CREDIT','WALLET_SPEND')
        group by entry_type, source_id having count(*) > 1`,
    ),
  );
  add(
    'ORPHAN_JOURNAL',
    'قيد مرتبط بمصدر غير موجود',
    await rows(
      conn,
      sql`select e.id, e.entry_type, e.source_type, e.source_id from journal_entries e where
        (e.source_type = 'seller_order' and not exists (select 1 from seller_orders s where s.id::text = e.source_id))
        or (e.source_type = 'withdrawal' and not exists (select 1 from withdrawal_requests w where w.id::text = e.source_id))
        or (e.source_type = 'refund' and not exists (select 1 from refunds r where r.id::text = e.source_id))
        or (e.source_type = 'external_deal' and not exists (select 1 from external_deals d where d.id::text = e.source_id))
        or (e.source_type = 'ledger_adjustment' and not exists (select 1 from ledger_adjustments a where a.id::text = e.source_id))
        or (e.source_type = 'wallet_topup' and not exists (select 1 from wallet_topups w where w.id::text = e.source_id))`,
    ),
  );
  add(
    'MISSING_PAYMENT_JOURNAL',
    'دفعة مؤكدة بدون قيد دفع',
    await rows(
      conn,
      // Prepaid: one ORDER_PAYMENT entry per paid seller order. Cash on delivery (COD-01): one COD_REMITTANCE entry
      // on the payment itself, posted when staff record the courier's remittance (seller orders are PAID at placement).
      sql`select p.id payment_id, so.id seller_order_id from payments p join seller_orders so on so.order_id = p.order_id
        where p.status = 'CONFIRMED' and p.method <> 'COD' and so.paid_at is not null
          and not exists (select 1 from journal_entries e where e.entry_type in ('ORDER_PAYMENT','WALLET_SPEND') and e.source_id = so.id::text)
        union all
        select p.id payment_id, null seller_order_id from payments p
        where p.status = 'CONFIRMED' and p.method = 'COD'
          and not exists (select 1 from journal_entries e where e.entry_type = 'COD_REMITTANCE' and e.source_id = p.id::text)`,
    ),
  );
  add(
    'MISSING_WITHDRAWAL_JOURNAL',
    'سحب محجوز/مصروف بدون قيده',
    await rows(
      conn,
      sql`select w.id, w.status from withdrawal_requests w where
        (w.reserved_at is not null and not exists (select 1 from journal_entries e where e.entry_type = 'WITHDRAWAL_RESERVE' and e.source_id = w.id::text))
        or (w.status in ('PAID','RETURNED') and not exists (select 1 from journal_entries e where e.entry_type = 'WITHDRAWAL_PAID' and e.source_id = w.id::text))
        or (w.status = 'RETURNED' and not exists (select 1 from journal_entries e where e.entry_type = 'WITHDRAWAL_RETURNED' and e.source_id = w.id::text))
        or (w.status in ('REJECTED','FAILED_BEFORE_TRANSFER') and w.reserved_at is not null and not exists (select 1 from journal_entries e where e.entry_type = 'WITHDRAWAL_REVERSAL' and e.source_id = w.id::text))`,
    ),
  );
  add(
    'MISSING_REFUND_JOURNAL',
    'استرداد معتمد/مصروف بدون قيده',
    await rows(
      conn,
      sql`select r.id, r.status from refunds r where
        (r.approval_id is not null and r.deal_id is null and not exists (select 1 from journal_entries e where e.idempotency_key = 'refund:' || r.id))
        or (r.approval_id is not null and r.deal_id is not null and not exists (select 1 from journal_entries e where e.source_id = r.deal_id::text and e.entry_type in ('DEAL_REFUND','DEAL_SETTLEMENT')))
        or (r.status in ('COMPLETED','PAID') and coalesce(r.destination_snapshot->>'method','') <> 'WALLET' and not exists (select 1 from journal_entries e where e.entry_type = 'REFUND_PAID' and e.source_id = r.id::text))`,
    ),
  );
  add(
    'UNAPPROVED_JOURNAL',
    'قيد بعد التحصين بدون موافقة إدارة',
    await rows(
      conn,
      sql`select e.id, e.entry_type from journal_entries e where e.approval_id is null
        and e.entry_type <> 'WALLET_SPEND'
        and e.created_at > coalesce((select min(created_at) from financial_approvals), 'infinity'::timestamptz)`,
    ),
  );
  // PKG-WALLET-01: the platform liability account equals the sum of the per-user sub-ledger, and no wallet is negative.
  add(
    'WALLET_LEDGER_DRIFT',
    'رصيد حساب محافظ العملاء لا يطابق مجموع قيود المحافظ',
    await rows(conn, sql`select coalesce((select balance from ledger_accounts where code = 'CUSTOMER_WALLETS' and seller_id is null), 0) account_balance, coalesce((select sum(amount) from customer_wallet_entries), 0) entries_sum
      where coalesce((select balance from ledger_accounts where code = 'CUSTOMER_WALLETS' and seller_id is null), 0) <> coalesce((select sum(amount) from customer_wallet_entries), 0)`),
  );
  add('WALLET_NEGATIVE', 'رصيد محفظة عميل سالب', await rows(conn, sql`select user_id, sum(amount) balance from customer_wallet_entries group by user_id having sum(amount) < 0`));
  add(
    'MISSING_WALLET_JOURNAL',
    'إيداع مضاف بدون قيده أو بدون قيد المحفظة',
    await rows(
      conn,
      sql`select t.id, t.status from wallet_topups t where t.status = 'CREDITED'
        and (not exists (select 1 from journal_entries e where e.entry_type = 'WALLET_TOPUP_CREDIT' and e.source_id = t.id::text)
          or not exists (select 1 from customer_wallet_entries w where w.topup_id = t.id and w.amount = t.amount))`,
    ),
  );
  add(
    'NEGATIVE_INVENTORY',
    'مخزون سالب أو محجوز أكبر من المتاح',
    await rows(conn, sql`select id, stock_on_hand, reserved from product_variants where stock_on_hand < 0 or reserved < 0 or reserved > stock_on_hand`),
  );
  add(
    'RESERVATION_DRIFT',
    'الكمية المحجوزة لا تطابق الحجوزات النشطة',
    await rows(
      conn,
      sql`select v.id, v.reserved, coalesce(r.q, 0) active from product_variants v
        left join (select variant_id, sum(quantity) q from inventory_reservations where status = 'ACTIVE' group by variant_id) r on r.variant_id = v.id
        where v.reserved <> coalesce(r.q, 0)`,
    ),
  );
  add(
    'INVALID_RESERVATION',
    'حجز نشط لطلب ملغي أو مدفوع',
    await rows(
      conn,
      // A cash-on-delivery order is PAID at placement but keeps its reservation until delivery commits it (COD-01).
      sql`select r.id, so.status from inventory_reservations r join order_items oi on oi.id = r.order_item_id join seller_orders so on so.id = oi.seller_order_id
        where r.status = 'ACTIVE' and so.status not in ('PENDING_PAYMENT','PAYMENT_UNDER_REVIEW')
          and not (so.status in ('PAID','SELLER_CONFIRMED','PROCESSING','READY_TO_SHIP','SHIPPED','AWAITING_BUYER_RESPONSE')
                   and exists (select 1 from payments cp where cp.order_id = so.order_id and cp.method = 'COD'))`,
    ),
  );
  add(
    'REFUND_OVERAGE',
    'استرداد أكبر من القابل للاسترداد',
    await rows(
      conn,
      sql`select so.id, so.gross_total, coalesce(sum(r.amount), 0) refunded from seller_orders so
        left join refunds r on r.seller_order_id = so.id and r.status not in ('REJECTED','CANCELLED')
        group by so.id having coalesce(sum(r.amount), 0) > so.gross_total or so.refunded_total > so.gross_total`,
    ),
  );
  add(
    'REFUND_QTY_OVERAGE',
    'كمية مستردة أكبر من المشتراة',
    await rows(
      conn,
      sql`select oi.id, oi.quantity, coalesce(sum(ri.quantity), 0) q from order_items oi
        left join refund_items ri on ri.order_item_id = oi.id
        left join refunds r on r.id = ri.refund_id and r.status not in ('REJECTED','CANCELLED')
        group by oi.id having coalesce(sum(case when r.id is not null then ri.quantity else 0 end), 0) > oi.quantity`,
    ),
  );
  add(
    'WITHDRAWAL_OVERAGE',
    'الرصيد المحجوز للسحب لا يطابق طلبات السحب المحجوزة',
    await rows(
      conn,
      // Allocation-aware (Batch 1.5 closure): the store's reserved balance = its MARKETPLACE allocations still
      // RESERVED + legacy reserved withdrawals (before allocations, Marketplace-only by construction).
      sql`select a.seller_id, a.balance, coalesce(w.q, 0) open_reserved from ledger_accounts a
        left join (
          select seller_id, sum(q) q from (
            select x.seller_id, x.amount q from withdrawal_allocations x where x.source_type = 'MARKETPLACE' and x.status = 'RESERVED'
            union all
            select r.seller_id, r.amount from withdrawal_requests r where r.reserved_at is not null and r.status in ('REQUESTED','UNDER_REVIEW','APPROVED','PROCESSING','TRANSFER_UNCERTAIN')
              and not exists (select 1 from withdrawal_allocations x where x.withdrawal_id = r.id)
          ) t group by seller_id
        ) w on w.seller_id = a.seller_id
        where a.code = 'SELLER_WITHDRAWAL_RESERVED' and (a.balance < 0 or a.balance <> coalesce(w.q, 0))`,
    ),
  );
  add(
    'COMPLETION_WITHOUT_RELEASE',
    'طلب مكتمل بدون إتاحة مستحقات أو أساس استلام',
    await rows(conn, sql`select id from seller_orders where status = 'COMPLETED' and (receipt_basis is null or funds_released_at is null)`),
  );
  add(
    'STRANDED_BALANCE',
    'مبالغ معلقة على طلب ملغي أو مكتمل بدون مسار تسوية (تخصيص غير محسوم)',
    await rows(
      conn,
      sql`select so.id, so.status,
            sum(case when a.code = 'SELLER_PENDING' then l.credit - l.debit else 0 end) pending,
            sum(case when a.code = 'COMMISSION_DEFERRED' then l.credit - l.debit else 0 end) deferred
          from seller_orders so
          join journal_entries e on e.source_type = 'seller_order' and e.source_id = so.id::text
          join journal_lines l on l.entry_id = e.id join ledger_accounts a on a.id = l.account_id
         where so.status in ('CANCELLED','COMPLETED')
           -- an undecided refund IS the settlement path (pending waits for its approval or rejection)
           and not exists (select 1 from refunds r where r.seller_order_id = so.id and r.status = 'REQUESTED')
         group by so.id
        having sum(case when a.code = 'SELLER_PENDING' then l.credit - l.debit else 0 end) <> 0
            or sum(case when a.code = 'COMMISSION_DEFERRED' then l.credit - l.debit else 0 end) <> 0`,
    ),
  );
  add(
    'DEAL_PAYABLE_ATTRIBUTION',
    'مستحقات بائعي الصفقات في الدفتر لا تطابق مستحقات الصفقات غير المصروفة',
    await rows(
      conn,
      sql`with due as (
            select coalesce(sum(p.amount - coalesce((select sum(a.amount - a.restored_amount) from withdrawal_allocations a
              where a.source_entity_type = 'deal_payout' and a.source_entity_id = p.id), 0)), 0) n
            from deal_payouts p where p.status = 'PENDING')
          select coalesce((select balance from ledger_accounts where code = 'DEAL_PAYOUTS_PAYABLE' and seller_id is null), 0) ledger, (select n from due) payouts
          where coalesce((select balance from ledger_accounts where code = 'DEAL_PAYOUTS_PAYABLE' and seller_id is null), 0) <> (select n from due)`,
    ),
  );
  add(
    'DEAL_RESERVED_ATTRIBUTION',
    'مستحقات الصفقات المحجوزة في الدفتر لا تطابق تخصيصات السحب المحجوزة',
    await rows(
      conn,
      sql`select coalesce((select balance from ledger_accounts where code = 'DEAL_PAYOUTS_RESERVED' and seller_id is null), 0) ledger,
            coalesce((select sum(amount) from withdrawal_allocations where source_type = 'PROTECTED_DEAL' and status = 'RESERVED'), 0) allocations
          where coalesce((select balance from ledger_accounts where code = 'DEAL_PAYOUTS_RESERVED' and seller_id is null), 0)
             <> coalesce((select sum(amount) from withdrawal_allocations where source_type = 'PROTECTED_DEAL' and status = 'RESERVED'), 0)`,
    ),
  );
  add(
    'WITHDRAWAL_ALLOCATION_SUM',
    'مجموع توزيع مصادر السحب لا يساوي مبلغ السحب',
    await rows(
      conn,
      sql`select w.id, w.amount, sum(a.amount) allocated from withdrawal_requests w join withdrawal_allocations a on a.withdrawal_id = w.id
          group by w.id, w.amount having sum(a.amount) <> w.amount`,
    ),
  );
  add(
    'WITHDRAWAL_ALLOCATION_MISSING',
    'سحب محجوز بعد نظام التوزيع بدون توزيع مصادر',
    await rows(
      conn,
      sql`select w.id from withdrawal_requests w where w.source = 'ACCOUNT' and w.reserved_at is not null
          and not exists (select 1 from withdrawal_allocations a where a.withdrawal_id = w.id)`,
    ),
  );
  const ok = checks.every((c) => c.count === 0);
  return { ok, totals: { debits: rec.totalDebits, credits: rec.totalCredits, difference: rec.totalDebits - rec.totalCredits }, checks };
}

/* ═══════════════ Control center ═══════════════ */

export async function controlBalances(conn: DbOrTx = db) {
  const r = await rows<{ code: string; total: string }>(conn, sql`select code, sum(balance)::text total from ledger_accounts group by code`);
  const by = Object.fromEntries(r.map((x) => [x.code, Number(x.total)]));
  const unreconciledPayments = await rows<{ n: string; total: string }>(
    conn,
    sql`select count(*)::text n, coalesce(sum(p.confirmed_amount), 0)::text total from payments p
      where p.status = 'CONFIRMED' and not exists (select 1 from external_transactions x where x.state = 'MATCHED' and x.matched_type = 'payment' and x.matched_id = p.id)`,
  );
  const unreconciledPayouts = await rows<{ n: string; total: string }>(
    conn,
    sql`select count(*)::text n, coalesce(sum(amount), 0)::text total from (
      select w.id, w.amount from withdrawal_requests w where w.status = 'PAID'
        and not exists (select 1 from external_transactions x where x.state = 'MATCHED' and x.matched_type = 'withdrawal' and x.matched_id = w.id)
      union all select r.id, r.amount from refunds r where r.status in ('PAID','COMPLETED')
        and not exists (select 1 from external_transactions x where x.state = 'MATCHED' and x.matched_type = 'refund' and x.matched_id = r.id)
      union all select d.id, d.amount from deal_payouts d where d.status = 'PAID'
        and not exists (select 1 from external_transactions x where x.state = 'MATCHED' and x.matched_type = 'deal_payout' and x.matched_id = d.id)) t`,
  );
  return {
    platformCash: by.PLATFORM_CASH ?? 0,
    sellerPending: by.SELLER_PENDING ?? 0,
    sellerAvailable: by.SELLER_AVAILABLE ?? 0,
    withdrawalReserved: by.SELLER_WITHDRAWAL_RESERVED ?? 0,
    refundLiability: by.CUSTOMER_REFUNDS_PAYABLE ?? 0,
    commissionDeferred: by.COMMISSION_DEFERRED ?? 0,
    commissionRevenue: by.COMMISSION_REVENUE ?? 0,
    dealFundsHeld: by.DEAL_FUNDS_HELD ?? 0,
    dealPayoutsPayable: by.DEAL_PAYOUTS_PAYABLE ?? 0,
    dealFeeRevenue: by.DEAL_FEE_REVENUE ?? 0,
    adjustmentsExpense: by.ADJUSTMENTS_EXPENSE ?? 0,
    unreconciledPayments: { count: Number(unreconciledPayments[0].n), total: Number(unreconciledPayments[0].total) },
    unreconciledPayouts: { count: Number(unreconciledPayouts[0].n), total: Number(unreconciledPayouts[0].total) },
  };
}

/** Cairo business-day boundaries in UTC. */
export function cairoDayBounds(isoDate: string): { start: Date; end: Date } {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(isoDate)) throw validation('تاريخ غير صالح');
  // Offset of Africa/Cairo at noon of that day (handles DST without a tz library).
  const noon = new Date(`${isoDate}T12:00:00Z`);
  const local = new Date(noon.toLocaleString('en-US', { timeZone: 'Africa/Cairo' }));
  const offsetMs = local.getTime() - new Date(noon.toLocaleString('en-US', { timeZone: 'UTC' })).getTime();
  const start = new Date(new Date(`${isoDate}T00:00:00Z`).getTime() - offsetMs);
  return { start, end: new Date(start.getTime() + 86400_000) };
}

/** Daily control report: opening/closing control balances and the day's movements by event type. */
export async function dailyControlReport(isoDate: string, conn: DbOrTx = db) {
  const { start, end } = cairoDayBounds(isoDate);
  const balanceAt = async (at: Date) =>
    Object.fromEntries(
      (
        await rows<{ code: string; total: string }>(
          conn,
          sql`select a.code, coalesce(sum(case when a.type in ('ASSET','EXPENSE') then l.debit - l.credit else l.credit - l.debit end), 0)::text total
            from ledger_accounts a left join journal_lines l on l.account_id = a.id and l.created_at < ${at.toISOString()}::timestamptz group by a.code`,
        )
      ).map((x) => [x.code, Number(x.total)]),
    );
  const movements = await rows<{ entry_type: string; entries: string; debits: string }>(
    conn,
    sql`select e.entry_type, count(distinct e.id)::text entries, coalesce(sum(l.debit), 0)::text debits
      from journal_entries e join journal_lines l on l.entry_id = e.id
      where e.created_at >= ${start.toISOString()}::timestamptz and e.created_at < ${end.toISOString()}::timestamptz group by e.entry_type order by e.entry_type`,
  );
  const unreconciledExternal = await rows<{ state: string; n: string }>(
    conn,
    sql`select state, count(*)::text n from external_transactions where occurred_at >= ${start.toISOString()}::timestamptz and occurred_at < ${end.toISOString()}::timestamptz and state <> 'MATCHED' group by state`,
  );
  const inv = await financialInvariants(conn);
  return {
    date: isoDate,
    window: { start: start.toISOString(), end: end.toISOString(), timezone: 'Africa/Cairo' },
    opening: await balanceAt(start),
    closing: await balanceAt(end),
    movements: movements.map((m) => ({ type: m.entry_type, entries: Number(m.entries), amount: Number(m.debits) })),
    unreconciledExternal: unreconciledExternal.map((u) => ({ state: u.state, count: Number(u.n) })),
    invariants: { ok: inv.ok, totals: inv.totals, issues: inv.checks.filter((c) => c.count > 0).map((c) => ({ code: c.code, label: c.label, count: c.count, sample: c.sample })) },
  };
}

/** Record the day's control report (snapshot). Differences are reported, never repaired. Once per day. */
export async function closeFinancialDay(actor: Actor, isoDate: string) {
  requirePermission(actor, 'finance.controls');
  const report = await dailyControlReport(isoDate);
  return db.transaction(async (tx) => {
    const exists = await tx.execute(sql`select 1 from financial_closes where business_date = ${isoDate}`);
    if (exists.rows.length) throw conflict('تم إقفال هذا اليوم بالفعل');
    const [row] = await tx
      .insert(financialCloses)
      .values({ businessDate: isoDate, report, balanced: report.invariants.ok, issues: report.invariants.issues.reduce((a, i) => a + i.count, 0), closedBy: actor.userId })
      .returning();
    await audit(tx, actor, { action: 'finance.day_closed', entityType: 'financial_close', entityId: row.id, newValues: { date: isoDate, balanced: report.invariants.ok, issues: row.issues } });
    return row;
  });
}

/* ═══════════════ Real-money go-live gate (fail closed) ═══════════════ */

/**
 * Production blockers that cannot be cleared from inside the app: each needs evidence from outside
 * (infrastructure, legal counsel, the owner). They are removed only by a reviewed code change.
 */
export const KNOWN_PRODUCTION_BLOCKERS: { code: string; label: string }[] = [
  { code: 'RESTORE_DRILL', label: 'لم يتم تنفيذ تجربة استعادة نسخة احتياطية موثقة (قاعدة البيانات + الملفات الخاصة)' },
  { code: 'MALWARE_SCANNING', label: 'لا يوجد فحص فيروسات للملفات المرفوعة (البنية غير متاحة)' },
  { code: 'PAYMENT_PROVIDER', label: 'لا يوجد مزود دفع/صرف حقيقي مربوط ولا مطابقة كشوف آلية' },
  { code: 'SECRETS_ROTATION', label: 'تدوير أسرار الإنتاج لم يتم ولم يوثق' },
  { code: 'PRODUCTION_MESSAGING', label: 'مزودا البريد والرسائل للإنتاج غير مفعّلين' },
  // Batch 2 — evidence that only exists outside the code (removed only by a reviewed change citing the evidence).
  { code: 'BACKUP_VERIFIED', label: 'النسخ الاحتياطي للإنتاج (قاعدة البيانات + الملفات الخاصة) غير مُثبت باستعادة فعلية' },
  { code: 'MONITORING_ALERT_TEST', label: 'لم يتم إثبات وصول تنبيه تشغيل تجريبي لشخص مسؤول (On-call)' },
  { code: 'PUSH_DEVICE_TEST', label: 'إشعارات المتصفح لم تُختبر على أجهزة حقيقية (اختبار يدوي من المالك)' },
];

export async function goLiveGate(conn: DbOrTx = db) {
  const blockers: { code: string; label: string }[] = [...KNOWN_PRODUCTION_BLOCKERS];
  const env = process.env;
  if (env.EDMN_ENVIRONMENT !== 'production') blockers.push({ code: 'ENVIRONMENT', label: 'البيئة ليست إنتاج (EDMN_ENVIRONMENT=production)' });
  if (!env.DATA_ENCRYPTION_KEY || env.DATA_ENCRYPTION_KEY.length < 32) blockers.push({ code: 'ENCRYPTION_KEY', label: 'مفتاح التشفير غير مضبوط' });
  if (!env.SESSION_SECRET || env.SESSION_SECRET.length < 32) blockers.push({ code: 'SESSION_SECRET', label: 'سر الجلسات غير مضبوط' });
  if (!env.PAYMENT_WEBHOOK_SECRET) blockers.push({ code: 'PROVIDER_SIGNING_SECRET', label: 'سر توقيع إشعارات مزود الدفع غير مضبوط' });
  if ((env.MAIL_DRIVER ?? 'log').startsWith('log') || (env.SMS_DRIVER ?? 'log').startsWith('log')) blockers.push({ code: 'MESSAGING_DRIVERS', label: 'مزودا البريد/الرسائل على وضع التسجيل (log)' });
  // Fee engine: both models need a published version in force (maker/checker approved).
  const { activeVersionId } = await import('@/server/modules/pricing/service');
  for (const m of ['MARKETPLACE', 'PROTECTED_DEAL'] as const) {
    if (!(await activeVersionId(conn, m))) blockers.push({ code: `PRICING_${m}`, label: `لا يوجد إصدار تسعير منشور وساري (${m === 'MARKETPLACE' ? 'السوق' : 'الضمانة'})` });
  }
  const taxUnresolved = await rows<{ n: string }>(conn, sql`select count(*)::text n from pricing_versions where status = 'PUBLISHED' and tax_treatment = 'UNRESOLVED'`);
  if (Number(taxUnresolved[0].n) > 0) blockers.push({ code: 'TAX_TREATMENT', label: 'المعالجة الضريبية للرسوم غير محسومة (محاسب/قانوني)' });
  const refundPolicy = await rows<{ n: string }>(conn, sql`select count(*)::text n from refund_fee_policy_versions where status = 'PUBLISHED'`);
  if (Number(refundPolicy[0].n) === 0) blockers.push({ code: 'REFUND_FEE_POLICY', label: 'مصفوفة استرداد الرسوم وتحميل التكاليف غير منشورة (مراجعة قانونية مطلوبة)' });
  const { unverifiedChannels } = await import('@/server/modules/pricing/payout-costs');
  const unverified = await unverifiedChannels(conn);
  if (unverified.length) blockers.push({ code: 'PAYOUT_COSTS_UNVERIFIED', label: `تكاليف/حدود قنوات التحويل غير موثقة: ${unverified.map((u) => u.channel).join(', ')}` });
  if (!(await getSetting('legal.policiesApproved', conn))) blockers.push({ code: 'LEGAL_APPROVAL', label: 'النصوص والسياسات القانونية لم تُعتمد قانونيًا' });
  if ((await getSetting('withdrawals.dualControlThreshold', conn)) !== REAL_MONEY_DUAL_CONTROL_THRESHOLD) blockers.push({ code: 'MAKER_CHECKER', label: 'حد الرقابة المزدوجة على السحب ليس 0 ج.م' });
  // Fee configuration: an explicit, owner-approved fee split is part of the accepted financial policy.
  if (!(await getSetting('fees.ownerApproved', conn)) || (await getSetting('fees.buyerShareBps', conn)) === null) blockers.push({ code: 'FEES_OWNER_APPROVAL', label: 'إعداد الرسوم لم يعتمده المالك (fees.ownerApproved)' });
  const staffNo2fa = await rows<{ n: string }>(conn, sql`select count(*)::text n from users where is_staff and status = 'ACTIVE' and totp_enabled_at is null`);
  if (Number(staffNo2fa[0].n) > 0) blockers.push({ code: 'ADMIN_2FA', label: `${staffNo2fa[0].n} حساب إدارة بدون تحقق بخطوتين` });
  const realDest = await rows<{ n: string }>(conn, sql`select count(*)::text n from payment_destinations where is_enabled and not is_test`);
  if (Number(realDest[0].n) === 0) blockers.push({ code: 'REAL_DESTINATION', label: 'لا توجد وجهة دفع حقيقية مفعلة' });
  const inv = await financialInvariants(conn);
  if (!inv.ok) blockers.push({ code: 'INVARIANTS', label: `مخالفات مالية: ${inv.checks.filter((c) => c.count).map((c) => c.code).join(', ')}` });
  if (inv.totals.difference !== 0) blockers.push({ code: 'LEDGER_IMBALANCE', label: `فرق دفتر الأستاذ ${inv.totals.difference}` });
  // Batch 2 infrastructure gates (computed — never assumed).
  const { validateEnvironment } = await import('@/server/core/runtime-env');
  if (validateEnvironment().errors.length) blockers.push({ code: 'CONFIG_POLICY', label: 'إعدادات البيئة فيها مخالفات لسياسة المتغيرات' });
  const { ensureFingerprint } = await import('@/server/db/fingerprint');
  const fp = await ensureFingerprint();
  if (fp.status !== 'OK') blockers.push({ code: 'ENV_FINGERPRINT', label: `بصمة البيئة غير متحققة (${fp.status})` });
  if (await killSwitchEngaged(conn, 'killswitch.global')) blockers.push({ code: 'GLOBAL_KILL_SWITCH', label: 'إيقاف الطوارئ المالي مفعّل' });
  const lh = await rows<{ status: string; fresh: boolean }>(conn, sql`select status, checked_at > now() - interval '2 hours' fresh from ledger_health_checks order by checked_at desc limit 1`);
  if (!lh.length || !lh[0].fresh || lh[0].status === 'CRITICAL') blockers.push({ code: 'LEDGER_HEALTH', label: 'لا يوجد فحص سلامة دفتر حديث (خلال ساعتين) بنتيجة غير حرجة' });
  // Every critical schedule must exist AND have succeeded recently (a job that never ran is not healthy).
  const sched = await rows<{ ok: boolean }>(conn, sql`select count(*) filter (where last_succeeded_at > now() - interval '2 hours') = 3 ok from job_leases where job_name in ('ledger.health','outbound.flush','alerts.sweep')`);
  if (!sched[0]?.ok) blockers.push({ code: 'SCHEDULER', label: 'المهام المجدولة الحرجة (سلامة الدفتر/الرسائل/التنبيهات) مش شغالة بانتظام' });
  if (!env.ERROR_TRACKING_DSN) blockers.push({ code: 'ERROR_TRACKING', label: 'تتبع الأخطاء الخارجي غير مضبوط' });
  if (!env.MALWARE_SCANNER_URL) blockers.push({ code: 'MALWARE_SCANNER_INACTIVE', label: 'MALWARE SCANNER ACTIVE: NO' });
  const delivered = await rows<{ n: string }>(conn, sql`select count(*)::text n from outbound_messages where status = 'DELIVERED' and channel = 'EMAIL'`);
  if (Number(delivered[0].n) === 0) blockers.push({ code: 'EMAIL_DELIVERY_EVIDENCE', label: 'لا يوجد أي بريد مؤكد وصوله من المزود (DELIVERED)' });
  // Owner approval is still required even when everything passes: a passing gate never enables real money.
  return { pass: blockers.length === 0, blockers, automaticSellerRelease: false as const };
}
