import { and, asc, desc, eq, inArray, lte, ne, or, sql } from 'drizzle-orm';
import {
  CLASSIFIED_SECTIONS,
  CLASSIFIED_SAFETY_WARNING,
  cardSpecLine,
  categoryListingKind,
  categoryOf,
  specRows,
  specSchemaFor,
  type ClassifiedSection,
  type ClassifiedSort,
} from '@/domain/classifieds';
import { audit } from '@/server/audit/audit';
import { enforce } from '@/server/auth/rate-limit';
import { hasPermission, requireUser, type Actor } from '@/server/core/actor';
import { encryptJson } from '@/server/core/crypto';
import { conflict, forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import {
  CLASSIFIED_LISTING_DAYS,
  CLASSIFIED_MAX_ACTIVE_PER_USER,
  classifiedFavorites,
  classifiedListingImages,
  classifiedListings,
  classifiedPhoneReveals,
  files,
  governorates,
  userBlocks,
  users,
  type ClassifiedStatus,
} from '@/server/db/schema';
import { pageOf } from '@/server/modules/_shared';
import { publicMediaUrl } from '@/server/modules/catalog/public-read';
import { notify } from '@/server/modules/notifications/notify';
import { qaFilter } from '@/server/modules/qa/filters';
import { fileReport } from '@/server/modules/safety/service';
import { storeUpload } from '@/server/storage/uploads';

/**
 * PKG-CLASSIFIEDS-01: classified ads (vehicles + real estate).
 *
 * Hard rules enforced here:
 *  - a classified ad is NOT a catalog product: no cart line, no checkout, no payment, no protected deal. Nothing in
 *    this module imports money, orders, ledger, deals or shipments — there is nothing to pay and nothing to protect;
 *  - publishing needs a verified phone number and is free; 5 live ads per user across both sections;
 *  - the first listing of every user is reviewed by hand, and the product Q&A filters (numbers, links, WhatsApp) hold
 *    any later ad that trips them;
 *  - the advertiser's phone number is never public: a visitor asks, the advertiser approves in the conversation;
 *  - the exact map pin is encrypted at rest and never returned — visitors see the governorate and the area only.
 */

const LIMITS = { listingsPerDay: 10, favoritesPerHour: 120, revealsPerHour: 20 };
export const CLASSIFIED_IMAGES_MIN = 3;
export const CLASSIFIED_IMAGES_MAX = 20;

export interface ListingImageInput {
  data: Buffer;
  name: string;
}

export interface ListingInput {
  section: ClassifiedSection;
  categorySlug: string;
  title: string;
  description: string;
  pricePiasters: number;
  negotiable: boolean;
  governorateId: number;
  area: string;
  /** Raw specification object from the wizard; validated against the section's schema. */
  specs: unknown;
  /** Optional approximate pin: { lat, lng }; stored encrypted, never returned. */
  lat?: number | null;
  lng?: number | null;
}

/* ───────────────────────── Shapes ───────────────────────── */

export interface ListingCard {
  id: string;
  section: ClassifiedSection;
  categorySlug: string;
  categoryLabel: string;
  title: string;
  pricePiasters: number;
  negotiable: boolean;
  specLine: string;
  area: string;
  governorateName: string;
  imageUrl: string | null;
  publishedAt: string | null;
  status: ClassifiedStatus;
}

export interface ListingDetail extends ListingCard {
  description: string;
  specs: { label: string; value: string }[];
  images: string[];
  advertiser: { name: string; memberSince: string };
  /** The advertiser's own view (edit/renew/mark sold) — never true for a visitor. */
  mine: boolean;
  /** Whether this viewer already has an open phone-number request. */
  phoneRequest: 'NONE' | 'PENDING' | 'APPROVED' | 'DECLINED';
  /** Present only after the advertiser approved this viewer's request (or for the advertiser themselves). */
  phone: string | null;
  saved: boolean;
  safetyWarning: string;
  expiresAt: string | null;
}

/* ───────────────────────── Reads ───────────────────────── */

/** Expiry is a lazy sweep: an ACTIVE ad past its 60 days becomes EXPIRED on the next read, never silently served. */
export async function expireDueListings(conn: DbOrTx = db): Promise<number> {
  const rows = await conn
    .update(classifiedListings)
    .set({ status: 'EXPIRED' })
    .where(and(eq(classifiedListings.status, 'ACTIVE'), lte(classifiedListings.expiresAt, new Date())))
    .returning({ id: classifiedListings.id });
  return rows.length;
}

/** Advertisers the viewer may not see: the viewer blocked them, or they blocked the viewer. */
async function hiddenAdvertiserIds(viewerId: string | null, conn: DbOrTx): Promise<string[]> {
  if (!viewerId) return [];
  const rows = await conn
    .select({ blocker: userBlocks.blockerUserId, blocked: userBlocks.blockedUserId })
    .from(userBlocks)
    .where(or(eq(userBlocks.blockerUserId, viewerId), eq(userBlocks.blockedUserId, viewerId)));
  const ids = new Set<string>();
  for (const r of rows) {
    if (r.blocker === viewerId && r.blocked) ids.add(r.blocked);
    if (r.blocked === viewerId) ids.add(r.blocker);
  }
  return [...ids];
}

export interface BrowseFilters {
  section?: ClassifiedSection;
  categorySlug?: string;
  governorateId?: number;
  area?: string;
  priceMin?: number;
  priceMax?: number;
  /** Vehicle filters */
  brand?: string;
  model?: string;
  yearFrom?: number;
  yearTo?: number;
  mileageMax?: number;
  transmission?: string;
  fuel?: string;
  /** Real-estate filters */
  listingKind?: 'SALE' | 'RENT';
  propertyType?: string;
  areaSqmMin?: number;
  areaSqmMax?: number;
  roomsMin?: number;
  finishing?: string;
  sort?: ClassifiedSort;
  page?: number;
}

export async function browseListings(viewer: { userId: string | null }, f: BrowseFilters): Promise<{ items: ListingCard[]; total: number; page: number; limit: number }> {
  await expireDueListings();
  const { limit, offset, page } = pageOf(f.page, 24);
  const conds = [sql`l.status = 'ACTIVE'`];
  if (f.section) conds.push(sql`l.section = ${f.section}`);
  if (f.categorySlug) conds.push(sql`l.category_slug = ${f.categorySlug}`);
  if (f.governorateId) conds.push(sql`l.governorate_id = ${f.governorateId}`);
  if (f.area) conds.push(sql`l.area ilike ${`%${f.area.replace(/[\\%_]/g, (m) => `\\${m}`)}%`}`);
  if (typeof f.priceMin === 'number') conds.push(sql`l.price_piasters >= ${f.priceMin}`);
  if (typeof f.priceMax === 'number') conds.push(sql`l.price_piasters <= ${f.priceMax}`);
  // JSONB spec filters: text() on the extracted value keeps the index-free scan honest and avoids type errors on
  // rows of the other section.
  if (f.brand) conds.push(sql`l.specs->>'brand' = ${f.brand}`);
  if (f.model) conds.push(sql`l.specs->>'model' ilike ${`%${f.model.replace(/[\\%_]/g, (m) => `\\${m}`)}%`}`);
  if (typeof f.yearFrom === 'number') conds.push(sql`(l.specs->>'year')::int >= ${f.yearFrom}`);
  if (typeof f.yearTo === 'number') conds.push(sql`(l.specs->>'year')::int <= ${f.yearTo}`);
  if (typeof f.mileageMax === 'number') conds.push(sql`(l.specs->>'mileageKm')::int <= ${f.mileageMax}`);
  if (f.transmission) conds.push(sql`l.specs->>'transmission' = ${f.transmission}`);
  if (f.fuel) conds.push(sql`l.specs->>'fuel' = ${f.fuel}`);
  if (f.listingKind) conds.push(sql`l.specs->>'listingKind' = ${f.listingKind}`);
  if (f.propertyType) conds.push(sql`l.specs->>'propertyType' = ${f.propertyType}`);
  if (typeof f.areaSqmMin === 'number') conds.push(sql`(l.specs->>'areaSqm')::int >= ${f.areaSqmMin}`);
  if (typeof f.areaSqmMax === 'number') conds.push(sql`(l.specs->>'areaSqm')::int <= ${f.areaSqmMax}`);
  if (typeof f.roomsMin === 'number') conds.push(sql`(l.specs->>'rooms')::int >= ${f.roomsMin}`);
  if (f.finishing) conds.push(sql`l.specs->>'finishing' = ${f.finishing}`);

  const hidden = await hiddenAdvertiserIds(viewer.userId, db);
  if (hidden.length) conds.push(sql`l.advertiser_user_id not in (${sql.join(hidden.map((id) => sql`${id}::uuid`), sql`, `)})`);

  const order = f.sort === 'cheapest' ? sql`l.price_piasters asc, l.published_at desc` : f.sort === 'priciest' ? sql`l.price_piasters desc, l.published_at desc` : sql`l.published_at desc nulls last, l.created_at desc`;

  type Row = {
    id: string;
    section: ClassifiedSection;
    category_slug: string;
    title: string;
    price_piasters: number | string;
    negotiable: boolean;
    specs: Record<string, unknown>;
    area: string;
    governorate_name: string | null;
    image_key: string | null;
    published_at: Date | string | null;
    status: ClassifiedStatus;
    total: number;
  };
  const res = await db.execute<Row>(sql`
    select l.id, l.section, l.category_slug, l.title, l.price_piasters, l.negotiable, l.specs, l.area,
           g.name_ar as governorate_name,
           (select f.storage_key from classified_listing_images i join files f on f.id = i.file_id
             where i.listing_id = l.id order by i.sort_order, i.id limit 1) as image_key,
           l.published_at, l.status, count(*) over ()::int as total
      from classified_listings l
      left join governorates g on g.id = l.governorate_id
     where ${sql.join(conds, sql` and `)}
     order by ${order}
     limit ${limit} offset ${offset}`);
  return {
    items: res.rows.map(toCard),
    total: Number(res.rows[0]?.total ?? 0),
    page,
    limit,
  };
}

function toCard(r: {
  id: string;
  section: ClassifiedSection;
  category_slug: string;
  title: string;
  price_piasters: number | string;
  negotiable: boolean;
  specs: Record<string, unknown>;
  area: string;
  governorate_name: string | null;
  image_key: string | null;
  published_at: Date | string | null;
  status: ClassifiedStatus;
}): ListingCard {
  return {
    id: r.id,
    section: r.section,
    categorySlug: r.category_slug,
    categoryLabel: categoryOf(r.category_slug)?.label ?? r.category_slug,
    title: r.title,
    pricePiasters: Number(r.price_piasters),
    negotiable: r.negotiable,
    specLine: cardSpecLine(r.section, r.specs ?? {}),
    area: r.area,
    governorateName: r.governorate_name ?? '',
    imageUrl: publicMediaUrl(r.image_key, 'md'),
    publishedAt: r.published_at ? new Date(r.published_at).toISOString() : null,
    status: r.status,
  };
}

/** Full listing page. Visitors only ever see ACTIVE ads; the advertiser (and staff) see their own in any state. */
export async function getListing(actor: Actor | null, listingId: string): Promise<ListingDetail> {
  const uid = actor?.type === 'CUSTOMER' || actor?.type === 'SYSTEM' ? (actor.userId ?? null) : null;
  await expireDueListings();
  const [l] = await db.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
  if (!l) throw notFound('الإعلان');
  const mine = !!uid && l.advertiserUserId === uid;
  const staff = !!actor && actor.type === 'ADMIN' && hasPermission(actor, 'safety.review');
  if (l.status !== 'ACTIVE' && !mine && !staff) throw notFound('الإعلان');

  const [gov] = await db.select({ name: governorates.nameAr }).from(governorates).where(eq(governorates.id, l.governorateId));
  const [advertiser] = await db.select({ name: users.fullName, createdAt: users.createdAt, phone: users.phone }).from(users).where(eq(users.id, l.advertiserUserId));
  const imgs = await db
    .select({ key: files.storageKey })
    .from(classifiedListingImages)
    .innerJoin(files, eq(files.id, classifiedListingImages.fileId))
    .where(eq(classifiedListingImages.listingId, l.id))
    .orderBy(asc(classifiedListingImages.sortOrder), asc(classifiedListingImages.id));

  let phoneRequest: ListingDetail['phoneRequest'] = 'NONE';
  let phone: string | null = null;
  if (uid && !mine) {
    const [r] = await db
      .select({ status: classifiedPhoneReveals.status })
      .from(classifiedPhoneReveals)
      .where(and(eq(classifiedPhoneReveals.listingId, l.id), eq(classifiedPhoneReveals.requesterUserId, uid)))
      .orderBy(desc(classifiedPhoneReveals.createdAt))
      .limit(1);
    if (r) phoneRequest = r.status;
    if (r?.status === 'APPROVED') phone = advertiser?.phone ?? null;
  }
  if (mine) phone = advertiser?.phone ?? null;
  const [fav] = uid
    ? await db.select({ x: classifiedFavorites.listingId }).from(classifiedFavorites).where(and(eq(classifiedFavorites.userId, uid), eq(classifiedFavorites.listingId, l.id)))
    : [];

  const specs = (l.specs ?? {}) as Record<string, unknown>;
  return {
    id: l.id,
    section: l.section as ClassifiedSection,
    categorySlug: l.categorySlug,
    categoryLabel: categoryOf(l.categorySlug)?.label ?? l.categorySlug,
    title: l.title,
    description: l.description,
    pricePiasters: Number(l.pricePiasters),
    negotiable: l.negotiable,
    specLine: cardSpecLine(l.section as ClassifiedSection, specs),
    specs: specRows(l.section as ClassifiedSection, specs),
    area: l.area,
    governorateName: gov?.name ?? '',
    imageUrl: imgs[0] ? publicMediaUrl(imgs[0].key, 'md') : null,
    images: imgs.map((i) => publicMediaUrl(i.key)!).filter(Boolean),
    publishedAt: l.publishedAt ? l.publishedAt.toISOString() : null,
    expiresAt: l.expiresAt ? l.expiresAt.toISOString() : null,
    advertiser: { name: advertiser?.name ?? 'معلن', memberSince: (advertiser?.createdAt ?? new Date()).toISOString() },
    mine,
    phoneRequest,
    phone,
    saved: !!fav,
    safetyWarning: CLASSIFIED_SAFETY_WARNING,
    status: l.status as ClassifiedStatus,
  };
}

export async function myListings(actor: Actor): Promise<{ items: (ListingCard & { expiresAt: string | null })[]; activeCount: number; max: number }> {
  const uid = requireUser(actor);
  await expireDueListings();
  const rows = await db
    .select({ l: classifiedListings, gov: governorates.nameAr })
    .from(classifiedListings)
    .leftJoin(governorates, eq(governorates.id, classifiedListings.governorateId))
    .where(eq(classifiedListings.advertiserUserId, uid))
    .orderBy(desc(classifiedListings.createdAt))
    .limit(100);
  const items = rows.map((r) => ({
    ...toCard({
      id: r.l.id,
      section: r.l.section as ClassifiedSection,
      category_slug: r.l.categorySlug,
      title: r.l.title,
      price_piasters: r.l.pricePiasters,
      negotiable: r.l.negotiable,
      specs: (r.l.specs ?? {}) as Record<string, unknown>,
      area: r.l.area,
      governorate_name: r.gov ?? null,
      image_key: null,
      published_at: r.l.publishedAt,
      status: r.l.status as ClassifiedStatus,
    }),
    expiresAt: r.l.expiresAt ? r.l.expiresAt.toISOString() : null,
  }));
  const activeCount = rows.filter((r) => r.l.status === 'ACTIVE').length;
  return { items, activeCount, max: CLASSIFIED_MAX_ACTIVE_PER_USER };
}

/* ───────────────────────── Write ───────────────────────── */

function validateSpecs(section: ClassifiedSection, raw: unknown): Record<string, unknown> {
  const schema = specSchemaFor(section);
  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    const first = parsed.error.issues[0];
    throw validation(first?.message ? `المواصفات ناقصة: ${first.message}` : 'المواصفات ناقصة أو غير صحيحة');
  }
  return parsed.data as Record<string, unknown>;
}

