import type { Metadata } from 'next';
import Link from 'next/link';
import { pendingReviewCount, reviewQueue } from '@/server/modules/classifieds/service';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { Breadcrumbs, PageHeader, Tabs } from '@/ui/data';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Field, Input } from '@/ui/form';
import { Badge, EmptyState } from '@/ui/feedback';
import { formatDate, formatEGP } from '@/lib/format';
import { adminDecideListingAction } from '@/app/_actions/classifieds';

export const metadata: Metadata = { title: 'إعلانات للمراجعة', robots: { index: false } };
export const dynamic = 'force-dynamic';

/** «إعلانات للمراجعة»: staff decision on held classified ads. Needs `safety.review`; every decision is audited. */
export default async function AdminClassifiedsPage(props: PageProps<'/admin/classifieds'>) {
  const { actor, allowed } = await adminWith('safety.review');
  if (!allowed) return <Forbidden />;
  const sp = await props.searchParams;
  const status = ['PENDING', 'ACTIVE', 'REJECTED'].includes(String(sp.status)) ? (String(sp.status) as 'PENDING' | 'ACTIVE' | 'REJECTED') : 'PENDING';
  const [items, pending] = await Promise.all([reviewQueue(actor, status), pendingReviewCount(actor)]);
  return (
    <div className="space-y-4">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'الإدارة', href: '/admin' }, { label: 'إعلانات للمراجعة' }]} />}
        title="إعلانات للمراجعة"
        description="أول إعلان لأي مستخدم بيتوقف هنا، وأي إعلان الفلاتر مسكته. كل قرار بيتسجل في سجل التدقيق."
      />
      <Tabs
        active={status}
        tabs={[
          { key: 'PENDING', label: `للمراجعة (${pending})`, href: '/admin/classifieds?status=PENDING' },
          { key: 'ACTIVE', label: 'منشورة', href: '/admin/classifieds?status=ACTIVE' },
          { key: 'REJECTED', label: 'مرفوضة', href: '/admin/classifieds?status=REJECTED' },
        ]}
      />
      {items.length === 0 ? (
        <EmptyState title="مفيش إعلانات هنا" />
      ) : (
        <ul className="space-y-3">
          {items.map((l) => (
            <li key={l.id} className="card space-y-2 p-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <p className="font-bold">{l.title}</p>
                  <p className="text-xs text-muted">{l.categoryLabel} · {l.governorateName} · {l.area} · {formatEGP(l.pricePiasters)}</p>
                </div>
                <Badge tone="neutral">{l.advertiserName}</Badge>
              </div>
              <p className="whitespace-pre-line text-sm">{l.description}</p>
              <p className="text-xs text-muted">اتقدم {formatDate(l.createdAt)} · <Link href={`/classifieds/listing/${l.id}`} className="text-brand-700 hover:underline">شوف الإعلان</Link></p>
              {l.status === 'PENDING' ? (
                <div className="flex flex-wrap items-end gap-2">
                  <ActionForm action={adminDecideListingAction}>
                    <input type="hidden" name="listingId" value={l.id} />
                    <input type="hidden" name="decision" value="PUBLISH" />
                    <SubmitButton size="sm">نشر</SubmitButton>
                  </ActionForm>
                  <ActionForm action={adminDecideListingAction} className="flex items-end gap-2">
                    <input type="hidden" name="listingId" value={l.id} />
                    <input type="hidden" name="decision" value="REJECT" />
                    <Field label="سبب الرفض" htmlFor={`reason-${l.id}`} required>
                      <Input id={`reason-${l.id}`} name="reason" required maxLength={500} />
                    </Field>
                    <SubmitButton size="sm" variant="outline">رفض</SubmitButton>
                  </ActionForm>
                </div>
              ) : (
                <p className="text-xs text-muted">{l.rejectionReason ? `سبب الرفض: ${l.rejectionReason}` : null}</p>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
