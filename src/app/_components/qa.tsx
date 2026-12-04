import { HelpCircle, MessageSquarePlus, Store, ThumbsUp } from 'lucide-react';
import { answerQuestionAction, askQuestionAction, voteHelpfulAction } from '@/app/_actions/qa';
import { JsonLd } from '@/app/_components/seo';
import { SafetyMenu, type SafetyTarget } from '@/app/_components/safety-menu';
import { formatDate } from '@/lib/format';
import { listProductQuestions, viewerCanAnswerOnProduct } from '@/server/modules/qa/service';
import { customerActorOrNull } from '@/server/web/session';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Textarea } from '@/ui/form';
import Link from '@/ui/link';
import type { Actor } from '@/server/core/actor';

type PublicQuestion = Awaited<ReturnType<typeof listProductQuestions>>['questions'][number];

const QA_RULE_NOTE = 'مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.';
const USED_SELLER_NOTE = 'الإجابة دي من البائع. اتأكد من صور القطعة الحقيقية ووصف العيوب.';

function HelpfulForm({ target, count, back, signedIn }: { target: { kind: 'question' | 'answer'; id: string }; count: number; back: string; signedIn: boolean }) {
  if (!signedIn) return <span className="text-xs text-muted">👍 مفيد ({count})</span>;
  return (
    <ActionForm action={voteHelpfulAction} className="inline-flex">
      <input type="hidden" name="kind" value={target.kind} />
      <input type="hidden" name="id" value={target.id} />
      <input type="hidden" name="back" value={back} />
      <SubmitButton className="inline-flex items-center gap-1 text-xs text-muted hover:text-brand-700" aria-label="مفيد">
        <ThumbsUp className="size-3.5" aria-hidden /> مفيد ({count})
      </SubmitButton>
    </ActionForm>
  );
}

function AnswerForm({ questionId, back }: { questionId: string; back: string }) {
  return (
    <details className="mt-2">
      <summary className="cursor-pointer list-none text-xs font-semibold text-brand-700">ردّ على السؤال</summary>
      <ActionForm action={answerQuestionAction} className="mt-2 space-y-2" successMessage="ردك اتنشر">
        <input type="hidden" name="questionId" value={questionId} />
        <input type="hidden" name="back" value={back} />
        <Textarea name="answerText" required minLength={2} maxLength={2000} rows={3} placeholder="اكتب ردك هنا…" aria-label="ردك" />
        <SubmitButton size="sm">انشر الرد</SubmitButton>
      </ActionForm>
    </details>
  );
}

export function QaList({ questions, back, signedIn, canAnswer, isUsed }: { questions: PublicQuestion[]; back: string; signedIn: boolean; canAnswer: 'SELLER' | 'VERIFIED_BUYER' | null; isUsed: boolean }) {
  return (
    <ul className="space-y-5" data-testid="qa-list">
      {questions.map((q) => (
        <li key={q.id} className="border-b border-line pb-5 last:border-0">
          <div className="flex items-start justify-between gap-3">
            <div>
              <p className="font-semibold text-ink">{q.questionText}</p>
              <p className="mt-1 text-xs text-muted">
                {q.askerFirstName} · {formatDate(q.createdAt)}
              </p>
            </div>
            <SafetyMenu report={{ type: 'QUESTION' as SafetyTarget['type'], id: q.id, label: 'السؤال ده' }} back={back} />
          </div>
          <div className="mt-2 flex items-center gap-3">
            <HelpfulForm target={{ kind: 'question', id: q.id }} count={q.helpfulCount} back={back} signedIn={signedIn} />
          </div>
          {q.answers.length > 0 && (
            <ul className="mt-3 space-y-3 rounded-xl bg-page p-3">
              {q.answers.map((a) => (
                <li key={a.id}>
                  <p className="text-sm">
                    {a.answererType === 'SELLER' ? (
                      <span className="me-1 inline-flex items-center gap-1 rounded-full bg-brand-50 px-2 py-0.5 text-[11px] font-bold text-brand-700">
                        <Store className="size-3" aria-hidden /> البائع
                      </span>
                    ) : (
                      <span className="me-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-bold text-emerald-700">مشتري مؤكد</span>
                    )}
                    {a.answerText}
                  </p>
                  {isUsed && a.answererType === 'SELLER' && <p className="mt-1 text-[11px] text-muted">{USED_SELLER_NOTE}</p>}
                  <div className="mt-1 flex items-center gap-3 text-xs text-muted">
                    <span>
                      {a.answererFirstName} · {formatDate(a.createdAt)}
                    </span>
                    <HelpfulForm target={{ kind: 'answer', id: a.id }} count={a.helpfulCount} back={back} signedIn={signedIn} />
                    <SafetyMenu report={{ type: 'ANSWER' as SafetyTarget['type'], id: a.id, label: 'الرد ده' }} back={back} />
                  </div>
                </li>
              ))}
            </ul>
          )}
          {canAnswer && <AnswerForm questionId={q.id} back={back} />}
        </li>
      ))}
    </ul>
  );
}

