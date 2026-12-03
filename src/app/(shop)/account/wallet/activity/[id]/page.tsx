import Link from '@/ui/link';
import { walletActivityDetail } from '@/server/modules/mobile/wallet';
import { requireCustomer } from '@/server/web/session';
import { formatDate, formatEGP } from '@/lib/format';
import { label } from '@/lib/i18n/labels';
import { PageHeader } from '@/ui/data';
import { Alert, Badge } from '@/ui/feedback';

export const metadata = { title: 'تفاصيل المعاملة' };

const KIND_LABEL: Record<string, string> = { PAYMENT: 'دفع', REFUND: 'استرجاع', PAYOUT: 'سحب' };
const STATUS_LABEL: Record<string, string> = {
  AWAITING_PAYMENT: 'في انتظار الدفع', PENDING_REVIEW: 'قيد المراجعة', PAID: 'مدفوع', CONFIRMED: 'مؤكد',
  REJECTED: 'مرفوض', CANCELLED: 'ملغي', EXPIRED: 'منتهي', APPROVED: 'مقبول', REQUESTED: 'مطلوب', ON_HOLD: 'معلّق',
  TRANSFER_UNCERTAIN: 'التحويل غير مؤكد',
};

function Kv({ k, v, ltr = false }: { k: string; v: string; ltr?: boolean }) {
  return (
    <div className="flex items-start justify-between gap-3 py-1.5 text-sm">
      <span className="text-muted">{k}</span>
      <span className="font-semibold text-brand-950" dir={ltr ? 'ltr' : undefined}>{v}</span>
    </div>
  );
}

/**
 * PKG-WEB-PARITY-01 row 51: «تفاصيل المعاملة» — mirrors the app's WalletActivityDetailScreen
 * (/wallet/activity/:id): signed amount, status, test-money notices and the linked order/deal/payment.
 */
export default async function WalletActivityDetailPage(props: { params: Promise<{ id: string }> }) {
  const { id } = await props.params;
  const actor = await requireCustomer(`/account/wallet/activity/${id}`);
  const x = await walletActivityDetail(actor, id);
  const linkHref = x.link
    ? x.link.kind === 'DEAL'
      ? `/account/deals/${x.link.id}`
      : x.link.kind === 'ORDER'
        ? `/account/orders/${x.link.id}`
        : '/account/payments'
    : null;
  const linkLabel = x.link ? (x.link.kind === 'DEAL' ? 'الصفقة المحمية' : x.link.kind === 'ORDER' ? 'تفاصيل الطلب' : 'المدفوعات') : null;
  return (
    <div className="space-y-4">
      <PageHeader title="تفاصيل المعاملة" />
      <div className="card p-5 text-center">
        <p className="text-sm font-semibold text-muted">{KIND_LABEL[x.kind] ?? x.kind} · {x.ref}</p>
        <p className={`mt-2 text-3xl font-extrabold ${x.direction === 'IN' ? 'text-emerald-700' : 'text-ink'}`} dir="ltr">
          {x.direction === 'IN' ? '+' : '−'}{formatEGP(x.amountPiastres)}
        </p>
        <p className="mt-2"><Badge tone={x.status === 'PAID' || x.status === 'CONFIRMED' ? 'brand' : 'neutral'}>{STATUS_LABEL[x.status] ?? x.status}</Badge></p>
      </div>
      {x.isTest === true && <Alert tone="warning" title="عملية تجريبية">دي عملية دفع تجريبية — مفيش فلوس حقيقية اتدفعت ولا اتحوّلت.</Alert>}
      {x.isTest === null && <Alert tone="info" title="وضع العملية غير معروف">العملية دي من قبل تسجيل وضع الفلوس، فمش مؤكد إذا كانت تجريبية أو حقيقية.</Alert>}
      {x.kind === 'PAYOUT' && x.status === 'TRANSFER_UNCERTAIN' && (
        <Alert tone="warning" title="التحويل غير مؤكد">مش متأكدين إذا التحويل وصل. لو المبلغ ما وصلش، تواصل مع الدعم.</Alert>
      )}
      <div className="card divide-y divide-line p-4">
        <Kv k="رقم العملية" v={x.ref} ltr />
        <Kv k="التاريخ" v={formatDate(new Date(x.createdAt), true)} />
        {x.method && <Kv k="الطريقة" v={label('paymentMethod', x.method)} />}
        {x.reference && <Kv k="مرجع التحويل" v={x.reference} ltr />}
        {x.note && <Kv k={x.kind === 'PAYOUT' ? 'الوجهة' : 'ملاحظة'} v={x.note} />}
      </div>
      {linkHref && linkLabel && (
        <Link href={linkHref} className="block rounded-xl bg-white p-3 text-center text-sm font-bold text-brand-700 ring-1 ring-line hover:bg-page">
          {linkLabel}
        </Link>
      )}
    </div>
  );
}