/** Cross-field rules the schema cannot know: the category's own sale/rent nature. */
function validateCategoryFit(categorySlug: string, specs: Record<string, unknown>): void {
  const kind = categoryListingKind(categorySlug);
  if (kind && typeof specs.listingKind === 'string' && specs.listingKind !== kind) {
    throw validation('نوع الإعلان لازم يطابق القسم اللي اخترته');
  }
}

/** Create or replace the caller's DRAFT (the wizard's last step saves, then publishes). */
export async function saveDraft(actor: Actor, input: ListingInput, images: ListingImageInput[]): Promise<{ id: string }> {
  const uid = requireUser(actor);
  await enforce(`classifieds:save:${uid}`, LIMITS.listingsPerDay, 86_400);
  const cat = categoryOf(input.categorySlug);
  if (!cat || cat.section !== input.section) throw validation('اختار قسم فرعي صحيح');
  const specs = validateSpecs(input.section, input.specs);
  validateCategoryFit(input.categorySlug, specs);
  if (images.length > CLASSIFIED_IMAGES_MAX) throw validation(`أقصى عدد صور ${CLASSIFIED_IMAGES_MAX}`);

  return db.transaction(async (tx) => {
    const [listing] = await tx
      .insert(classifiedListings)
      .values({
        section: input.section,
        categorySlug: input.categorySlug,
        advertiserUserId: uid,
        title: input.title.trim(),
        description: input.description.trim(),
        pricePiasters: input.pricePiasters,
        negotiable: input.negotiable,
        specs,
        governorateId: input.governorateId,
        area: input.area.trim(),
        locationEnc: typeof input.lat === 'number' && typeof input.lng === 'number' ? encryptJson({ lat: input.lat, lng: input.lng }) : null,
        status: 'DRAFT',
      })
      .returning({ id: classifiedListings.id });
    await storeImages(tx, actor, listing.id, images);
    return { id: listing.id };
  });
}

