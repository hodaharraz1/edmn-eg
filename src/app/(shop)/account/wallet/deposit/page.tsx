import { randomUUID } from 'crypto';
import { Wallet } from 'lucide-react';
import { myTopups, topUpEnabled } from '@/server/modules/finance/wallet-topups';
import { requireCustomer } from '@/server/web/session';
import { formatDate, formatEGP } from '@/lib/format';
import { walletDepositAction, walletDepositCancelAction } from '@/app/_actions/account';
import { FileInput } from '@/ui/client';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Alert, Badge, EmptyState } from '@/ui/feedback';
import { Field, Input } from '@/ui/form';

export const metadata = { title: 'شحن الرصيد' };
export const dynamic = 'force-dynamic';

const FIELD_LABELS: Record<string, string> = { bankName: 'البنك', accountName: 'اسم الحساب', accountNumber: 'رقم الحساب', iban: 'IBAN', instapayAddress: 'عنوان إنستاباي', walletNumber: 'رقم المحفظة' };
const METHOD_LABEL: Record<string, string> = { INSTAPAY: 'إنستاباي', VODAFONE_CASH: 'محفظة إلكترونية (فودافون كاش)', BANK_TRANSFER: 'تحويل بنكي' };
const STATUS_LABEL: Record<string, string> = { PENDING_REVIEW: 'قيد المراجعة', CREDITED: 'اتضاف للرصيد', REJECTED: 'مرفوض', CANCELLED: 'ملغي' };

/**
 * PKG-WEB-PARITY-01 row 52: شحن الرصيد — mirrors the app's WalletDepositScreen (/wallet/deposit):
 * deposit by transfer + receipt behind wallet.topUpEnabled (default off), one pending decision at a
 * time, daily receipt cap, and the customer's own deposit list. Real money stays OFF in staging.
 */
export default async function WalletDepositPage() {
  const actor = await requireCustomer('/account/wallet/deposit');
  if (!(await topUpEnabled())) {
    return (
      <div className="space-y-4">
        <PageHeader title="شحن الرصيد" />
        <Alert tone="info" title="شحن الرصيد مش متاح دلوقتي">هنفعّل الإيداع بالتحويل قريبًا.</Alert>
      </div>
    );
  }
  const d = await myTopups(actor);
  const remaining = Math.max(0, d.dailyLimitPiastres - d.usedTodayPiastres);
  return (
    <div className="space-y-4">
      <PageHeader title="شحن الرصيد" description="حوّل على أي وسيلة من اللي تحت وارفع إيصال التحويل. الشحنة بتتأكد من فريقين قبل ما تتضاف لرصيدك." />
      <div className="rounded-2xl bg-gradient-to-bl from-brand-800 via-brand-700 to-brand-600 p-5 text-white shadow-[var(--shadow-card)]">
        <p className="text-xs text-brand-100">الرصيد المتاح</p>
        <p className="mt-1 text-3xl font-extrabold" dir="ltr">{formatEGP(d.balancePiastres)}</p>
        <p className="mt-2 text-xs text-brand-100">المتبقي من حد النهارده: {formatEGP(remaining)}</p>
      </div>
      {d.methods.length === 0 ? (
        <Alert tone="warning" title="مفيش وسيلة إيداع متاحة دلوقتي">جرّب تاني بعدين أو كلم الدعم.</Alert>
      ) : (
        <ActionForm action={walletDepositAction} className="card space-y-3 p-4" encType="multipart/form-data">
          <input type="hidden" name="clientKey" value={randomUUID()} />
          <Field label="طريقة الإيداع" required>
            <div className="space-y-2">
              {d.methods.map((m, i) => (
                <label key={m.code} className="flex cursor-pointer items-center gap-2 rounded-xl border border-line bg-white p-3 text-sm font-semibold has-checked:border-brand-500 has-checked:bg-brand-50">
                  <input type="radio" name="method" value={m.code} defaultChecked={i === 0} className="size-4 accent-brand-700" />
                  {METHOD_LABEL[m.code] ?? m.nameAr}
                </label>
              ))}
            </div>
          </Field>
          {d.methods.map((m) => (
            <div key={m.code} className="rounded-xl bg-page p-3 text-xs text-muted">
              <p className="mb-1 font-bold text-brand-950">حوّل على ({METHOD_LABEL[m.code] ?? m.nameAr}):</p>
              {m.destinations.map((x) => (
                <div key={x.label} className="py-0.5">
                  <p><span className="font-semibold text-ink">{x.label}</span>{x.isTest ? ' — وجهة تجريبية' : ''}</p>
                  {Object.entries(x.details).map(([k, v]) => (
                    <p key={k} className="py-0.5"><span className="text-muted">{FIELD_LABELS[k] ?? k}:</span> <span className="font-semibold text-ink" dir="ltr">{v}</span></p>
                  ))}
                </div>
              ))}
              {m.instructionsAr && <p className="pt-1">{m.instructionsAr}</p>}
            </div>
          ))}
          <FileInput name="proof" accept="image/jpeg,image/png,image/webp,application/pdf" label="إيصال التحويل (صورة أو PDF)" required />
          <Field label="المبلغ (ج.م)" htmlFor="amount" required>
            <Input id="amount" name="amount" inputMode="decimal" dir="ltr" placeholder="0.00" required />
          </Field>
          <Field label="مرجع التحويل (اختياري)" htmlFor="payerReference">
            <Input id="payerReference" name="payerReference" dir="ltr" maxLength={100} />
          </Field>
          <SubmitButton pendingText="بنرفع الإيصال…">ابعت الإيصال</SubmitButton>
        </ActionForm>
      )}
      <section className="space-y-2">
        <h2 className="text-sm font-bold text-brand-950">شحناتي</h2>
        {d.items.length === 0 ? (
          <EmptyState icon={Wallet} title="مفيش شحنات لسه" />
        ) : (
          <ul className="card divide-y divide-line p-0 text-sm">
            {d.items.map((t) => (
              <li key={t.id} className="flex flex-wrap items-center justify-between gap-2 p-3">
                <span>
                  <span className="block font-semibold text-brand-950" dir="ltr">{formatEGP(t.amount)}</span>
                  <span className="block text-xs text-muted">{METHOD_LABEL[t.method] ?? t.method} · {formatDate(t.createdAt, true)}</span>
                </span>
                <span className="flex items-center gap-2">
                  <Badge tone={t.status === 'CREDITED' ? 'success' : t.status === 'REJECTED' ? 'danger' : 'neutral'}>{STATUS_LABEL[t.status] ?? t.status}</Badge>
                  {t.status === 'PENDING_REVIEW' && (
                    <ActionForm action={walletDepositCancelAction}>
                      <input type="hidden" name="topupId" value={t.id} />
                      <SubmitButton variant="ghost" size="sm">إلغاء</SubmitButton>
                    </ActionForm>
                  )}
                </span>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}
