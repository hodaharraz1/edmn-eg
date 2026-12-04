import Link from '@/ui/link';
import { HelpCircle } from 'lucide-react';
import { myQuestions } from '@/server/modules/qa/service';
import { requireCustomer } from '@/server/web/session';
import { formatDate } from '@/lib/format';
import { PageHeader } from '@/ui/data';
import { Badge, EmptyState } from '@/ui/feedback';

export const metadata = { title: 'أسئلتي' };

/**
 * PKG-WEB-PARITY-01 row 58: «أسئلتي» — mirrors the app's MyQuestionsScreen (/account/questions):
 * the customer's own product questions with their moderation state, from the same myQuestions
 * source the app uses.
 */
export default async function MyQuestionsPage() {
  const actor = await requireCustomer('/account/questions');
  const { questions } = await myQuestions(actor);
  return (
    <div className="space-y-4">
      <PageHeader title="أسئلتي" description="الأسئلة اللي سألتها على المنتجات وحالة مراجعتها." />
      {questions.length === 0 ? (
        <EmptyState icon={HelpCircle} title="لسه مفيش أسئلة" description="اسأل عن أي منتج من صفحته وهتلاقي سؤالك هنا." />
      ) : (
        <ul className="space-y-2">
          {questions.map((q) => (
            <li key={q.id}>
              <Link href={`/product/${q.slug}/questions`} className="card block p-3 hover:bg-page">
                <span className="flex items-start justify-between gap-2">
                  <span className="text-sm font-semibold text-brand-950">{q.questionText}</span>
                  {q.status === 'PENDING' && <Badge tone="warning">قيد المراجعة</Badge>}
                  {q.status === 'REJECTED' && <Badge tone="danger">مرفوض</Badge>}
                </span>
                <span className="mt-1 block text-xs text-muted">{q.productTitle} · {formatDate(new Date(q.createdAt), true)}</span>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
