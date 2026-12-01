import { HelpCircle, MessageSquareReply } from 'lucide-react';
import { sellerAnswerAction } from '@/app/_actions/qa';
import { formatDate } from '@/lib/format';
import { sellerInbox } from '@/server/modules/qa/service';
import { requireSellerActor } from '@/server/web/session';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader, Pagination } from '@/ui/data';
import { Badge } from '@/ui/feedback';
import { Textarea } from '@/ui/form';
import Link from '@/ui/link';

export const metadata = { title: 'أسئلة العملاء' };

function formatResponseTime(minutes: number | null): string {
  if (minutes === null) return '—';
  if (minutes < 60) return `${minutes} دقيقة`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${hours} ساعة`;
  return `${Math.round(hours / 24)} يوم`;
}

/** PKG-QA-SELLERSTATS-01: seller Q&A inbox — unanswered first, quick reply inline. */
export default async function SellerQuestionsPage(props: PageProps<'/seller/questions'>) {
  const actor = await requireSellerActor('/seller/questions');
  const sp = await props.searchParams;
  const inbox = await sellerInbox(actor, { page: typeof sp.page === 'string' ? sp.page : '1' });
  const pages = Math.max(1, Math.ceil(inbox.total / inbox.limit));
  return (
    <div className="space-y-6">
      <PageHeader
        title="أسئلة العملاء"
        description="ردّ على أسئلة العملاء عن منتجاتك. الردود السريعة بتزوّد ثقة المشتري."
        actions={
          <div className="flex items-center gap-2 text-sm">
            {inbox.pendingCount > 0 && <Badge tone="warning">{inbox.pendingCount} بانتظار ردك</Badge>}
            <span className="text-muted">متوسط أول رد: {formatResponseTime(inbox.avgFirstResponseMinutes)}</span>
          </div>
        }
      />
      {inbox.questions.length === 0 ? (
        <section className="card p-5 text-sm text-muted">مفيش أسئلة لسه. أول ما عميل يسأل عن منتج من منتجاتك هيظهر هنا.</section>
      ) : (
        <ul className="space-y-4" data-testid="seller-qa-inbox">
          {inbox.questions.map((q) => (
            <li key={q.id} className="card space-y-3 p-5">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <p className="font-semibold text-ink">{q.questionText}</p>
                  <p className="mt-1 text-xs text-muted">
                    {q.askerFirstName} · {formatDate(q.createdAt)} ·{' '}
                    <Link href={`/seller/products/${q.productId}`} className="text-brand-700 underline">
                      {q.productTitle}
                    </Link>
                  </p>
                </div>
                {!q.answered && <Badge tone="warning">بانتظار ردك</Badge>}
              </div>
              {q.answers.map((a) => (
                <p key={a.id} className="rounded-xl bg-page p-3 text-sm">
                  {a.answererType === 'SELLER' ? (
                    <span className="me-1 rounded-full bg-brand-50 px-2 py-0.5 text-[11px] font-bold text-brand-700">أنت</span>
                  ) : (
                    <span className="me-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-bold text-emerald-700">مشتري مؤكد</span>
                  )}
                  {a.answerText}
                </p>
              ))}
              <details>
                <summary className="inline-flex cursor-pointer list-none items-center gap-1 text-sm font-semibold text-brand-700">
                  <MessageSquareReply className="size-4" aria-hidden /> {q.answered ? 'ردّ تاني' : 'ردّ على السؤال'}
                </summary>
                <ActionForm action={sellerAnswerAction} className="mt-2 space-y-2" successMessage="ردك اتنشر">
                  <input type="hidden" name="questionId" value={q.id} />
                  <Textarea name="answerText" required minLength={2} maxLength={2000} rows={3} placeholder="اكتب ردك…" aria-label="ردك" />
                  <p className="text-xs text-muted">مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.</p>
                  <SubmitButton size="sm">انشر الرد</SubmitButton>
                </ActionForm>
              </details>
            </li>
          ))}
        </ul>
      )}
      {pages > 1 && <Pagination page={inbox.page} pages={pages} hrefFor={(n) => `/seller/questions?page=${n}`} />}
      <p className="text-xs text-muted">
        <HelpCircle className="me-1 inline size-3.5" aria-hidden /> الأسئلة اللي فيها أرقام أو روابط بتتوقف للمراجعة ومبتظهرش للناس.
      </p>
    </div>
  );
}
