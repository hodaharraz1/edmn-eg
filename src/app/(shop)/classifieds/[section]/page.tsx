import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import {
  CLASSIFIED_CATEGORIES,
  CLASSIFIED_SECTIONS,
  CLASSIFIED_SORTS,
  CLASSIFIED_SORT_LABELS,
  FINISHINGS,
  FINISHING_LABELS,
  FUEL_LABELS,
  FUEL_TYPES,
  LISTING_KINDS,
  LISTING_KIND_LABELS,
  PROPERTY_TYPES,
  PROPERTY_TYPE_LABELS,
  SECTION_LABELS,
  TRANSMISSIONS,
  TRANSMISSION_LABELS,
  VEHICLE_BRANDS,
  VEHICLE_BRAND_LABELS,
  type ClassifiedSection,
  type ClassifiedSort,
} from '@/domain/classifieds';
import { publicGovernorates } from '@/server/modules/catalog/public-read';
import { browseListings } from '@/server/modules/classifieds/service';
import { customerActorOrNull } from '@/server/web/session';
import { Breadcrumbs, PageHeader, Pagination } from '@/ui/data';
import { EmptyState } from '@/ui/feedback';
import { formatEGP } from '@/lib/format';
import { Button, LinkButton } from '@/ui/button';

export const dynamic = 'force-dynamic';

export async function generateMetadata(props: { params: Promise<{ section: string }> }): Promise<Metadata> {
  const { section } = await props.params;
  const label = (CLASSIFIED_SECTIONS as readonly string[]).includes(section) ? SECTION_LABELS[section as ClassifiedSection] : 'المبوبات';
  return { title: `${label} — إعلانات مبوبة`, description: `إعلانات ${label} في مصر: فلترة بالسعر والمكان والمواصفات، وتواصل مباشر مع المعلن.` };
}

const s = (v: unknown, max = 60) => (typeof v === 'string' ? v.slice(0, max) : '');
const n = (v: unknown) => {
  const x = Number(v);
  return Number.isFinite(x) ? x : undefined;
};

/**
 * PKG-QA-FIXES-03: the price inputs are in pounds (ج.م), because that is what a buyer types.
 * The service filters `price_piasters`, so convert at this boundary only — the stored value and
 * the API stay in piasters, and the app's own filter already works this way.
 */
const toPiasters = (v: unknown) => {
  const pounds = n(v);
  return pounds === undefined ? undefined : Math.round(pounds * 100);
};

