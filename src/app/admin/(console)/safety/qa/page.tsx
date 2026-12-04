import { ShieldQuestion } from 'lucide-react';
import { moderateQaAction } from '@/app/_actions/qa';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { formatDate } from '@/lib/format';
import { adminHeldQueue } from '@/server/modules/qa/service';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { DataTable, PageHeader, Pagination } from '@/ui/data';
import { Badge, EmptyState } from '@/ui/feedback';
import { Textarea } from '@/ui/form';

export const metadata = { title: 'مراجعة الأسئلة والردود الموقوفة' };

/** PKG-QA-SELLERSTATS-01: held Q&A (phone/link/off-platform filter hits) — publish, reject or hide with a mandatory reason. */
export default async function SafetyQaQueue(props: PageProps<'/admin/safety/qa'>) {
  const { actor, allowed } = await adminWith('safety.review');
  if (!allowed) return <Forbidden />;
  const sp = await props.searchParams;
  const queue = await adminHeldQueue(actor, { page: typeof sp.page === 'string' ? sp.page : '1' });
  const pages = Math.max(1, Math.ceil(queue.items.length / queue.limit));
  return (
    <div>
      <PageHeader title="الأسئلة والردود الموقوفة" description="الفلتر أوقف دول بسبب رقم أو لينك أو كلمة تواصل خارجي. انشر اللي سليم وارفض اللي مخالف — القرار بيتسجل بسبب إجباري." />
      <DataTable
        rows={queue.items}
        rowKey={(r) => `${r.kind}:${r.id}`}
        empty={<EmptyState icon={ShieldQuestion} title="مفيش عناصر موقوفة" />}
        columns={[
          { key: 'kind', header: 'النوع', cell: (r) => <Badge tone={r.kind === 'QUESTION' ? 'warning' : 'neutral'}>{r.kind === 'QUESTION' ? 'سؤال' : 'رد'}</Badge> },
          { key: 'text', header: 'النص', cell: (r) => <span className="whitespace-pre-wrap">{r.text}</span> },
          { key: 'reason', header: 'سبب الإيقاف', cell: (r) => <span className="text-xs">{r.holdReason}</span> },
          { key: 'product', header: 'المنتج', cell: (r) => r.productTitle },
          { key: 'by', header: 'الكاتب', cell: (r) => r.authorFirstName },
          { key: 'at', header: 'التاريخ', cell: (r) => formatDate(r.createdAt) },
          {
            key: 'act',
            header: 'القرار',
            cell: (r) => (
              <ActionForm action={moderateQaAction} className="space-y-2">
                <input type="hidden" name="kind" value={r.kind === 'ANSWER' ? 'answer' : 'question'} />
                <input type="hidden" name="id" value={r.id} />
                <Textarea name="reason" rows={2} required minLength={3} maxLength={500} placeholder="سبب القرار (إجباري)" aria-label="سبب القرار" className="text-xs" />
                <div className="flex gap-2">
                  <SubmitButton size="sm" name="decision" value="PUBLISH">انشر</SubmitButton>
                  <SubmitButton size="sm" variant="danger" name="decision" value="REJECT">ارفض</SubmitButton>
                  <SubmitButton size="sm" variant="outline" name="decision" value="HIDE">اخفِ</SubmitButton>
                </div>
              </ActionForm>
            ),
          },
        ]}
      />
      {pages > 1 && <Pagination page={queue.page} pages={pages} hrefFor={(n) => `/admin/safety/qa?page=${n}`} />}
    </div>
  );
}
