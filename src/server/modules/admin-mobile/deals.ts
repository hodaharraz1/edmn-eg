import { and, desc, eq, inArray } from 'drizzle-orm';
import { hasPermission, type Actor } from '@/server/core/actor';
import { forbidden } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { dealReports, externalDeals, users } from '@/server/db/schema';
import { identityStatus } from '@/server/modules/identity/service';
import { getSetting } from '@/server/modules/settings';
import { kycReleaseRequired } from '@/domain/safe-deals';

/**
 * Admin App — SAFE-DEALS queues. Read-only projections for the mobile console; the decisions themselves
 * (release, hold, report review) stay on their existing audited paths. No money moves here.
 */

export interface ReleaseQueueItem {
  dealId: string;
  number: number;
  dealType: string;
  title: string;
  buyerPays: number;
  feeAmount: number;
  feeBps: number;
  feePayer: string;
  buyerFeeAmount: number;
  sellerFeeAmount: number;
  payout: number;
  receiptBasis: string | null;
  entitledAt: string | null;
  payeeName: string | null;
  payeeIdentity: string;
  releaseLocked: boolean;
  lockReason: string | null;
}

export async function releaseQueue(actor: Actor): Promise<{ items: ReleaseQueueItem[]; kycThreshold: number }> {
  if (!hasPermission(actor, 'finance.release') && !hasPermission(actor, 'finance.movement.request') && !hasPermission(actor, 'deals.view')) throw forbidden();
  const threshold = await getSetting('safeDeals.kycReleaseThreshold');
  const rows = await db
    .select({ d: externalDeals })
    .from(externalDeals)
    .where(inArray(externalDeals.status, ['BUYER_CONFIRMED_RECEIPT', 'ENTITLED_AWAITING_RELEASE']))
    .orderBy(desc(externalDeals.entitledAt))
    .limit(100);
  const payeeIds = rows.map((r) => r.d.sellerUserId ?? r.d.buyerId);
  const payees = payeeIds.length ? await db.select({ id: users.id, fullName: users.fullName }).from(users).where(inArray(users.id, payeeIds)) : [];
  const items: ReleaseQueueItem[] = [];
  for (const { d } of rows) {
    const remaining = (d.buyerPays ?? 0) - d.pendingBuyerRefund;
    const payout = remaining - Math.min(d.feeAmount, remaining);
    const payeeId = d.sellerUserId ?? d.buyerId;
    const payeeIdentity = await identityStatus(db, payeeId);
    const releaseLocked = kycReleaseRequired(payout, threshold, payeeIdentity === 'APPROVED');
    items.push({
      dealId: d.id,
      number: Number(d.number),
      dealType: d.dealType,
      title: d.title,
      buyerPays: d.buyerPays ?? 0,
      feeAmount: d.feeAmount,
      feeBps: d.feeBps,
      feePayer: d.feePayer,
      buyerFeeAmount: d.buyerFeeAmount,
      sellerFeeAmount: d.sellerFeeAmount,
      payout,
      receiptBasis: d.receiptBasis,
      entitledAt: (d.entitledAt ?? d.buyerConfirmedAt)?.toISOString() ?? null,
      payeeName: payees.find((p) => p.id === payeeId)?.fullName ?? null,
      payeeIdentity,
      releaseLocked,
      lockReason: releaseLocked ? 'الصافي فوق حد توثيق الهوية والمستلم مش موثّق' : null,
    });
  }
  return { items, kycThreshold: threshold };
}

export interface DealReportItem {
  id: string;
  dealId: string;
  number: number;
  dealType: string;
  reporterName: string | null;
  reason: string;
  note: string | null;
  status: string;
  createdAt: string;
}

export async function dealReportsQueue(actor: Actor, filters: { status?: 'OPEN' | 'REVIEWED' | 'CLOSED'; type?: 'PRODUCT' | 'SERVICE' | 'ADVANCE' }): Promise<DealReportItem[]> {
  if (!hasPermission(actor, 'deals.manage')) throw forbidden();
  const rows = await db
    .select({ r: dealReports, d: externalDeals, reporter: users.fullName })
    .from(dealReports)
    .innerJoin(externalDeals, eq(externalDeals.id, dealReports.dealId))
    .innerJoin(users, eq(users.id, dealReports.reporterUserId))
    .where(and(eq(dealReports.status, filters.status ?? 'OPEN'), filters.type ? eq(externalDeals.dealType, filters.type) : undefined))
    .orderBy(desc(dealReports.createdAt))
    .limit(100);
  return rows.map(({ r, d, reporter }) => ({
    id: r.id,
    dealId: d.id,
    number: Number(d.number),
    dealType: d.dealType,
    reporterName: reporter ?? null,
    reason: r.reason,
    note: r.note,
    status: r.status,
    createdAt: r.createdAt.toISOString(),
  }));
}
