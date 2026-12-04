import type { Metadata } from 'next';
import Link from 'next/link';
import { CLASSIFIED_CATEGORIES, CLASSIFIED_SECTIONS, SECTION_LABELS } from '@/domain/classifieds';
import { browseListings } from '@/server/modules/classifieds/service';
import { customerActorOrNull } from '@/server/web/session';
import { Breadcrumbs, PageHeader } from '@/ui/data';
import { Badge } from '@/ui/feedback';
import { formatEGP } from '@/lib/format';
import { LinkButton } from '@/ui/button';

export const metadata: Metadata = {
  title: 'المبوبات — سيارات وعقارات',
  description: 'إعلانات مبوبة للسيارات والعقارات في مصر. تواصل مع المعلن بالرسائل جوه أضمن، وشوف المكان التقريبي قبل المعاينة.',
};

export const dynamic = 'force-dynamic';

/** The classifieds hub: two sections, their sub-categories, and the newest ads in each. */
export default async function ClassifiedsHomePage() {
  const actor = await customerActorOrNull();
  const [vehicles, realEstate] = await Promise.all([
    browseListings({ userId: actor?.userId ?? null }, { section: 'vehicles', sort: 'newest', page: 1 }),
    browseListings({ userId: actor?.userId ?? null }, { section: 'real-estate', sort: 'newest', page: 1 }),
  ]);
  return (
    <div className="container-page space-y-6 py-6">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'الرئيسية', href: '/' }, { label: 'المبوبات' }]} />}
        title="المبوبات"
        description="سيارات ومركبات، وعقارات. إعلانات مبوبة — التواصل بالرسائل، والمعاينة بنفسك قبل أي فلوس."
        actions={<LinkButton href="/classifieds/new">انشر إعلان</LinkButton>}
      />
      {CLASSIFIED_SECTIONS.map((section) => {
        const list = section === 'vehicles' ? vehicles : realEstate;
        return (
          <section key={section} className="space-y-3" aria-label={SECTION_LABELS[section]}>
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h2 className="text-lg font-bold">{SECTION_LABELS[section]}</h2>
              <Link href={`/classifieds/${section}`} className="text-sm font-semibold text-brand-700 hover:underline">
                كل الإعلانات ({list.total})
              </Link>
            </div>
            <ul className="flex flex-wrap gap-2">
              {CLASSIFIED_CATEGORIES.filter((c) => c.section === section).map((c) => (
                <li key={c.slug}>
                  <Link href={`/classifieds/${section}?category=${c.slug}`} className="rounded-full border border-line bg-white px-3 py-1 text-sm hover:border-brand-200">
                    {c.label}
                  </Link>
                </li>
              ))}
            </ul>
            {list.items.length === 0 ? (
              <p className="rounded-xl bg-page p-4 text-sm text-muted">مفيش إعلانات هنا لسه. كن أول واحد ينشر.</p>
            ) : (
              <ul className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
                {list.items.slice(0, 4).map((l) => (
                  <li key={l.id} className="card overflow-hidden">
                    <Link href={`/classifieds/listing/${l.id}`} className="block">
                      {l.imageUrl ? (
                        <img src={l.imageUrl} alt={l.title} className="aspect-[4/3] w-full object-cover" loading="lazy" />
                      ) : (
                        <div className="aspect-[4/3] w-full bg-page" />
                      )}
                      <div className="space-y-1 p-3">
                        <p className="font-bold">{formatEGP(l.pricePiasters)} {l.negotiable ? <span className="text-xs font-normal text-muted">· قابل للتفاوض</span> : null}</p>
                        <p className="line-clamp-2 text-sm">{l.title}</p>
                        {l.specLine && <p className="text-xs text-muted">{l.specLine}</p>}
                        <p className="text-xs text-muted">{l.governorateName} · {l.area}</p>
                      </div>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </section>
        );
      })}
      <section className="rounded-2xl bg-page p-4 text-sm">
        <p className="font-bold">قبل أي فلوس</p>
        <p className="text-muted">متدفعش أي عربون أو فلوس قبل ما تعاين بنفسك وتتأكد من الأوراق. أضمن مش طرف في البيع ده.</p>
        <p className="mt-2 text-xs text-muted">الإعلانات مجانية. <Badge tone="neutral">مفيش دفع جوه أضمن</Badge></p>
      </section>
    </div>
  );
}
