import { desc, inArray } from 'drizzle-orm';
import Link from '@/ui/link';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { db } from '@/server/db/client';
import { externalDeals, users } from '@/server/db/schema';
import { identityStatus } from '@/server/modules/identity/service';
import { getSetting } from '@/server/modules/settings';
import { kycReleaseRequired } from '@/domain/safe-deals';
import { formatDate, formatEGP } from '@/lib/format';
import { DataTable, PageHeader } from '@/ui/data';
import { Alert, Badge, EmptyState } from '@/ui/feedback';
import { Banknote } from 'lucide-react';

export const metadata = { title: 'طابور مستني التحويل — SAFE-DEALS' };

const TYPE_LABEL: Record<string, string> = { PRODUCT: 'منتج', SERVICE: 'خدمة أونلاين', ADVANCE: 'دفعة مقدمة' };
const BASIS_LABEL: Record<string, string> = { BUYER_CONFIRMED: 'تأكيد المشتري', TIMEOUT_ENTITLEMENT: 'انتهاء المهلة بدون اعتراض', DISPUTE_DECISION: 'قرار نزاع' };

/**
 * SAFE-DEALS release queue: every deal whose money is held and whose entitlement is decided, with the
 * frozen commission, the net payout and the payee's identity state. The payout itself stays on the deal
 * page (Maker request → different Checker), and it is locked while the payee is above the KYC threshold
 * without an approved identity — with the reason written on the row.
 */
export default async function ReleaseQueue() {
  const { allowed } = await adminWith(['finance.release', 'finance.movement.request', 'deals.view']);
  if (!allowed) return <Forbidden />;
  const threshold = await getSetting('safeDeals.kycReleaseThreshold');
  const rows = await db
    .select({ d: externalDeals })
    .from(externalDeals)
    .where(inArray(externalDeals.status, ['BUYER_CONFIRMED_RECEIPT', 'ENTITLED_AWAITING_RELEASE']))
    .orderBy(desc(externalDeals.entitledAt))
    .limit(200);
  const payees = rows.length
    ? await db
        .select({ id: users.id, fullName: users.fullName })
        .from(users)
        .where(inArray(users.id, rows.map((r) => r.d.sellerUserId ?? r.d.buyerId)))
    : [];
  const nameOf = (id: string) => payees.find((p) => p.id === id)?.fullName ?? '—';
  const items = await Promise.all(
    rows.map(async (r) => {
      const d = r.d;
      const remaining = (d.buyerPays ?? 0) - d.pendingBuyerRefund;
      const payout = remaining - Math.min(d.feeAmount, remaining);
      const payeeId = d.sellerUserId ?? d.buyerId;
      const status = await identityStatus(db, payeeId);
      const locked = kycReleaseRequired(payout, threshold, status === 'APPROVED');
      return { d, payout, payeeId, identity: status, locked };
    }),
  );
  return (
    <div className="space-y-4">
      <PageHeader title="طابور مستني التحويل" description="الصفقات اللي استحقت والمبلغ لسه محفوظ. كل صف تحته الأعمدة المتجمّدة للعمولة، والصافي، وحالة توثيق المستلم." />
      <Alert tone="info">التحويل نفسه Maker ثم Checker مختلف من صفحة الصفقة (dual control). هنا بتشوف الطابور والأسباب بس، ومفيش زرار بيعتمد لوحده.</Alert>
      <DataTable
        rows={items}
        rowKey={(r) => r.d.id}
        empty={<EmptyState icon={Banknote} title="مفيش صفقات مستنية تحويل" />}
        columns={[
          { key: 'n', header: 'الصفقة', cell: (r) => <Link className="font-semibold text-brand-700" href={`/admin/deals/${r.d.id}`}>#{r.d.number}</Link> },
          { key: 't', header: 'النوع', cell: (r) => TYPE_LABEL[r.d.dealType] ?? r.d.dealType },
          { key: 'a', header: 'المبلغ المحجوز', cell: (r) => formatEGP(r.d.buyerPays) },
          {
            key: 'f',
            header: 'العمولة (متجمّدة)',
            cell: (r) => (
              <span className="text-xs">
                {formatEGP(r.d.feeAmount)} · {r.d.feePayer === 'BUYER' ? 'على الدافع' : r.d.feePayer === 'SELLER' ? 'على المستلم' : 'مناصفة'}
                <br />
                <span className="text-muted">مشتري {formatEGP(r.d.buyerFeeAmount)} · مستلم {formatEGP(r.d.sellerFeeAmount)}</span>
              </span>
            ),
          },
          { key: 'p', header: 'الصافي للمستلم', cell: (r) => <span className="font-semibold">{formatEGP(r.payout)}</span> },
          { key: 'b', header: 'أساس الاستحقاق', cell: (r) => BASIS_LABEL[r.d.receiptBasis ?? ''] ?? r.d.receiptBasis ?? '—' },
          { key: 'e', header: 'استحق في', cell: (r) => formatDate(r.d.entitledAt ?? r.d.buyerConfirmedAt, true) },
          { key: 'i', header: 'توثيق المستلم', cell: (r) => (r.identity === 'APPROVED' ? <Badge tone="success">موثّق</Badge> : <Badge tone="warning">{r.identity}</Badge>) },
          {
            key: 'l',
            header: 'التحويل',
            cell: (r) =>
              r.locked ? (
                <span className="text-xs font-semibold text-red-700" data-testid="kyc-locked">
                  مقفول: الصافي فوق {formatEGP(threshold)} والمستلم مش موثّق
                </span>
              ) : (
                <Link href={`/admin/deals/${r.d.id}`} className="text-xs font-semibold text-brand-700 underline">افتح الصفقة واعمل الطلب</Link>
              ),
          },
        ]}
      />
      <p className="text-xs text-muted">المستلم: {items.map((r) => `${r.d.number} ${nameOf(r.payeeId)}`).slice(0, 5).join(' · ') || '—'}</p>
    </div>
  );
}