async function storeImages(tx: DbOrTx, actor: Actor, listingId: string, images: ListingImageInput[]): Promise<void> {
  for (let i = 0; i < images.length; i++) {
    // PRODUCT_IMAGE: the public image pipeline (sharp) re-encodes and strips EXIF/GPS on the way in.
    const f = await storeUpload(tx, actor, { purpose: 'PRODUCT_IMAGE', data: images[i].data, originalName: images[i].name });
    await tx.insert(classifiedListingImages).values({ listingId, fileId: f.id, sortOrder: i });
  }
}

/** Edit a draft or a rejected ad; an ACTIVE ad may not be edited in place (the wizard creates a fresh one). */
export async function updateListing(actor: Actor, listingId: string, input: Omit<ListingInput, 'section'> & { section: ClassifiedSection }, images: ListingImageInput[]): Promise<{ id: string }> {
  const uid = requireUser(actor);
  const [l] = await db.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
  if (!l) throw notFound('الإعلان');
  if (l.advertiserUserId !== uid) throw forbidden();
  if (l.status !== 'DRAFT' && l.status !== 'REJECTED') throw invalidState('الإعلان ده مش قابل للتعديل دلوقتي');
  const cat = categoryOf(input.categorySlug);
  if (!cat || cat.section !== input.section) throw validation('اختار قسم فرعي صحيح');
  const specs = validateSpecs(input.section, input.specs);
  validateCategoryFit(input.categorySlug, specs);
  return db.transaction(async (tx) => {
    await tx
      .update(classifiedListings)
      .set({
        section: input.section,
        categorySlug: input.categorySlug,
        title: input.title.trim(),
        description: input.description.trim(),
        pricePiasters: input.pricePiasters,
        negotiable: input.negotiable,
        specs,
        governorateId: input.governorateId,
        area: input.area.trim(),
        locationEnc: typeof input.lat === 'number' && typeof input.lng === 'number' ? encryptJson({ lat: input.lat, lng: input.lng }) : l.locationEnc,
        status: 'DRAFT',
        rejectionReason: null,
      })
      .where(eq(classifiedListings.id, listingId));
    if (images.length) {
      await tx.delete(classifiedListingImages).where(eq(classifiedListingImages.listingId, listingId));
      await storeImages(tx, actor, listingId, images);
    }
    return { id: listingId };
  });
}

