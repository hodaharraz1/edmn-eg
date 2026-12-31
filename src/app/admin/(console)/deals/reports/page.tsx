import { desc, eq, inArray } from 'drizzle-orm';
import Link from '@/ui/link';
import { dealHoldAction, dealReportAction } from '@/app/_actions/admin';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { db } from '@/server/db/client';
import { dealReports, externalDeals, users } from '@/server/db/schema';
import { formatDate } from '@/lib/format';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { DataTable, PageHeader, Tabs } from '@/ui/data';
import { Alert, EmptyState, StatusChip } from '@/ui/feedback';
import { Flag } from 'lucide-react';
import { Field, Input, Textarea } from '@/ui/form';

export const metadata = { title: 'بلاغات الصفقات — SAFE-DEALS' };

const REASON: Record<string, string> = { NOT_AS_DESCRIBED: 'مش زي المتفق عليه', NO_DELIVERY: 'مفيش تسليم', ABUSE: 'إساءة', FRAUD: 'اشتباه نصب', OTHER: 'تاني' };
const TABS = [
  { key: 'OPEN', label: 'مفتوحة', href: '/admin/deals/reports' },
  { key: 'REVIEWED', label: 'ات راجعتها', href: '/admin/deals/reports?status=REVIEWED' },
  { key: 'CLOSED', label: 'مقفولة', href: '/admin/deals/reports?status=CLOSED' },
];

/**
 * SAFE-DEALS reports queue. Closing a report is a record decision; freezing the deal is a separate
 * audited action (setDealFinancialHold) that immediately blocks any release. Neither moves money.
 */
export default async function DealReports(props: PageProps<'/admin/deals/reports'>) {
  const { allowed } = await adminWith('deals.manage');
  if (!allowed) return <Forbidden />;
  const sp = await props.searchParams;
  const status = sp.status === 'REVIEWED' || sp.status === 'CLOSED' ? sp.status : 'OPEN';
  const typeFilter = sp.type === 'SERVICE' || sp.type === 'ADVANCE' || sp.type === 'PRODUCT' ? sp.type : null;
  const rows = await db
    .select({ r: dealReports, d: externalDeals, reporter: users.fullName })
    .from(dealReports)
    .innerJoin(externalDeals, eq(externalDeals.id, dealReports.dealId))
    .innerJoin(users, eq(users.id, dealReports.reporterUserId))
    .where(inArray(dealReports.status, [status]))
    .orderBy(desc(dealReports.createdAt))
    .limit(200);
  const list = typeFilter ? rows.filter((x) => x.d.dealType === typeFilter) : rows;
  return (
    <div className="space-y-4">
      <PageHeader title="بلاغات الصفقات" description="بلاغات الأطراف على صفقات SAFE-DEALS. البلاغ بيسجل للمراجعة، والتجميد قرار منفصل ومُدقّق." />
      <Tabs active={status} tabs={TABS} />
      <nav aria-label="فلتر النوع" className="flex flex-wrap gap-2 text-sm">
        {[{ key: '', label: 'الكل' }, { key: 'SERVICE', label: 'خدمة' }, { key: 'ADVANCE', label: 'دفعة مقدمة' }, { key: 'PRODUCT', label: 'منتج' }].map((f) => {
          const active = (typeFilter ?? '') === f.key;
          const href = `/admin/deals/reports?status=${status}${f.key ? `&type=${f.key}` : ''}`;
          return (
            <Link key={f.key || 'all'} href={href} className={`rounded-full border px-3 py-1.5 font-semibold ${active ? 'border-brand-500 bg-brand-50 text-brand-950' : 'border-line text-muted'}`}>
              {f.label}
            </Link>
          );
        })}
      </nav>
      <Alert tone="info">«جمّد الصفقة» بيستخدم setDealFinancialHold بنفس الصلاحية والتأكيد، وبيمنع أي إتاحة لحد ما يتفك.</Alert>
      <DataTable
        rows={list}
        rowKey={(x) => x.r.id}
        empty={<EmptyState icon={Flag} title="مفيش بلاغات" />}
        columns={[
          { key: 'd', header: 'الصفقة', cell: (x) => <Link className="font-semibold text-brand-700" href={`/admin/deals/${x.d.id}`}>#{x.d.number}</Link> },
          { key: 't', header: 'النوع', cell: (x) => x.d.dealType },
          { key: 'who', header: 'المُبلّغ', cell: (x) => x.reporter },
          { key: 'why', header: 'السبب', cell: (x) => REASON[x.r.reason] ?? x.r.reason },
          { key: 'note', header: 'التفاصيل', cell: (x) => <span className="text-xs">{x.r.note ?? '—'}</span> },
          { key: 'at', header: 'التاريخ', cell: (x) => formatDate(x.r.createdAt, true) },
          { key: 'st', header: 'الحالة', cell: (x) => <StatusChip status={x.r.status} /> },
          {
            key: 'act',
            header: 'إجراء',
            cell: (x) => (
              <div className="space-y-2">
                <ActionForm action={dealReportAction} className="flex flex-wrap items-end gap-1">
                  <input type="hidden" name="reportId" value={x.r.id} />
                  <input type="hidden" name="action" value="CLOSED" />
                  <input type="hidden" name="back" value={`/admin/deals/reports?status=${status}`} />
                  <Input name="note" required minLength={3} placeholder="ملاحظة الإغلاق" className="w-40" aria-label="ملاحظة" />
                  <SubmitButton size="sm" variant="outline">إغلاق</SubmitButton>
                </ActionForm>
                <ActionForm action={dealHoldAction} className="flex flex-wrap items-end gap-1">
                  <input type="hidden" name="dealId" value={x.d.id} />
                  <input type="hidden" name="hold" value="true" />
                  <input type="hidden" name="back" value={`/admin/deals/reports?status=${status}`} />
                  <Field label="سبب التجميد" htmlFor={`hold-${x.r.id}`} required>
                    <Textarea id={`hold-${x.r.id}`} name="reason" rows={1} required minLength={3} />
                  </Field>
                  <SubmitButton size="sm" variant="outline">جمّد الصفقة</SubmitButton>
                </ActionForm>
              </div>
            ),
          },
        ]}
      />
    </div>
  );
}
