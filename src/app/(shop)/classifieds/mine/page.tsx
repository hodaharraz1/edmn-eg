import type { Metadata } from 'next';
import Link from 'next/link';
import { myListings, pendingPhoneReveals } from '@/server/modules/classifieds/service';
import { requireCustomer } from '@/server/web/session';
import { Breadcrumbs, PageHeader } from '@/ui/data';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Badge, EmptyState, StatusChip } from '@/ui/feedback';
import { LinkButton } from '@/ui/button';
import { formatDate, formatEGP } from '@/lib/format';
import { decidePhoneAction, listingStatusAction, publishListingAction, renewListingAction } from '@/app/_actions/classifieds';

export const metadata: Metadata = { title: 'إعلاناتي', robots: { index: false } };
export const dynamic = 'force-dynamic';

/** My ads in both sections: publish a draft, renew, mark «اتباع»/«اتأجر», and answer phone-number requests. */
export default async function MyClassifiedsPage() {
  const actor = await requireCustomer('/classifieds/mine');
  const [mine, reveals] = await Promise.all([myListings(actor), pendingPhoneReveals(actor)]);
  return (
    <div className="container-page space-y-4 py-6">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'حسابي', href: '/account' }, { label: 'إعلاناتي' }]} />}
        title="إعلاناتي"
        description={`${mine.activeCount} من ${mine.max} إعلانات نشطة. الإعلان بيقعد 60 يوم، والنشر مجاني.`}
        actions={<LinkButton href="/classifieds/new">إعلان جديد</LinkButton>}
      />

      {reveals.length > 0 && (
        <section className="card space-y-2 p-4" aria-label="طلبات رقم التليفون">
          <h2 className="font-bold">طلبات رقم التليفون</h2>
          {reveals.map((r) => (
            <div key={r.id} className="flex flex-wrap items-center justify-between gap-2 border-b border-line/60 py-2 text-sm">
              <div>
                <p className="font-semibold">{r.requesterName} طلب رقمك</p>
                <p className="text-xs text-muted">{r.listingTitle} · {formatDate(r.createdAt)}</p>
              </div>
              <div className="flex gap-2">
                <ActionForm action={decidePhoneAction}>
                  <input type="hidden" name="revealId" value={r.id} />
                  <input type="hidden" name="decision" value="APPROVED" />
                  <SubmitButton size="sm">موافقة</SubmitButton>
                </ActionForm>
                <ActionForm action={decidePhoneAction}>
                  <input type="hidden" name="revealId" value={r.id} />
                  <input type="hidden" name="decision" value="DECLINED" />
                  <SubmitButton size="sm" variant="outline">رفض</SubmitButton>
                </ActionForm>
              </div>
            </div>
          ))}
          <p className="text-xs text-muted">الموافقة بتظهر رقمك للشخص ده بس، مش للزوار.</p>
        </section>
      )}

      {mine.items.length === 0 ? (
        <EmptyState title="مفيش إعلانات لسه" description="انشر أول إعلان ليك — سيارات أو عقارات." action={<LinkButton href="/classifieds/new">انشر إعلان</LinkButton>} />
      ) : (
        <ul className="space-y-3">
          {mine.items.map((l) => (
            <li key={l.id} className="card flex flex-wrap items-center justify-between gap-3 p-4">
              <div className="min-w-0 space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <StatusChip status={l.status} />
                  <Badge tone="neutral">{l.categoryLabel}</Badge>
                </div>
                <Link href={`/classifieds/listing/${l.id}`} className="block font-bold hover:underline">{l.title}</Link>
                <p className="text-sm">{formatEGP(l.pricePiasters)} · {l.governorateName} · {l.area}</p>
                <p className="text-xs text-muted">{l.expiresAt ? `بينتهي ${formatDate(l.expiresAt)}` : 'لسه ماتنشرش'}</p>
              </div>
              <div className="flex flex-wrap gap-2">
                {(l.status === 'DRAFT' || l.status === 'REJECTED') && (
                  <ActionForm action={publishListingAction}>
                    <input type="hidden" name="listingId" value={l.id} />
                    <SubmitButton size="sm">نشر</SubmitButton>
                  </ActionForm>
                )}
                {(l.status === 'ACTIVE' || l.status === 'EXPIRED') && (
                  <ActionForm action={renewListingAction}>
                    <input type="hidden" name="listingId" value={l.id} />
                    <SubmitButton size="sm" variant="outline">جدّد 60 يوم</SubmitButton>
                  </ActionForm>
                )}
                {(l.status === 'ACTIVE' || l.status === 'PENDING') && (
                  <>
                    <ActionForm action={listingStatusAction}>
                      <input type="hidden" name="listingId" value={l.id} />
                      <input type="hidden" name="op" value="SOLD" />
                      <SubmitButton size="sm" variant="secondary">اتباع</SubmitButton>
                    </ActionForm>
                    <ActionForm action={listingStatusAction}>
                      <input type="hidden" name="listingId" value={l.id} />
                      <input type="hidden" name="op" value="RENTED" />
                      <SubmitButton size="sm" variant="secondary">اتأجر</SubmitButton>
                    </ActionForm>
                  </>
                )}
                {l.status !== 'REMOVED' && l.status !== 'SOLD' && l.status !== 'RENTED' && (
                  <ActionForm action={listingStatusAction}>
                    <input type="hidden" name="listingId" value={l.id} />
                    <input type="hidden" name="op" value="REMOVED" />
                    <SubmitButton size="sm" variant="ghost">إزالة</SubmitButton>
                  </ActionForm>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