/**
 * Publish. Free; any phone-verified user; first listing of a user (or anything the Q&A filters catch) goes to the
 * manual review queue, everything else is live immediately. Never touches money: there is nothing to charge.
 */
export async function publishListing(actor: Actor, listingId: string): Promise<{ status: ClassifiedStatus; reviewRequired: boolean }> {
  const uid = requireUser(actor);
  const result = await db.transaction(async (tx) => {
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
    if (!l) throw notFound('الإعلان');
    if (l.advertiserUserId !== uid) throw forbidden();
    if (l.status !== 'DRAFT' && l.status !== 'REJECTED') throw invalidState('الإعلان اتنشر بالفعل');
    const [u] = await tx.select({ phoneVerifiedAt: users.phoneVerifiedAt }).from(users).where(eq(users.id, uid));
    if (!u?.phoneVerifiedAt) throw invalidState('لازم تأكد رقم تليفونك الأول علشان تنشر إعلان');
    if (l.description.trim().length < 30) throw validation('الوصف لازم يكون 30 حرف على الأقل');
    const imgs = await tx.select({ id: classifiedListingImages.id }).from(classifiedListingImages).where(eq(classifiedListingImages.listingId, l.id));
    if (imgs.length < CLASSIFIED_IMAGES_MIN) throw validation(`لازم ${CLASSIFIED_IMAGES_MIN} صور على الأقل`);
    if (imgs.length > CLASSIFIED_IMAGES_MAX) throw validation(`أقصى عدد صور ${CLASSIFIED_IMAGES_MAX}`);

    const live = await tx
      .select({ id: classifiedListings.id })
      .from(classifiedListings)
      .where(and(eq(classifiedListings.advertiserUserId, uid), inArray(classifiedListings.status, ['ACTIVE', 'PENDING'])));
    if (live.length >= CLASSIFIED_MAX_ACTIVE_PER_USER) {
      throw conflict(`عندك ${CLASSIFIED_MAX_ACTIVE_PER_USER} إعلانات نشطة بالفعل. اقفل واحد الأول أو استنى لما ينتهي.`);
    }

    // First ever published listing of this user → manual review. Afterwards only a filter hit holds it.
    const [prior] = await tx
      .select({ id: classifiedListings.id })
      .from(classifiedListings)
      .where(and(eq(classifiedListings.advertiserUserId, uid), inArray(classifiedListings.status, ['ACTIVE', 'PENDING', 'SOLD', 'RENTED', 'EXPIRED'])))
      .limit(1);
    const filterHit = qaFilter(`${l.title}\n${l.description}`);
    const reviewRequired = !prior || filterHit.held;
    const now = new Date();
    const status: ClassifiedStatus = reviewRequired ? 'PENDING' : 'ACTIVE';
    await tx
      .update(classifiedListings)
      .set({
        status,
        publishedAt: reviewRequired ? null : now,
        expiresAt: reviewRequired ? null : new Date(now.getTime() + CLASSIFIED_LISTING_DAYS * 86_400_000),
      })
      .where(eq(classifiedListings.id, l.id));
    await audit(tx, actor, {
      action: 'classifieds.listing_submitted',
      entityType: 'classified_listing',
      entityId: l.id,
      newValues: { status, reviewRequired, filterHeld: filterHit.held ? filterHit.reason : null },
    });
    await notify(tx, {
      event: 'CLASSIFIED_LISTING_SUBMITTED',
      userIds: [uid],
      vars: { listing: l.title },
      link: '/classifieds/mine',
      dedupeKey: `classified-submitted:${l.id}`,
    });
    return { status, reviewRequired };
  });
  return result;
}

