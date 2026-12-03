import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { isDomainError } from '@/server/core/errors';
import { getListing } from '@/server/modules/classifieds/service';
import { customerActorOrNull } from '@/server/web/session';
import { Breadcrumbs } from '@/ui/data';
import { Alert, Badge, StatusChip } from '@/ui/feedback';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Field, Select, Textarea } from '@/ui/form';
import { LinkButton } from '@/ui/button';
import { formatDate, formatEGP } from '@/lib/format';
import { favoriteListingAction, messageAdvertiserAction, reportListingAction, requestPhoneAction } from '@/app/_actions/classifieds';
import { CONTENT_REPORT_REASONS, CONTENT_REPORT_REASON_LABELS } from '@/server/modules/safety/service';

export const dynamic = 'force-dynamic';

export async function generateMetadata(props: { params: Promise<{ id: string }> }): Promise<Metadata> {
  const { id } = await props.params;
  try {
    const l = await getListing(null, id);
    return { title: `${l.title} — ${formatEGP(l.pricePiasters)}`, description: l.description.slice(0, 160) };
  } catch {
    return { title: 'إعلان' };
  }
}

/**
 * The listing page: gallery, specs table, description, approximate location, advertiser and the mandatory safety
 * warning. «راسل المعلن» opens the in-app conversation; «اطلب رقم التليفون» asks the advertiser — never public.
 */
