import { Ban } from 'lucide-react';
import { blockAction } from '@/app/_actions/safety';
import { listMyBlocks } from '@/server/modules/safety/service';
import { requireCustomer } from '@/server/web/session';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { EmptyState } from '@/ui/feedback';

export const metadata = { title: 'المحظورين' };

export default async function BlockedPage() {
  const actor = await requireCustomer('/account/blocked');
  const { items } = await listMyBlocks(actor);
  return (
    <div>
      <PageHeader title="المحظورين" description="المتاجر والمستخدمين اللي حظرتهم. مش بيظهروا لك ومش بيقدروا يراسلوك." />
      {items.length ? (
        <ul className="divide-y divide-line rounded-2xl bg-white ring-1 ring-line" data-testid="blocked-list">
          {items.map((b) => (
            <li key={b.id} className="flex items-center justify-between gap-3 p-4">
              <span className="font-semibold">
                {b.name} <span className="text-xs font-normal text-muted">{b.type === 'SELLER' ? 'متجر' : 'مستخدم'}</span>
              </span>
              <ActionForm action={blockAction} successMessage="اتفك الحظر">
                <input type="hidden" name="targetType" value={b.type} />
                <input type="hidden" name="targetId" value={b.targetId} />
                <input type="hidden" name="op" value="unblock" />
                <input type="hidden" name="back" value="/account/blocked" />
                <SubmitButton size="sm" variant="outline">فك الحظر</SubmitButton>
              </ActionForm>
            </li>
          ))}
        </ul>
      ) : (
        <EmptyState icon={Ban} title="مفيش حد محظور" description="تقدر تحظر متجر أو مستخدم من صفحة المتجر أو من المحادثة." />
      )}
    </div>
  );
}