export async function renewListing(actor: Actor, listingId: string): Promise<{ expiresAt: string }> {
  const uid = requireUser(actor);
  return db.transaction(async (tx) => {
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
    if (!l) throw notFound('الإعلان');
    if (l.advertiserUserId !== uid) throw forbidden();
    if (l.status !== 'ACTIVE' && l.status !== 'EXPIRED') throw invalidState('الإعلان ده مش قابل للتجديد');
    const live = await tx
      .select({ id: classifiedListings.id })
      .from(classifiedListings)
      .where(and(eq(classifiedListings.advertiserUserId, uid), inArray(classifiedListings.status, ['ACTIVE', 'PENDING']), ne(classifiedListings.id, l.id)));
    if (l.status === 'EXPIRED' && live.length >= CLASSIFIED_MAX_ACTIVE_PER_USER) throw conflict(`عندك ${CLASSIFIED_MAX_ACTIVE_PER_USER} إعلانات نشطة بالفعل`);
    const now = new Date();
    const expiresAt = new Date(now.getTime() + CLASSIFIED_LISTING_DAYS * 86_400_000);
    await tx
      .update(classifiedListings)
      .set({ status: 'ACTIVE', publishedAt: l.publishedAt ?? now, expiresAt, renewedCount: l.renewedCount + 1 })
      .where(eq(classifiedListings.id, l.id));
    await audit(tx, actor, { action: 'classifieds.listing_renewed', entityType: 'classified_listing', entityId: l.id, newValues: { expiresAt } });
    return { expiresAt: expiresAt.toISOString() };
  });
}

