import { ArrowDownLeft, ArrowUpRight, Wallet } from 'lucide-react';
import { walletActivity, walletView } from '@/server/modules/mobile/wallet';
import { requireCustomer } from '@/server/web/session';
import { formatEGP } from '@/lib/format';
import { PageHeader } from '@/ui/data';
import { Badge, EmptyState } from '@/ui/feedback';

export const metadata = { title: 'المحفظة' };

/**
 * PKG-WEB-APPLOOK-01: the buyer wallet page the app's bottom tab («المحفظة») links to — read-only
 * balance + activity (payments / refunds / payouts). No money action lives here: top-up by transfer
 * stays behind wallet.topUpEnabled (default off) and real money is OFF.
 */
export default async function WalletPage() {
  const actor = await requireCustomer('/account/wallet');
  const [view, activity] = await Promise.all([walletView(actor), walletActivity(actor)]);
  const kindLabel: Record<string, string> = { PAYMENT: 'دفع', REFUND: 'استرجاع', PAYOUT: 'سحب' };
  const statusLabel: Record<string, string> = {
    AWAITING_PAYMENT: 'في انتظار الدفع', PENDING_REVIEW: 'قيد المراجعة', PAID: 'مدفوع', CONFIRMED: 'مؤكد',
    REJECTED: 'مرفوض', CANCELLED: 'ملغي', EXPIRED: 'منتهي', APPROVED: 'مقبول', REQUESTED: 'مطلوب', ON_HOLD: 'معلّق',
  };
  return (
    <div className="space-y-6">
      <PageHeader title="المحفظة" description="رصيدك وحركة الفلوس: المدفوعات والاسترجاعات والسحب." />
      {/* Balance card — same blue gradient as the app's wallet card (EdmnColors.headerGradient). */}
      <div className="rounded-2xl bg-gradient-to-bl from-brand-800 via-brand-700 to-brand-600 p-5 text-white shadow-[var(--shadow-card)]" data-testid="wallet-balance">
        <p className="text-xs text-brand-100">الرصيد المتاح</p>
        <p className="mt-1 text-3xl font-extrabold" dir="ltr">{formatEGP(view.topUp.balancePiastres)}</p>
        {view.topUp.enabled && view.topUp.pending.length > 0 && (
          <p className="mt-2 text-xs text-brand-100">عندك {view.topUp.pending.length} شحنة قيد المراجعة — بتتأكد من فريقين قبل ما تتضاف.</p>
        )}
        {!view.topUp.enabled && <p className="mt-2 text-xs text-brand-100">شحن الرصيد مش متاح دلوقتي.</p>}
      </div>
      <section className="space-y-2" aria-label="نشاط المحفظة">
        <h2 className="text-sm font-bold text-brand-950">نشاط المحفظة</h2>
        {activity.items.length === 0 ? (
          <EmptyState icon={Wallet} title="لسه مفيش حركة" description="أول ما تدفع طلب أو يتعملك استرجاع هيظهر هنا." />
        ) : (
          <ul className="space-y-2">
            {activity.items.map((a) => (
              <li key={a.id} className="card flex items-center gap-3 p-3 text-sm">
                <span className={`grid size-9 shrink-0 place-items-center rounded-xl ${a.direction === 'IN' ? 'bg-emerald-50 text-emerald-700' : 'bg-brand-50 text-brand-700'}`}>
                  {a.direction === 'IN' ? <ArrowDownLeft className="size-4" aria-hidden /> : <ArrowUpRight className="size-4" aria-hidden />}
                </span>
                <div className="min-w-0 flex-1">
                  <p className="font-semibold text-brand-950">{kindLabel[a.kind] ?? a.kind} · {a.ref}</p>
                  <p className="text-xs text-muted">{new Date(a.createdAt).toLocaleDateString('ar-EG', { day: 'numeric', month: 'long', year: 'numeric' })}</p>
                </div>
                <div className="text-end">
                  <p className={`font-bold ${a.direction === 'IN' ? 'text-emerald-700' : 'text-ink'}`} dir="ltr">
                    {a.direction === 'IN' ? '+' : '−'}{formatEGP(a.amountPiastres)}
                  </p>
                  <Badge tone={a.status === 'PAID' || a.status === 'CONFIRMED' ? 'brand' : 'neutral'}>{statusLabel[a.status] ?? a.status}</Badge>
                </div>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