export default async function ClassifiedListingPage(props: PageProps<'/classifieds/listing/[id]'>) {
  const { id } = await props.params;
  const actor = await customerActorOrNull();
  let listing;
  try {
    listing = await getListing(actor, id);
  } catch (e) {
    if (isDomainError(e)) notFound();
    throw e;
  }
  const shareText = `${listing.title} — ${formatEGP(listing.pricePiasters)}`;
  return (
    <div className="container-page space-y-4 py-6">
      <Breadcrumbs
        items={[
          { label: 'المبوبات', href: '/classifieds' },
          { label: listing.section === 'vehicles' ? 'سيارات ومركبات' : 'عقارات', href: `/classifieds/${listing.section}` },
          { label: listing.categoryLabel, href: `/classifieds/${listing.section}?category=${listing.categorySlug}` },
          { label: listing.title },
        ]}
      />

      <div className="grid gap-4 lg:grid-cols-[1.6fr_1fr]">
        <div className="space-y-4">
          <div className="card overflow-hidden">
            {listing.images.length ? (
              <ul className="grid grid-cols-2 gap-1 sm:grid-cols-3">
                {listing.images.map((src, i) => (
                  <li key={src}>
                      <img src={src} alt={`${listing.title} — صورة ${i + 1}`} className="aspect-[4/3] w-full object-cover" loading={i === 0 ? 'eager' : 'lazy'} />
                  </li>
                ))}
              </ul>
            ) : (
              <div className="aspect-[4/3] w-full bg-page" />
            )}
          </div>

          <div className="card space-y-2 p-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h1 className="text-xl font-bold">{listing.title}</h1>
              <StatusChip status={listing.status} />
            </div>
            <p className="text-2xl font-bold">
              {formatEGP(listing.pricePiasters)} {listing.negotiable && <span className="text-sm font-normal text-muted">· قابل للتفاوض</span>}
            </p>
            <p className="text-sm text-muted">{listing.governorateName} · {listing.area}</p>
            {listing.publishedAt && <p className="text-xs text-muted">اتنشر {formatDate(listing.publishedAt)}</p>}
            <p className="whitespace-pre-line pt-2 text-sm leading-relaxed">{listing.description}</p>
          </div>

          <div className="card p-4">
            <h2 className="mb-2 font-bold">المواصفات</h2>
            <dl className="grid grid-cols-2 gap-x-4 gap-y-1 text-sm">
              {listing.specs.map((r) => (
                <div key={r.label} className="flex justify-between gap-2 border-b border-line/60 py-1">
                  <dt className="text-muted">{r.label}</dt>
                  <dd className="font-semibold">{r.value}</dd>
                </div>
              ))}
            </dl>
          </div>
        </div>

        <aside className="space-y-3">
          <div className="card space-y-2 p-4">
            <p className="font-bold">{listing.advertiser.name}</p>
            <p className="text-xs text-muted">عضو من {formatDate(listing.advertiser.memberSince)}</p>
            <p className="text-xs text-muted">المكان التقريبي: {listing.governorateName} · {listing.area}</p>
          </div>

          <Alert tone="warning" title="قبل أي فلوس">{listing.safetyWarning}</Alert>

          <div className="card space-y-2 p-4">
            {listing.mine ? (
              <div className="space-y-2">
                <p className="text-sm">ده إعلانك.</p>
                <LinkButton href="/classifieds/mine" variant="outline" size="sm">إدارة إعلاناتي</LinkButton>
              </div>
            ) : (
              <>
                <ActionForm action={messageAdvertiserAction} className="space-y-2">
                  <input type="hidden" name="listingId" value={listing.id} />
                  <SubmitButton pendingText="بنفتح المحادثة...">راسل المعلن</SubmitButton>
                </ActionForm>

                <ActionForm action={favoriteListingAction}>
                  <input type="hidden" name="listingId" value={listing.id} />
                  <input type="hidden" name="saved" value={listing.saved ? 'false' : 'true'} />
                  <SubmitButton variant="outline" pendingText="...">{listing.saved ? 'اتشال من المفضلة' : 'احفظ'}</SubmitButton>
                </ActionForm>

                {listing.phone ? (
                  <p className="rounded-lg bg-page p-2 text-sm">رقم المعلن: <span dir="ltr" className="font-bold">{listing.phone}</span></p>
                ) : listing.phoneRequest === 'PENDING' ? (
                  <p className="rounded-lg bg-page p-2 text-sm text-muted">طلبك وصل للمعلن، مستنيين موافقته.</p>
                ) : listing.phoneRequest === 'DECLINED' ? (
                  <p className="rounded-lg bg-page p-2 text-sm text-muted">المعلن رفض يظهر الرقم. تقدر تراسله من هنا.</p>
                ) : (
                  <ActionForm action={requestPhoneAction}>
                    <input type="hidden" name="listingId" value={listing.id} />
                    <SubmitButton variant="outline" pendingText="...">اطلب رقم التليفون</SubmitButton>
                  </ActionForm>
                )}

                <a
                  href={`https://wa.me/?text=${encodeURIComponent(`${shareText} — ${listing.title}`)}`}
                  target="_blank"
                  rel="noreferrer noopener"
                  className="block text-center text-sm font-semibold text-brand-700 hover:underline"
                >
                  شارك
                </a>
              </>
            )}
          </div>

          <details className="card p-4 text-sm">
            <summary className="cursor-pointer font-bold">بلّغ عن الإعلان</summary>
            <ActionForm action={reportListingAction} className="mt-2 space-y-2">
              <input type="hidden" name="listingId" value={listing.id} />
              <Field label="السبب" htmlFor="reason" required>
                <Select id="reason" name="reason" required>
                  {CONTENT_REPORT_REASONS.map((r) => (
                    <option key={r} value={r}>{CONTENT_REPORT_REASON_LABELS[r]}</option>
                  ))}
                </Select>
              </Field>
              <Field label="ملاحظة (اختياري)" htmlFor="note">
                <Textarea id="note" name="note" rows={2} maxLength={500} />
              </Field>
              <SubmitButton variant="outline" pendingText="...">إرسال البلاغ</SubmitButton>
            </ActionForm>
          </details>

          <p className="text-xs text-muted">أضمن مش طرف في البيع. <Badge tone="neutral">مفيش دفع جوه أضمن</Badge></p>
        </aside>
      </div>
    </div>
  );
}