/** «اتباع» / «اتأجر» / إزالة — the advertiser closes their own ad. */
export async function setListingStatus(actor: Actor, listingId: string, status: 'SOLD' | 'RENTED' | 'REMOVED'): Promise<{ status: ClassifiedStatus }> {
  const uid = requireUser(actor);
  return db.transaction(async (tx) => {
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
    if (!l) throw notFound('الإعلان');
    if (l.advertiserUserId !== uid) throw forbidden();
    if (!['ACTIVE', 'PENDING', 'EXPIRED'].includes(l.status)) throw invalidState('الإعلان ده مقفول بالفعل');
    await tx.update(classifiedListings).set({ status }).where(eq(classifiedListings.id, l.id));
    await audit(tx, actor, { action: 'classifieds.listing_status', entityType: 'classified_listing', entityId: l.id, oldValues: { status: l.status }, newValues: { status } });
    return { status };
  });
}

/* ───────────────────────── Phone reveal ───────────────────────── */

/**
 * «اطلب رقم التليفون»: a request lands in the conversation as a system-visible request row; the advertiser approves or
 * declines. Only after APPROVED does the requester ever see the number.
 */
export async function requestPhoneReveal(actor: Actor, listingId: string): Promise<{ id: string; status: 'PENDING' | 'APPROVED' }> {
  const uid = requireUser(actor);
  await enforce(`classifieds:reveal:${uid}`, LIMITS.revealsPerHour, 3600);
  return db.transaction(async (tx) => {
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
    if (!l) throw notFound('الإعلان');
    if (l.advertiserUserId === uid) throw validation('ده إعلانك');
    if (l.status !== 'ACTIVE' && l.status !== 'PENDING') throw invalidState('الإعلان ده مش متاح دلوقتي');
    const [existing] = await tx
      .select()
      .from(classifiedPhoneReveals)
      .where(and(eq(classifiedPhoneReveals.listingId, listingId), eq(classifiedPhoneReveals.requesterUserId, uid), eq(classifiedPhoneReveals.status, 'PENDING')));
    if (existing) return { id: existing.id, status: 'PENDING' as const };
    const [r] = await tx.insert(classifiedPhoneReveals).values({ listingId, requesterUserId: uid }).returning({ id: classifiedPhoneReveals.id });
    await audit(tx, actor, { action: 'classifieds.phone_reveal_requested', entityType: 'classified_listing', entityId: listingId, newValues: { revealId: r.id } });
    await notify(tx, {
      event: 'CLASSIFIED_PHONE_REVEAL_REQUESTED',
      userIds: [l.advertiserUserId],
      vars: { listing: l.title },
      link: '/classifieds/mine',
      dedupeKey: `classified-reveal:${r.id}`,
    });
    return { id: r.id, status: 'PENDING' as const };
  });
}

