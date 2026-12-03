import { Flag } from 'lucide-react';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { decideSafetyReportAction, startSafetyReviewAction } from '@/app/_actions/admin';
import { reviewQueue, CONTENT_REPORT_REASON_LABELS, CONTENT_REPORT_STATUS_LABELS } from '@/server/modules/safety/service';
import { CONTENT_REPORT_STATUSES, type ContentReportStatus } from '@/server/db/schema';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Textarea } from '@/ui/form';
import { formatDate } from '@/lib/format';
import { DataTable, PageHeader, Tabs } from '@/ui/data';
import { Badge, EmptyState } from '@/ui/feedback';

export const metadata = { title: 'بلاغات الإعلانات والمستخدمين' };
const TARGET_LABELS = { PRODUCT: 'إعلان', SELLER: 'متجر', USER: 'مستخدم', QUESTION: 'سؤال منتج', ANSWER: 'رد على سؤال', LISTING: 'إعلان مبوبات' } as const;

export default async function SafetyQueue(props: PageProps<'/admin/safety'>) {
  const { actor, allowed } = await adminWith('safety.review');
  if (!allowed) return <Forbidden />;
  const sp = await props.searchParams;
  const status = (CONTENT_REPORT_STATUSES as readonly string[]).includes(String(sp.status)) ? (sp.status as ContentReportStatus) : 'NEW';
  const { items, counts } = await reviewQueue(actor, status);
  return (
    <div>
      <PageHeader title="بلاغات الإعلانات والمتاجر والمستخدمين" description="كل قرار بيتسجل في سجل التدقيق. إزالة إعلان بتوقفه، وبتحتاج صلاحية مراجعة المنتجات." />
      <Tabs active={status} tabs={CONTENT_REPORT_STATUSES.map((s) => ({ key: s, label: `${CONTENT_REPORT_STATUS_LABELS[s]} (${counts[s]})`, href: `/admin/safety?status=${s}` }))} />
      <DataTable
        rows={items}
        rowKey={(r) => r.id}
        empty={<EmptyState icon={Flag} title="مفيش بلاغات هنا" />}
        columns={[
          { key: 'type', header: 'النوع', cell: (r) => <Badge>{TARGET_LABELS[r.targetType]}</Badge> },
          { key: 'target', header: 'المبلغ عنه', cell: (r) => r.targetLabel },
          { key: 'reason', header: 'السبب', cell: (r) => <span>{CONTENT_REPORT_REASON_LABELS[r.reason]}{r.note ? <span className="block text-xs text-muted">{r.note}</span> : null}</span> },
          { key: 'by', header: 'المبلّغ', cell: (r) => r.reporterName },
          { key: 'at', header: 'التاريخ', cell: (r) => formatDate(r.createdAt) },
          {
            key: 'act',
            header: 'إجراء',
            cell: (r) =>
              r.status === 'NEW' ? (
                <ActionForm action={startSafetyReviewAction} successMessage="اتاخد للمراجعة">
                  <input type="hidden" name="reportId" value={r.id} />
                  <input type="hidden" name="back" value="/admin/safety" />
                  <SubmitButton size="sm" variant="outline">ابدأ المراجعة</SubmitButton>
                </ActionForm>
              ) : r.status === 'UNDER_REVIEW' ? (
                <ActionForm action={decideSafetyReportAction} className="space-y-2">
                  <input type="hidden" name="reportId" value={r.id} />
                  <input type="hidden" name="back" value="/admin/safety" />
                  <Textarea name="note" rows={2} required minLength={3} maxLength={500} placeholder="ملاحظة القرار" aria-label="ملاحظة القرار" className="text-xs" />
                  <div className="flex gap-2">
                    <SubmitButton size="sm" variant="danger" name="decision" value="REMOVED">إزالة</SubmitButton>
                    <SubmitButton size="sm" variant="outline" name="decision" value="REJECTED">رفض البلاغ</SubmitButton>
                  </div>
                </ActionForm>
              ) : (
                <span className="text-xs text-muted">{r.resolutionNote}</span>
              ),
          },
        ]}
      />
    </div>
  );
}
