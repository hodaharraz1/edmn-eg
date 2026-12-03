import Link from '@/ui/link';
import { ArrowDownLeft, ArrowUpRight, ReceiptText } from 'lucide-react';
import { walletActivity, type ActivityKind } from '@/server/modules/mobile/wallet';
import { requireCustomer } from '@/server/web/session';
import { formatDate, formatEGP } from '@/lib/format';
import { PageHeader } from '@/ui/data';
import { Badge, EmptyState } from '@/ui/feedback';

export const metadata = { title: 'سجل المعاملات' };

const KIND_LABEL: Record<ActivityKind, string> = { PAYMENT: 'دفع', REFUND: 'استرجاع', PAYOUT: 'سحب' };
const STATUS_LABEL: Record<string, string> = {
  AWAITING_PAYMENT: 'في انتظار الدفع', PENDING_REVIEW: 'قيد المراجعة', PAID: 'مدفوع', CONFIRMED: 'مؤكد',
  REJECTED: 'مرفوض', CANCELLED: 'ملغي', EXPIRED: 'منتهي', APPROVED: 'مقبول', REQUESTED: 'مطلوب', ON_HOLD: 'معلّق',
};
const FILTERS: [ActivityKind | undefined, string][] = [
  [undefined, 'الكل'],
  ['PAYMENT', 'مدفوعات'],
  ['REFUND', 'استرجاعات'],
  ['PAYOUT', 'سحوبات'],
];

/**
 * PKG-WEB-PARITY-01 row 50: «سجل المعاملات» — mirrors the app's WalletActivityScreen (/wallet/activity):
 * search by ref/reference, kind filter pills, paged list (50/page) of the customer's payments,
 * refunds and payout requests from the same walletActivity source the app uses.
 */
export default async function WalletActivityPage(props: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  const sp = await props.searchParams;
  const actor = await requireCustomer('/account/wallet/activity');
  const kind = (['PAYMENT', 'REFUND', 'PAYOUT'] as const).find((k) => k === sp.kind);
  const q = typeof sp.q === 'string' ? sp.q : '';
  const page = Math.max(1, Number(typeof sp.page === 'string' ? sp.page : '1') || 1);
  const r = await walletActivity(actor, kind, q, page);
  const href = (over: Record<string, string | undefined>) => {
    const p = new URLSearchParams();
    const merged: Record<string, string | undefined> = { kind, q: q || undefined, page: page > 1 ? String(page) : undefined, ...over };
    for (const [k, v] of Object.entries(merged)) if (v) p.set(k, v);
    const s = p.toString();
    return `/account/wallet/activity${s ? `?${s}` : ''}`;
  };
  return (
    <div className="space-y-4">
      <PageHeader title="سجل المعاملات" description="كل حركة فلوس في حسابك: مدفوعات واسترجاعات وطلبات سحب." />
      <form action="/account/wallet/activity" className="flex gap-2">
        {kind && <input type="hidden" name="kind" value={kind} />}
        <input
          key={q}
          type="search"
          name="q"
          defaultValue={q}
          placeholder="ابحث برقم العملية أو المرجع"
          className="min-h-11 flex-1 rounded-xl border border-line bg-white px-3 text-sm"
          data-testid="activity-search"
        />
        <button type="submit" className="min-h-11 rounded-xl bg-brand-700 px-4 text-sm font-bold text-white">ابحث</button>
      </form>
      <nav className="flex flex-wrap gap-2" aria-label="تصفية حسب النوع">
        {FILTERS.map(([k, l]) => (
          <Link
            key={l}
            href={href({ kind: k, page: undefined })}
            className={`rounded-full px-4 py-2 text-sm font-semibold ${k === kind ? 'bg-brand-700 text-white' : 'bg-white text-brand-800 ring-1 ring-line'}`}
          >
            {l}
          </Link>
        ))}
      </nav>
      {r.items.length === 0 ? (
        <EmptyState icon={ReceiptText} title="مفيش حركة" description="أول ما تدفع طلب أو يتعملك استرجاع هيظهر هنا." />
      ) : (
        <ul className="card divide-y divide-line p-0">
          {r.items.map((a) => (
            <li key={`${a.kind}-${a.id}`}>
              <Link href={`/account/wallet/activity/${a.id}`} className="flex items-center gap-3 p-3 text-sm hover:bg-page">
                <span className={`grid size-9 shrink-0 place-items-center rounded-xl ${a.direction === 'IN' ? 'bg-emerald-50 text-emerald-700' : 'bg-brand-50 text-brand-700'}`}>
                  {a.direction === 'IN' ? <ArrowDownLeft className="size-4" aria-hidden /> : <ArrowUpRight className="size-4" aria-hidden />}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block font-semibold text-brand-950">{KIND_LABEL[a.kind]} · {a.ref}</span>
                  <span className="block text-xs text-muted">{formatDate(new Date(a.createdAt), true)}</span>
                </span>
                <span className="text-end">
                  <span className={`block font-bold ${a.direction === 'IN' ? 'text-emerald-700' : 'text-ink'}`} dir="ltr">
                    {a.direction === 'IN' ? '+' : '−'}{formatEGP(a.amountPiastres)}
                  </span>
                  <Badge tone={a.status === 'PAID' || a.status === 'CONFIRMED' ? 'brand' : 'neutral'}>{STATUS_LABEL[a.status] ?? a.status}</Badge>
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
      <div className="flex items-center justify-between">
        {page > 1 ? <Link className="text-sm font-semibold text-brand-700 hover:underline" href={href({ page: String(page - 1) })}>← الصفحة السابقة</Link> : <span />}
        {r.hasMore && <Link className="text-sm font-semibold text-brand-700 hover:underline" href={href({ page: String(page + 1) })}>التالي →</Link>}
      </div>
    </div>
  );
}