/** Section browse page: per-section filters, sub-category chips and الأحدث/الأرخص/الأغلى. */
export default async function ClassifiedsSectionPage(props: PageProps<'/classifieds/[section]'>) {
  const { section } = await props.params;
  if (!(CLASSIFIED_SECTIONS as readonly string[]).includes(section)) notFound();
  const sec = section as ClassifiedSection;
  const sp = await props.searchParams;
  const sort = (CLASSIFIED_SORTS as readonly string[]).includes(String(sp.sort)) ? (String(sp.sort) as ClassifiedSort) : 'newest';
  const filters = {
    section: sec,
    categorySlug: s(sp.category, 40) || undefined,
    governorateId: n(sp.gov),
    area: s(sp.area, 100) || undefined,
    priceMin: toPiasters(sp.priceMin),
    priceMax: toPiasters(sp.priceMax),
    brand: s(sp.brand, 30) || undefined,
    model: s(sp.model, 60) || undefined,
    yearFrom: n(sp.yearFrom),
    yearTo: n(sp.yearTo),
    mileageMax: n(sp.mileageMax),
    transmission: s(sp.transmission, 20) || undefined,
    fuel: s(sp.fuel, 20) || undefined,
    listingKind: sp.kind === 'SALE' || sp.kind === 'RENT' ? (sp.kind as 'SALE' | 'RENT') : undefined,
    propertyType: s(sp.type, 30) || undefined,
    areaSqmMin: n(sp.areaSqmMin),
    areaSqmMax: n(sp.areaSqmMax),
    roomsMin: n(sp.roomsMin),
    finishing: s(sp.finishing, 30) || undefined,
    sort,
    page: n(sp.page) ?? 1,
  };
  const actor = await customerActorOrNull();
  const [res, govs] = await Promise.all([browseListings({ userId: actor?.userId ?? null }, filters), publicGovernorates()]);
  const qs = (extra: Record<string, string | number | undefined>) => {
    const p = new URLSearchParams();
    for (const [k, v] of Object.entries({ ...sp, ...extra })) if (v !== undefined && v !== '') p.set(k, String(v));
    return `/classifieds/${sec}?${p.toString()}`;
  };

  return (
    <div className="container-page space-y-4 py-6">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'المبوبات', href: '/classifieds' }, { label: SECTION_LABELS[sec] }]} />}
        title={SECTION_LABELS[sec]}
        description="إعلانات مبوبة — التواصل بالرسائل. متدفعش أي عربون قبل المعاينة."
        actions={<LinkButton href={`/classifieds/new?section=${sec}`}>انشر إعلان</LinkButton>}
      />

      <ul className="flex flex-wrap gap-2">
        <li>
          <Link href={qs({ category: undefined, page: 1 })} className={!filters.categorySlug ? 'rounded-full bg-brand-700 px-3 py-1 text-sm text-white' : 'rounded-full border border-line bg-white px-3 py-1 text-sm'}>
            الكل
          </Link>
        </li>
        {CLASSIFIED_CATEGORIES.filter((c) => c.section === sec).map((c) => (
          <li key={c.slug}>
            <Link href={qs({ category: c.slug, page: 1 })} className={filters.categorySlug === c.slug ? 'rounded-full bg-brand-700 px-3 py-1 text-sm text-white' : 'rounded-full border border-line bg-white px-3 py-1 text-sm'}>
              {c.label}
            </Link>
          </li>
        ))}
      </ul>

      <form method="get" className="card grid gap-2 p-3 sm:grid-cols-3 lg:grid-cols-4" aria-label="فلترة الإعلانات">
        <input type="hidden" name="category" value={filters.categorySlug ?? ''} />
        {sec === 'vehicles' ? (
          <>
            <select name="brand" defaultValue={filters.brand ?? ''} aria-label="الماركة" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">كل الماركات</option>
              {VEHICLE_BRANDS.map((b) => (
                <option key={b} value={b}>{VEHICLE_BRAND_LABELS[b]}</option>
              ))}
            </select>
            <input name="model" defaultValue={filters.model ?? ''} placeholder="الموديل" aria-label="الموديل" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <input name="yearFrom" defaultValue={filters.yearFrom ?? ''} inputMode="numeric" placeholder="سنة من" aria-label="سنة من" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <input name="yearTo" defaultValue={filters.yearTo ?? ''} inputMode="numeric" placeholder="سنة لحد" aria-label="سنة لحد" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <input name="mileageMax" defaultValue={filters.mileageMax ?? ''} inputMode="numeric" placeholder="أقصى كيلومترات" aria-label="أقصى كيلومترات" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <select name="transmission" defaultValue={filters.transmission ?? ''} aria-label="ناقل الحركة" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">ناقل الحركة</option>
              {TRANSMISSIONS.map((t) => (
                <option key={t} value={t}>{TRANSMISSION_LABELS[t]}</option>
              ))}
            </select>
            <select name="fuel" defaultValue={filters.fuel ?? ''} aria-label="الوقود" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">الوقود</option>
              {FUEL_TYPES.map((f) => (
                <option key={f} value={f}>{FUEL_LABELS[f]}</option>
              ))}
            </select>
          </>
        ) : (
          <>
            <select name="kind" defaultValue={filters.listingKind ?? ''} aria-label="بيع أو إيجار" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">بيع أو إيجار</option>
              {LISTING_KINDS.map((k) => (
                <option key={k} value={k}>{LISTING_KIND_LABELS[k]}</option>
              ))}
            </select>
            <select name="type" defaultValue={filters.propertyType ?? ''} aria-label="نوع العقار" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">كل الأنواع</option>
              {PROPERTY_TYPES.map((p) => (
                <option key={p} value={p}>{PROPERTY_TYPE_LABELS[p]}</option>
              ))}
            </select>
            <input name="areaSqmMin" defaultValue={filters.areaSqmMin ?? ''} inputMode="numeric" placeholder="مساحة من" aria-label="مساحة من" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <input name="areaSqmMax" defaultValue={filters.areaSqmMax ?? ''} inputMode="numeric" placeholder="مساحة لحد" aria-label="مساحة لحد" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <input name="roomsMin" defaultValue={filters.roomsMin ?? ''} inputMode="numeric" placeholder="أقل عدد غرف" aria-label="أقل عدد غرف" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
            <select name="finishing" defaultValue={filters.finishing ?? ''} aria-label="التشطيب" className="rounded-lg border border-line px-2 py-1.5 text-sm">
              <option value="">التشطيب</option>
              {FINISHINGS.map((f) => (
                <option key={f} value={f}>{FINISHING_LABELS[f]}</option>
              ))}
            </select>
          </>
        )}
        <input name="priceMin" defaultValue={filters.priceMin != null ? filters.priceMin / 100 : ''} inputMode="numeric" placeholder="سعر من (ج.م)" aria-label="سعر من" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
        <input name="priceMax" defaultValue={filters.priceMax != null ? filters.priceMax / 100 : ''} inputMode="numeric" placeholder="سعر لحد (ج.م)" aria-label="سعر لحد" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
        <select name="gov" defaultValue={filters.governorateId ?? ''} aria-label="المحافظة" className="rounded-lg border border-line px-2 py-1.5 text-sm">
          <option value="">كل المحافظات</option>
          {govs.map((g) => (
            <option key={g.id} value={g.id}>{g.nameAr}</option>
          ))}
        </select>
        <input name="area" defaultValue={filters.area ?? ''} placeholder="المنطقة" aria-label="المنطقة" className="rounded-lg border border-line px-2 py-1.5 text-sm" />
        <select name="sort" defaultValue={sort} aria-label="الترتيب" className="rounded-lg border border-line px-2 py-1.5 text-sm">
          {CLASSIFIED_SORTS.map((x) => (
            <option key={x} value={x}>{CLASSIFIED_SORT_LABELS[x]}</option>
          ))}
        </select>
        <div className="flex gap-2">
          <Button type="submit" size="sm">فلتر</Button>
          <Link href={`/classifieds/${sec}`} className="self-center text-xs text-muted hover:underline">مسح</Link>
        </div>
      </form>

      {res.items.length === 0 ? (
        <EmptyState title="مفيش إعلانات مطابقة" description="جرّب فلتر أوسع، أو انشر إعلانك الأول." />
      ) : (
        <ul className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {res.items.map((l) => (
            <li key={l.id} className="card overflow-hidden">
              <Link href={`/classifieds/listing/${l.id}`} className="block">
                {l.imageUrl ? (
                  <img src={l.imageUrl} alt={l.title} className="aspect-[4/3] w-full object-cover" loading="lazy" />
                ) : (
                  <div className="aspect-[4/3] w-full bg-page" />
                )}
                <div className="space-y-1 p-3">
                  <p className="font-bold">{formatEGP(l.pricePiasters)}{l.negotiable ? <span className="text-xs font-normal text-muted"> · قابل للتفاوض</span> : null}</p>
                  <p className="line-clamp-2 text-sm">{l.title}</p>
                  {l.specLine && <p className="text-xs text-muted">{l.specLine}</p>}
                  <p className="text-xs text-muted">{l.categoryLabel} · {l.governorateName} · {l.area}</p>
                </div>
              </Link>
            </li>
          ))}
        </ul>
      )}

      {res.total > res.limit && (
        <Pagination page={res.page} pages={Math.ceil(res.total / res.limit)} hrefFor={(p) => qs({ page: p })} />
      )}
    </div>
  );
}