/** Product page section: top questions, the ask form, and a link to the full list. */
export async function ProductQaSection({ productId, slug, isUsed }: { productId: string; slug: string; isUsed: boolean }) {
  const back = `/product/${slug}`;
  const viewer = (await customerActorOrNull()) ?? ({ type: 'ANONYMOUS', userId: null, permissions: new Set() } as Actor);
  const [qa, canAnswer] = await Promise.all([listProductQuestions(productId, viewer), viewer.userId ? viewerCanAnswerOnProduct(viewer, productId) : null]);
  const top = qa.questions.slice(0, 3);
  const faq = qaFaqJsonLd(qa.questions);
  return (
    <section id="qa" aria-labelledby="qa-title" className="card space-y-4 p-5" data-testid="product-qa">
      {faq && <JsonLd data={faq} />}
      <div className="flex items-center justify-between gap-3">
        <h2 id="qa-title" className="flex items-center gap-2 text-lg font-bold text-brand-950">
          <HelpCircle className="size-5" aria-hidden /> أسئلة وأجوبة ({qa.total})
        </h2>
        {qa.total > top.length && (
          <Link href={`/product/${slug}/questions`} className="text-sm font-semibold text-brand-700 underline">
            شوف كل الأسئلة ({qa.total})
          </Link>
        )}
      </div>
      {qa.total > 0 && qa.total <= top.length && (
        <p className="text-xs">
          <Link href={`/product/${slug}/questions`} className="text-brand-700 underline">
            شوف كل الأسئلة ({qa.total})
          </Link>
        </p>
      )}
      {top.length === 0 ? <p className="text-sm text-muted">لسه محدش سأل. اسأل أول سؤال.</p> : <QaList questions={top} back={back} signedIn={!!viewer.userId} canAnswer={canAnswer} isUsed={isUsed} />}
      {viewer.userId ? (
        <ActionForm action={askQuestionAction} className="space-y-2 border-t border-line pt-4" successMessage="سؤالك اتنشر">
          <input type="hidden" name="productId" value={productId} />
          <input type="hidden" name="back" value={back} />
          <Textarea name="questionText" required minLength={3} maxLength={1000} rows={2} placeholder="اسأل البائع عن المنتج…" aria-label="سؤالك" />
          <p className="text-xs text-muted">{QA_RULE_NOTE}</p>
          <SubmitButton size="sm" className="inline-flex items-center gap-1">
            <MessageSquarePlus className="size-4" aria-hidden /> اسأل
          </SubmitButton>
        </ActionForm>
      ) : (
        <p className="border-t border-line pt-4 text-sm">
          <Link href={`/login?next=${encodeURIComponent(back)}`} className="font-semibold text-brand-700 underline">
            سجّل دخولك علشان تسأل
          </Link>{' '}
          <span className="text-xs text-muted">{QA_RULE_NOTE}</span>
        </p>
      )}
    </section>
  );
}

/** FAQPage JSON-LD from the first answered questions — first names only, same data the page shows. */
export function qaFaqJsonLd(questions: PublicQuestion[]) {
  const answered = questions.filter((q) => q.answers.length > 0).slice(0, 10);
  if (!answered.length) return null;
  return {
    '@context': 'https://schema.org',
    '@type': 'FAQPage',
    mainEntity: answered.map((q) => ({
      '@type': 'Question',
      name: q.questionText,
      acceptedAnswer: { '@type': 'Answer', text: q.answers[0]!.answerText },
    })),
  };
}
