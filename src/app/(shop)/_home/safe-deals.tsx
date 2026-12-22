import Link from '@/ui/link';
import { Briefcase, Coins, ShieldCheck } from 'lucide-react';
import { SectionHeading } from './hero';

/**
 * SAFE-DEALS entry on the home page: the two new protected-deal types, one card each. Both are the same
 * escrow the marketplace uses — the money is held by EDMN until the payer confirms, or the response
 * window ends with no objection, and an Admin approves the release.
 */
const CARDS = [
  {
    href: '/account/deals/new-service?type=SERVICE',
    icon: Briefcase,
    title: 'خدمة أونلاين بأمان',
    line: 'فلوسك محفوظة لحد ما تأكد إنك استلمت الشغل.',
    tone: 'bg-brand-50 text-brand-700',
  },
  {
    href: '/account/deals/new-service?type=ADVANCE',
    icon: Coins,
    title: 'دفع مقدم بأمان',
    line: 'المقدم محفوظ عند اضمن لحد ميعاد التسليم المتفق عليه.',
    tone: 'bg-emerald-50 text-emerald-700',
  },
] as const;

export function SafeDealsSection() {
  return (
    <section id="safe-deals" aria-labelledby="safe-deals-title" className="scroll-mt-40 space-y-4">
      <SectionHeading id="safe-deals-title" title="صفقات آمنة خارج السوق" href="/account/deals" hrefLabel="صفقاتي" />
      <div className="grid gap-3 sm:grid-cols-2">
        {CARDS.map((c) => (
          <Link key={c.href} href={c.href} className="card flex items-start gap-3 p-5 transition-shadow hover:shadow-[var(--shadow-pop)]">
            <span className={`grid size-12 shrink-0 place-items-center rounded-xl ${c.tone}`}><c.icon className="size-6" aria-hidden /></span>
            <span className="space-y-1">
              <span className="block text-base font-bold text-brand-950">{c.title}</span>
              <span className="block text-sm text-muted">{c.line}</span>
            </span>
          </Link>
        ))}
      </div>
      <p className="flex items-center gap-1.5 text-xs text-muted">
        <ShieldCheck className="size-4 text-emerald-600" aria-hidden />
        نفس حماية صفقات السوق: المبلغ محجوز عند اضمن، وبيتحوّل بعد تأكيد الاستلام أو انتهاء المهلة بدون اعتراض، وبموافقة الإدارة.
      </p>
    </section>
  );
}