/** The advertiser decides. Approval reveals the number to that one requester only. */
export async function decidePhoneReveal(actor: Actor, revealId: string, decision: 'APPROVED' | 'DECLINED'): Promise<{ status: 'APPROVED' | 'DECLINED' }> {
  const uid = requireUser(actor);
  return db.transaction(async (tx) => {
    const [r] = await tx.select().from(classifiedPhoneReveals).where(eq(classifiedPhoneReveals.id, revealId));
    if (!r) throw notFound();
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, r.listingId));
    if (!l) throw notFound();
    if (l.advertiserUserId !== uid) throw forbidden();
    if (r.status !== 'PENDING') throw invalidState('الطلب ده اترد عليه بالفعل');
    await tx.update(classifiedPhoneReveals).set({ status: decision, decidedAt: new Date() }).where(eq(classifiedPhoneReveals.id, revealId));
    await audit(tx, actor, { action: 'classifieds.phone_reveal_decided', entityType: 'classified_listing', entityId: l.id, newValues: { revealId, decision } });
    await notify(tx, {
      event: 'CLASSIFIED_PHONE_REVEAL_DECIDED',
      userIds: [r.requesterUserId],
      vars: { listing: l.title, result: decision === 'APPROVED' ? 'وافق' : 'رفض' },
      link: `/classifieds/listing/${l.id}`,
      dedupeKey: `classified-reveal-decided:${revealId}`,
    });
    return { status: decision };
  });
}

/** Pending reveal requests for the caller's own ads (what «الموافقة من الرسائل» shows). */
export async function pendingPhoneReveals(actor: Actor) {
  const uid = requireUser(actor);
  return db
    .select({
      id: classifiedPhoneReveals.id,
      listingId: classifiedListings.id,
      listingTitle: classifiedListings.title,
      requesterName: users.fullName,
      createdAt: classifiedPhoneReveals.createdAt,
    })
    .from(classifiedPhoneReveals)
    .innerJoin(classifiedListings, eq(classifiedListings.id, classifiedPhoneReveals.listingId))
    .innerJoin(users, eq(users.id, classifiedPhoneReveals.requesterUserId))
    .where(and(eq(classifiedListings.advertiserUserId, uid), eq(classifiedPhoneReveals.status, 'PENDING')))
    .orderBy(asc(classifiedPhoneReveals.createdAt))
    .limit(50);
}

/* ───────────────────────── Favorites ───────────────────────── */

export async function setFavorite(actor: Actor, listingId: string, on: boolean): Promise<{ saved: boolean }> {
  const uid = requireUser(actor);
  await enforce(`classifieds:fav:${uid}`, LIMITS.favoritesPerHour, 3600);
  const [l] = await db.select({ id: classifiedListings.id, status: classifiedListings.status }).from(classifiedListings).where(eq(classifiedListings.id, listingId));
  if (!l) throw notFound('الإعلان');
  if (on) {
    if (l.status !== 'ACTIVE') throw invalidState('الإعلان ده مش متاح للحفظ');
    await db.insert(classifiedFavorites).values({ userId: uid, listingId }).onConflictDoNothing();
  } else {
    await db.delete(classifiedFavorites).where(and(eq(classifiedFavorites.userId, uid), eq(classifiedFavorites.listingId, listingId)));
  }
  return { saved: on };
}

export async function myFavorites(actor: Actor): Promise<{ items: ListingCard[] }> {
  const uid = requireUser(actor);
  const rows = await db
    .select({ l: classifiedListings, gov: governorates.nameAr })
    .from(classifiedFavorites)
    .innerJoin(classifiedListings, eq(classifiedListings.id, classifiedFavorites.listingId))
    .leftJoin(governorates, eq(governorates.id, classifiedListings.governorateId))
    .where(eq(classifiedFavorites.userId, uid))
    .orderBy(desc(classifiedFavorites.createdAt))
    .limit(100);
  return {
    items: rows
      .filter((r) => r.l.status === 'ACTIVE')
      .map((r) =>
        toCard({
          id: r.l.id,
          section: r.l.section as ClassifiedSection,
          category_slug: r.l.categorySlug,
          title: r.l.title,
          price_piasters: r.l.pricePiasters,
          negotiable: r.l.negotiable,
          specs: (r.l.specs ?? {}) as Record<string, unknown>,
          area: r.l.area,
          governorate_name: r.gov ?? null,
          image_key: null,
          published_at: r.l.publishedAt,
          status: r.l.status as ClassifiedStatus,
        }),
      ),
  };
}

