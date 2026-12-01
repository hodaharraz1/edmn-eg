import { Ban, Flag } from 'lucide-react';
import { blockAction, reportContentAction } from '@/app/_actions/safety';
import { CONTENT_REPORT_REASON_LABELS, listMyBlocks } from '@/server/modules/safety/service';
import { customerActorOrNull } from '@/server/web/session';
import { ActionForm } from '@/ui/action-form';
import { SubmitButton } from '@/ui/action-form';
import { Select, Textarea } from '@/ui/form';
import Link from '@/ui/link';

export type SafetyTarget = { type: 'PRODUCT' | 'SELLER' | 'USER' | 'QUESTION' | 'ANSWER'; id: string; label: string };

/**
 * "Report" and "Block" for a listing, a store or a user (App Store 1.2). Works for signed-in users; visitors get a
 * sign-in link. Blocking applies to stores (SELLER) and users (USER) only, never to a listing.
 */
export async function SafetyMenu({ report, block, back, className }: { report: SafetyTarget; block?: SafetyTarget & { type: 'SELLER' | 'USER' }; back: string; className?: string }) {
  const actor = await customerActorOrNull();
  if (!actor) {
    return (
      <p className={className ?? 'text-xs text-muted'}>
        <Link href={`/login?next=${encodeURIComponent(back)}`} className="inline-flex items-center gap-1 underline">
          <Flag className="size-3" aria-hidden /> سجّل دخولك علشان تبلّغ أو تحظر
        </Link>
      </p>
    );
  }
  const blocks = block ? await listMyBlocks(actor) : null;
  const blocked = !!block && !!blocks && (block.type === 'SELLER' ? blocks.sellerIds : blocks.userIds).includes(block.id);
  return (
    <div className={className ?? 'space-y-2 text-xs'} data-testid="safety-menu">
      <details>
        <summary className="inline-flex cursor-pointer list-none items-center gap-1 text-muted hover:text-ink">
          <Flag className="size-3.5" aria-hidden /> الإبلاغ عن {report.label}
        </summary>
        <ActionForm action={reportContentAction} className="mt-2 space-y-2 rounded-xl bg-page p-3 text-ink" successMessage="البلاغ وصلنا، وفريق اضمن هيراجعه">
          <input type="hidden" name="targetType" value={report.type} />
          <input type="hidden" name="targetId" value={report.id} />
          <input type="hidden" name="back" value={back} />
          <Select name="reason" required defaultValue="" aria-label="سبب البلاغ" className="h-9 text-xs">
            <option value="" disabled>
              اختار السبب
            </option>
            {Object.entries(CONTENT_REPORT_REASON_LABELS).map(([k, v]) => (
              <option key={k} value={k}>
                {v}
              </option>
            ))}
          </Select>
          <Textarea name="note" rows={2} maxLength={500} placeholder="تفاصيل (اختياري)" aria-label="تفاصيل البلاغ" className="text-xs" />
          <SubmitButton size="sm" variant="outline">
            ابعت البلاغ
          </SubmitButton>
        </ActionForm>
      </details>
      {block && (
        <details>
          <summary className="inline-flex cursor-pointer list-none items-center gap-1 text-muted hover:text-ink">
            <Ban className="size-3.5" aria-hidden /> {blocked ? `فك حظر ${block.label}` : `حظر ${block.label}`}
          </summary>
          <ActionForm action={blockAction} className="mt-2 space-y-2 rounded-xl bg-page p-3 text-ink">
            <input type="hidden" name="targetType" value={block.type} />
            <input type="hidden" name="targetId" value={block.id} />
            <input type="hidden" name="op" value={blocked ? 'unblock' : 'block'} />
            <input type="hidden" name="back" value={back} />
            <p className="text-muted">{blocked ? 'هيرجع يظهر لك ويقدر يراسلك.' : 'مش هتشوفه تاني، ومش هتقدر تراسله ولا يراسلك. الطلبات والصفقات الشغالة بتكمل زي ما هي.'}</p>
            <SubmitButton size="sm" variant={blocked ? 'outline' : 'danger'}>
              {blocked ? 'فك الحظر' : 'أكّد الحظر'}
            </SubmitButton>
          </ActionForm>
        </details>
      )}
    </div>
  );
}
