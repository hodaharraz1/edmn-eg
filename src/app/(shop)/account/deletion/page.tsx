import { Trash2 } from 'lucide-react';
import { closureBlockerLabel, latestClosureRequest } from '@/server/modules/customers/closure';
import { requireUser } from '@/server/web/session';
import { formatDate } from '@/lib/format';
import { closureRequestAction, closureWithdrawAction } from '@/app/_actions/account';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Alert, EmptyState } from '@/ui/feedback';
import { Textarea } from '@/ui/form';

export const metadata = { title: 'حذف الحساب' };

/**
 * PKG-WEB-PARITY-01 row 29: حذف الحساب (C30) — mirrors the app's AccountDeletionScreen
 * (/account/deletion). The request deletes nothing by itself: open obligations record a BLOCKED
 * state with Arabic reasons, a PENDING request can be withdrawn any time before EDMN completes it.
 */
export default async function AccountDeletionPage() {
  const user = await requireUser('/account/deletion');
  const r = await latestClosureRequest(user.id);
  const pending = r?.status === 'PENDING';
  const blocked = r?.status === 'BLOCKED' ? r : null;
  return (
    <div className="space-y-4">
      <PageHeader title="حذف الحساب" description="طلب إغلاق حسابك في اضمن. الطلب مش بيمسح حاجة لوحده — فريق اضمن بيراجعه ويكمّله." />
      {pending ? (
        <>
          <Alert tone="warning" title="طلبك قيد المراجعة">
            طلب حذف حسابك اتسجّل وهيتم تنفيذه بعد المراجعة. بتاريخ الطلب: {formatDate(r!.createdAt, true)}.
          </Alert>
          <ActionForm action={closureWithdrawAction}>
            <SubmitButton variant="danger" size="sm">سحب طلب الحذف</SubmitButton>
          </ActionForm>
        </>
      ) : (
        <>
          <Alert tone="info" title="إزاي بيشتغل حذف الحساب؟">
            بتطلب إغلاق الحساب، وفريق اضمن بيراجع الطلب. لو عندك طلبات أو نزاعات أو رصيد لسه مفتوح، هنقولك إيه اللي لازم يتقفل الأول. بياناتك المالية بتتحفظ حسب سياسة الاحتفاظ.
          </Alert>
          {blocked && (
            <>
              <Alert tone="danger" title="مش ممكن حذف الحساب دلوقتي">في التزامات لسه مفتوحة لازم تتقفل الأول:</Alert>
              <ul className="card divide-y divide-line p-0 text-sm">
                {blocked.blockers.map((b) => (
                  <li key={b.code} className="flex items-center justify-between gap-2 p-3">
                    <span>{closureBlockerLabel(b.code)}</span>
                    <span className="text-xs text-muted">({b.count})</span>
                  </li>
                ))}
              </ul>
            </>
          )}
          {!blocked && r === null && <EmptyState icon={Trash2} title="مفيش طلبات سابقة" description="أول ما تطلب حذف الحساب هيظهر وضع الطلب هنا." />}
          <ActionForm action={closureRequestAction} className="space-y-2">
            <Textarea name="reason" rows={2} maxLength={500} placeholder="سبب الحذف (اختياري)" aria-label="سبب الحذف" />
            <SubmitButton variant="danger">قدّم طلب حذف الحساب</SubmitButton>
          </ActionForm>
        </>
      )}
    </div>
  );
}
