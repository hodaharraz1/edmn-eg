import Link from '@/ui/link';
import { Briefcase, Coins, ShieldCheck } from 'lucide-react';
import { dealsForUser } from '@/server/modules/deals/service';
import { requireUser } from '@/server/web/session';
import { formatDate, formatEGP } from '@/lib/format';
import { LinkButton } from '@/ui/button';
import { PageHeader } from '@/ui/data';
import { Badge, EmptyState, StatusChip } from '@/ui/feedback';
import { DealTurn, dealPhase } from '@/app/_components/deal-status';
import type { DealStatus } from '@/domain/machines';

export const metadata = { title: 'الصفقات المحمية' };

/** Who the viewer is on THIS deal: a provider-started deal stores the creator as buyerId until it is claimed. */
function roleOf(d: Awaited<ReturnType<typeof dealsForUser>>[number], userId: string): 'BUYER' | 'SELLER' {
  if (d.initiatedBy === 'SELLER' && (d.status === 'DRAFT' || d.status === 'INVITED')) {
    return d.initiatorUserId === userId || d.buyerId === userId ? 'SELLER' : 'BUYER';
  }
  return d.buyerId === userId ? 'BUYER' : 'SELLER';
}

export default async function DealsPage(props: PageProps<'/account/deals'>) {
  const user = await requireUser('/account');
  const sp = await props.searchParams;
  const typeFilter = sp.type === 'SERVICE' || sp.type === 'ADVANCE' || sp.type === 'PRODUCT' ? sp.type : null;
  const all = await dealsForUser(user.id);
  const list = typeFilter ? all.filter((d) => d.dealType === typeFilter) : all;
  return (
    <div className="space-y-4">
      <PageHeader title="الصفقات المحمية" description="صفقاتك مع بائعين برّه السوق، سواء انت المشتري أو البائع." actions={<LinkButton href="/account/deals/new" variant="primary">صفقة منتج</LinkButton>} />

      {/* SAFE-DEALS: the two new types, one tap each. */}
      <div className="grid gap-3 sm:grid-cols-2">
        <Link href="/account/deals/new-service?type=SERVICE" className="card flex items-start gap-3 p-4 transition-shadow hover:shadow-[var(--shadow-pop)]">
          <span className="grid size-11 shrink-0 place-items-center rounded-xl bg-brand-950 text-white"><Briefcase className="size-5" aria-hidden /></span>
          <span className="space-y-1">
            <span className="block font-bold text-brand-950">صفقة خدمة أونلاين</span>
            <span className="block text-xs text-muted">تصميم، برمجة، كتابة، أي شغل بيتسلّم ملفات أو أونلاين. فلوس الطرف التاني محجوزة لحد ما تسجّل التسليم ويأكد الاستلام.</span>
          </span>
        </Link>
        <Link href="/account/deals/new-service?type=ADVANCE" className="card flex items-start gap-3 p-4 transition-shadow hover:shadow-[var(--shadow-pop)]">
          <span className="grid size-11 shrink-0 place-items-center rounded-xl bg-accent-700 text-white"><Coins className="size-5" aria-hidden /></span>
          <span className="space-y-1">
            <span className="block font-bold text-brand-950">دفعة مقدمة على شغل مخصص</span>
            <span className="block text-xs text-muted">شغل متفق عليه بميعاد تسليم. المبلغ محجوز عند اضمن، ومهلة الاعتراض بتبدأ من ميعاد التسليم المتفق عليه.</span>
          </span>
        </Link>
      </div>

      <nav aria-label="فلتر النوع" className="flex flex-wrap gap-2 text-sm">
        {[
          { key: '', label: 'الكل' },
          { key: 'SERVICE', label: 'خدمة أونلاين' },
          { key: 'ADVANCE', label: 'دفعة مقدمة' },
          { key: 'PRODUCT', label: 'منتج' },
        ].map((f) => {
          const active = (typeFilter ?? '') === f.key;
          return (
            <Link key={f.key || 'all'} href={f.key ? `/account/deals?type=${f.key}` : '/account/deals'} className={`rounded-full border px-3 py-1.5 font-semibold ${active ? 'border-brand-500 bg-brand-50 text-brand-950' : 'border-line text-muted hover:bg-slate-50'}`}>
              {f.label}
            </Link>
          );
        })}
      </nav>

      {list.length === 0 ? (
        <EmptyState icon={ShieldCheck} title="مفيش صفقات لسه" description="اشتري من أي بائع برّه اضمن وانت مطمّن." action={<LinkButton href="/account/deals/new" variant="primary">ابدأ صفقة محمية</LinkButton>} />
      ) : (
        <ul className="space-y-3">
          {list.map((d) => {
            const role = roleOf(d, user.id);
            const typeLabel = d.dealType === 'SERVICE' ? 'خدمة' : d.dealType === 'ADVANCE' ? 'دفعة مقدمة' : 'منتج';
            return (
              <li key={d.id}>
                <Link href={d.status === 'DRAFT' && role === 'BUYER' ? `/account/deals/new?deal=${d.id}&step=${Math.min(d.wizardStep, 6)}` : `/account/deals/${d.id}`} className="card flex flex-col gap-3 p-4 transition-shadow hover:shadow-[var(--shadow-pop)] sm:flex-row sm:items-center sm:justify-between">
                  <div className="flex min-w-0 items-start gap-3">
                    <span className="grid size-11 shrink-0 place-items-center rounded-xl bg-brand-950 text-white"><ShieldCheck className="size-5" aria-hidden /></span>
                    <div className="min-w-0 space-y-1">
                      <p className="truncate font-bold text-brand-950">{d.title}</p>
                      <p className="flex flex-wrap items-center gap-1.5 text-xs text-muted">
                        صفقة #{d.number} · {typeLabel} · {formatDate(d.createdAt)}{' '}
                        <Badge tone={role === 'BUYER' ? 'brand' : 'accent'}>{role === 'BUYER' ? 'انت المشتري' : d.dealType === 'PRODUCT' ? 'انت البائع' : 'انت مقدّم الخدمة'}</Badge>
                      </p>
                      <DealTurn status={d.status as DealStatus} role={role} />
                      <p className="text-xs font-semibold text-brand-950">{dealPhase(d.status as DealStatus, role).label}</p>
                    </div>
                  </div>
                  <div className="flex items-center justify-between gap-3 border-t border-line pt-3 sm:border-0 sm:pt-0"><span className="text-lg font-bold text-brand-950">{formatEGP(d.totalAmount)}</span><StatusChip status={d.status === 'DELIVERED' ? 'DEAL_SHIPPED' : d.status} kind="deal" /></div>
                </Link>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
