import { formatEGP } from '@/lib/format';
import { installmentQuote } from '@/server/modules/payments/installments';

/**
 * PKG-ENGAGE-01 — «قسّطها على X شهر». Renders NOTHING unless the owner turned `payments.installmentsEnabled` on
 * (OFF by default everywhere). Display only: no money moves and no provider is contacted from the page.
 */
export async function InstallmentTeaser({ amountPiastres, className = '' }: { amountPiastres: number | null | undefined; className?: string }) {
  if (!amountPiastres || amountPiastres <= 0) return null;
  const q = await installmentQuote(amountPiastres);
  if (!q.enabled || !q.plans.length) return null;
  const longest = q.plans[q.plans.length - 1];
  return (
    <p data-testid="installment-teaser" className={`rounded-lg bg-brand-50 px-3 py-2 text-sm text-brand-900 ${className}`}>
      قسّطها على {longest.months} شهر: {formatEGP(longest.monthlyPiastres)} في الشهر
      <span className="block text-xs text-muted">{q.providerNameAr} · أسعار تجريبية للتجربة بس</span>
    </p>
  );
}