/* ───────────────────────── Reports ───────────────────────── */

/** A report on a listing goes to the SAME safety queue as products, stores and users (target type LISTING). */
export async function reportListing(actor: Actor, listingId: string, reason: string, note?: string): Promise<{ id: string }> {
  const r = await fileReport(actor, { type: 'LISTING', id: listingId }, { reason, note: note ?? null });
  return { id: r.id };
}

/* ───────────────────────── Admin review queue ───────────────────────── */

export async function reviewQueue(actor: Actor, status: 'PENDING' | 'ACTIVE' | 'REJECTED' = 'PENDING') {
  requireReviewer(actor);
  await expireDueListings();
  const rows = await db
    .select({ l: classifiedListings, gov: governorates.nameAr, advertiser: users.fullName })
    .from(classifiedListings)
    .leftJoin(governorates, eq(governorates.id, classifiedListings.governorateId))
    .innerJoin(users, eq(users.id, classifiedListings.advertiserUserId))
    .where(eq(classifiedListings.status, status))
    .orderBy(asc(classifiedListings.createdAt))
    .limit(100);
  return rows.map((r) => ({
    id: r.l.id,
    section: r.l.section as ClassifiedSection,
    categoryLabel: categoryOf(r.l.categorySlug)?.label ?? r.l.categorySlug,
    title: r.l.title,
    description: r.l.description,
    pricePiasters: Number(r.l.pricePiasters),
    area: r.l.area,
    governorateName: r.gov ?? '',
    advertiserName: r.advertiser,
    status: r.l.status as ClassifiedStatus,
    rejectionReason: r.l.rejectionReason,
    createdAt: r.l.createdAt.toISOString(),
  }));
}

function requireReviewer(actor: Actor): void {
  if (!hasPermission(actor, 'safety.review')) throw forbidden();
}

/** Staff decision: publish live for 60 days, or reject with a reason the advertiser sees. Audited either way. */
export async function decideListing(actor: Actor, listingId: string, decision: 'PUBLISH' | 'REJECT', reason?: string): Promise<{ status: ClassifiedStatus }> {
  requireReviewer(actor);
  return db.transaction(async (tx) => {
    const [l] = await tx.select().from(classifiedListings).where(eq(classifiedListings.id, listingId));
    if (!l) throw notFound('الإعلان');
    if (l.status !== 'PENDING') throw invalidState('الإعلان ده مش في طابور المراجعة');
    if (decision === 'REJECT' && (!reason || reason.trim().length < 3)) throw validation('اكتب سبب الرفض');
    const now = new Date();
    const status: ClassifiedStatus = decision === 'PUBLISH' ? 'ACTIVE' : 'REJECTED';
    await tx
      .update(classifiedListings)
      .set({
        status,
        publishedAt: decision === 'PUBLISH' ? now : l.publishedAt,
        expiresAt: decision === 'PUBLISH' ? new Date(now.getTime() + CLASSIFIED_LISTING_DAYS * 86_400_000) : l.expiresAt,
        rejectionReason: decision === 'REJECT' ? reason!.trim() : null,
      })
      .where(eq(classifiedListings.id, l.id));
    await audit(tx, actor, {
      action: decision === 'PUBLISH' ? 'classifieds.listing_approved' : 'classifieds.listing_rejected',
      entityType: 'classified_listing',
      entityId: l.id,
      oldValues: { status: l.status },
      newValues: { status, reason: reason ?? null },
    });
    await notify(tx, {
      event: decision === 'PUBLISH' ? 'CLASSIFIED_LISTING_APPROVED' : 'CLASSIFIED_LISTING_REJECTED',
      userIds: [l.advertiserUserId],
      vars: { listing: l.title, reason: reason ?? null },
      link: '/classifieds/mine',
      dedupeKey: `classified-decision:${l.id}:${status}`,
    });
    return { status };
  });
}

/** Counting helper for the admin dashboard badge. */
export async function pendingReviewCount(actor: Actor): Promise<number> {
  requireReviewer(actor);
  const [r] = await db.select({ n: sql<number>`count(*)::int` }).from(classifiedListings).where(eq(classifiedListings.status, 'PENDING'));
  return Number(r?.n ?? 0);
}

export { CLASSIFIED_SECTIONS, CLASSIFIED_SAFETY_WARNING };
