import { z } from 'zod';
import { CLASSIFIED_SECTIONS, CLASSIFIED_SORTS, CLASSIFIED_SAFETY_WARNING, CLASSIFIED_CATEGORIES, SECTION_LABELS, CLASSIFIED_SEARCH_WORDS } from '@/domain/classifieds';
import { validation } from '@/server/core/errors';
import {
  browseListings,
  decideListing,
  decidePhoneReveal,
  getListing,
  myFavorites,
  myListings,
  pendingPhoneReveals,
  pendingReviewCount,
  publishListing,
  renewListing,
  reportListing,
  requestPhoneReveal,
  reviewQueue,
  saveDraft,
  setFavorite,
  setListingStatus,
  updateListing,
  type BrowseFilters,
} from '@/server/modules/classifieds/service';
import { openForListing } from '@/server/modules/mobile/messages';
import { defineRoute } from '../http';
import { isoDateTime, ok, piastres, uuid } from '../schemas';

/**
 * Classified ads (vehicles + real estate). These are ads, not products: there is no cart route, no checkout route and
 * no payment route here, and none can be added to them — the transfer happens at the traffic authority / notary.
 * Publishing is free and needs a verified phone; the first ad of a user is reviewed by hand.
 */
const base = { api: 'mobile' as const, tags: ['Classifieds'] };
const customer = { ...base, auth: 'customer' as const };
const reader = { ...base, auth: 'optional-customer' as const };
const writeErrors = ['forbidden' as const, 'not_found' as const, 'invalid_state' as const, 'validation_failed' as const, 'conflict' as const];

const sectionEnum = z.enum(CLASSIFIED_SECTIONS);
const card = z.object({
  id: uuid,
  section: sectionEnum,
  categorySlug: z.string(),
  categoryLabel: z.string(),
  title: z.string(),
  pricePiasters: piastres,
  negotiable: z.boolean(),
  specLine: z.string(),
  area: z.string(),
  governorateName: z.string(),
  imageUrl: z.string().nullable(),
  publishedAt: isoDateTime.nullable(),
  status: z.string(),
});

const detail = card.extend({
  description: z.string(),
  specs: z.array(z.object({ label: z.string(), value: z.string() })),
  images: z.array(z.string()),
  advertiser: z.object({ name: z.string(), memberSince: isoDateTime }),
  mine: z.boolean(),
  phoneRequest: z.enum(['NONE', 'PENDING', 'APPROVED', 'DECLINED']),
  phone: z.string().nullable().meta({ description: 'Only after the advertiser approves this viewer’s request, or for the advertiser.' }),
  saved: z.boolean(),
  safetyWarning: z.string(),
  expiresAt: isoDateTime.nullable(),
});

const browseQuery = z.object({
  section: sectionEnum.optional(),
  category: z.string().trim().max(40).optional(),
  governorateId: z.coerce.number().int().optional(),
  area: z.string().trim().max(100).optional(),
  priceMin: z.coerce.number().int().min(0).optional(),
  priceMax: z.coerce.number().int().min(0).optional(),
  brand: z.string().trim().max(30).optional(),
  model: z.string().trim().max(60).optional(),
  yearFrom: z.coerce.number().int().optional(),
  yearTo: z.coerce.number().int().optional(),
  mileageMax: z.coerce.number().int().optional(),
  transmission: z.string().trim().max(20).optional(),
  fuel: z.string().trim().max(20).optional(),
  listingKind: z.enum(['SALE', 'RENT']).optional(),
  propertyType: z.string().trim().max(30).optional(),
  areaSqmMin: z.coerce.number().int().optional(),
  areaSqmMax: z.coerce.number().int().optional(),
  roomsMin: z.coerce.number().int().optional(),
  finishing: z.string().trim().max(30).optional(),
  sort: z.enum(CLASSIFIED_SORTS).optional(),
  page: z.coerce.number().int().min(1).optional(),
});

function toFilters(q: z.output<typeof browseQuery>): BrowseFilters {
  return {
    section: q.section,
    categorySlug: q.category,
    governorateId: q.governorateId,
    area: q.area,
    priceMin: q.priceMin,
    priceMax: q.priceMax,
    brand: q.brand,
    model: q.model,
    yearFrom: q.yearFrom,
    yearTo: q.yearTo,
    mileageMax: q.mileageMax,
    transmission: q.transmission,
    fuel: q.fuel,
    listingKind: q.listingKind,
    propertyType: q.propertyType,
    areaSqmMin: q.areaSqmMin,
    areaSqmMax: q.areaSqmMax,
    roomsMin: q.roomsMin,
    finishing: q.finishing,
    sort: q.sort,
    page: q.page,
  };
}

export const getClassifiedTaxonomy = defineRoute({
  ...reader,
  id: 'getClassifiedTaxonomy',
  method: 'GET',
  path: '/api/v1/classifieds/taxonomy',
  summary: 'The two sections, their sub-categories and the fixed safety warning every listing page must show',
  rate: 'read',
  cacheSeconds: 300,
  response: z.object({
    sections: z.array(z.object({ slug: sectionEnum, label: z.string(), categories: z.array(z.object({ slug: z.string(), label: z.string() })) })),
    safetyWarning: z.string(),
    searchWords: z.array(z.string()),
  }),
  handler: async () => ({
    sections: CLASSIFIED_SECTIONS.map((s) => ({
      slug: s,
      label: SECTION_LABELS[s],
      categories: CLASSIFIED_CATEGORIES.filter((c) => c.section === s).map((c) => ({ slug: c.slug, label: c.label })),
    })),
    safetyWarning: CLASSIFIED_SAFETY_WARNING,
    searchWords: CLASSIFIED_SEARCH_WORDS,
  }),
});

export const browseClassifieds = defineRoute({
  ...reader,
  id: 'browseClassifieds',
  method: 'GET',
  path: '/api/v1/classifieds/listings',
  summary: 'Browse live classified ads with per-section filters and الأحدث/الأرخص/الأغلى sorting',
  rate: 'read',
  query: browseQuery,
  response: z.object({ items: z.array(card), total: z.number().int(), page: z.number().int(), limit: z.number().int() }),
  handler: async ({ actor, query }) => browseListings({ userId: actor?.userId ?? null }, toFilters(query)),
});

export const getClassifiedListing = defineRoute({
  ...reader,
  id: 'getClassifiedListing',
  method: 'GET',
  path: '/api/v1/classifieds/listings/{listingId}',
  summary: 'A classified listing: gallery, specs table, approximate location, advertiser and the mandatory safety warning',
  rate: 'read',
  errors: ['not_found'],
  params: z.object({ listingId: uuid }),
  response: detail,
  handler: async ({ actor, params }) => getListing(actor, params.listingId),
});

export const myClassifiedListings = defineRoute({
  ...customer,
  id: 'myClassifiedListings',
  method: 'GET',
  path: '/api/v1/classifieds/mine',
  summary: 'My ads in both sections (any status), with how many are live out of the 5 allowed',
  rate: 'read',
  response: z.object({ items: z.array(card.extend({ expiresAt: isoDateTime.nullable() })), activeCount: z.number().int(), max: z.number().int() }),
  handler: ({ actor }) => myListings(actor!),
});

const listingFields = {
  section: sectionEnum,
  category: z.string().trim().min(1).max(40),
  title: z.string().trim().min(3).max(120),
  description: z.string().trim().min(1).max(2000),
  pricePiasters: z.coerce.number().int().min(0),
  negotiable: z.coerce.boolean().optional(),
  governorateId: z.coerce.number().int(),
  area: z.string().trim().min(2).max(100),
  /** JSON object as a string field (multipart) validated against the category's own schema on the server. */
  specs: z.string().min(2).max(4000),
  lat: z.coerce.number().min(-90).max(90).optional(),
  lng: z.coerce.number().min(-180).max(180).optional(),
};

function parseSpecs(raw: string): unknown {
  try {
    return JSON.parse(raw);
  } catch {
    throw validation('المواصفات مش صحيحة');
  }
}

export const createClassifiedListing = defineRoute({
  ...customer,
  id: 'createClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings',
  summary: 'Save a classified ad draft (3–20 photos; specs validated per section). Free — nothing is charged, nothing goes to a cart',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  multipart: { files: { photos: { max: 20 } } },
  body: z.object({ ...listingFields, negotiable: z.coerce.boolean().optional() }),
  response: z.object({ id: uuid }),
  handler: ({ actor, body, files }) =>
    saveDraft(
      actor!,
      {
        section: body.section,
        categorySlug: body.category,
        title: body.title,
        description: body.description,
        pricePiasters: body.pricePiasters,
        negotiable: body.negotiable ?? false,
        governorateId: body.governorateId,
        area: body.area,
        specs: parseSpecs(body.specs),
        lat: body.lat ?? null,
        lng: body.lng ?? null,
      },
      files.photos ?? [],
    ),
});

export const updateClassifiedListing = defineRoute({
  ...customer,
  id: 'updateClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/edit',
  summary: 'Edit my draft or rejected ad (new photos replace the old set)',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  multipart: { files: { photos: { max: 20 } } },
  body: z.object({ ...listingFields }),
  response: z.object({ id: uuid }),
  handler: ({ actor, params, body, files }) =>
    updateListing(
      actor!,
      params.listingId,
      {
        section: body.section,
        categorySlug: body.category,
        title: body.title,
        description: body.description,
        pricePiasters: body.pricePiasters,
        negotiable: body.negotiable ?? false,
        governorateId: body.governorateId,
        area: body.area,
        specs: parseSpecs(body.specs),
        lat: body.lat ?? null,
        lng: body.lng ?? null,
      },
      files.photos ?? [],
    ),
});

export const publishClassifiedListing = defineRoute({
  ...customer,
  id: 'publishClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/publish',
  summary: 'Publish: needs a verified phone, 3+ photos and fewer than 5 live ads. First ad of a user (or a filter hit) is held for review',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  response: z.object({ status: z.string(), reviewRequired: z.boolean() }),
  handler: ({ actor, params }) => publishListing(actor!, params.listingId),
});

export const renewClassifiedListing = defineRoute({
  ...customer,
  id: 'renewClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/renew',
  summary: 'Renew a live or expired ad for another 60 days (still capped at 5 live ads)',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  response: z.object({ expiresAt: isoDateTime }),
  handler: ({ actor, params }) => renewListing(actor!, params.listingId),
});

export const setClassifiedListingStatus = defineRoute({
  ...customer,
  id: 'setClassifiedListingStatus',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/status',
  summary: 'Mark my ad «اتباع» (SOLD), «اتأجر» (RENTED) or remove it',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  body: z.object({ status: z.enum(['SOLD', 'RENTED', 'REMOVED']) }),
  response: z.object({ status: z.string() }),
  handler: ({ actor, params, body }) => setListingStatus(actor!, params.listingId, body.status),
});

export const favoriteClassifiedListing = defineRoute({
  ...customer,
  id: 'favoriteClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/favorite',
  summary: '«احفظ» / إلغاء الحفظ',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  body: z.object({ saved: z.boolean() }),
  response: z.object({ saved: z.boolean() }),
  handler: ({ actor, params, body }) => setFavorite(actor!, params.listingId, body.saved),
});

export const myClassifiedFavorites = defineRoute({
  ...customer,
  id: 'myClassifiedFavorites',
  method: 'GET',
  path: '/api/v1/classifieds/favorites',
  summary: 'Ads I saved that are still live',
  rate: 'read',
  response: z.object({ items: z.array(card) }),
  handler: ({ actor }) => myFavorites(actor!),
});

export const messageClassifiedAdvertiser = defineRoute({
  ...customer,
  id: 'messageClassifiedAdvertiser',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/message',
  summary: '«راسل المعلن»: open (or reopen) the one conversation with this ad’s advertiser',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  response: z.object({ conversationId: uuid }),
  handler: ({ actor, params }) => openForListing(actor!, params.listingId),
});

export const requestClassifiedPhone = defineRoute({
  ...customer,
  id: 'requestClassifiedPhone',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/phone-reveal',
  summary: '«اطلب رقم التليفون»: ask the advertiser; the number is never public',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ listingId: uuid }),
  response: z.object({ id: uuid, status: z.enum(['PENDING', 'APPROVED']) }),
  handler: ({ actor, params }) => requestPhoneReveal(actor!, params.listingId),
});

export const myClassifiedPhoneRequests = defineRoute({
  ...customer,
  id: 'myClassifiedPhoneRequests',
  method: 'GET',
  path: '/api/v1/classifieds/phone-reveals',
  summary: 'Phone-number requests waiting for my approval on my own ads',
  rate: 'read',
  response: z.object({ items: z.array(z.object({ id: uuid, listingId: uuid, listingTitle: z.string(), requesterName: z.string(), createdAt: isoDateTime })) }),
  handler: async ({ actor }) => {
    const items = await pendingPhoneReveals(actor!);
    return { items: items.map((i) => ({ id: i.id, listingId: i.listingId, listingTitle: i.listingTitle, requesterName: i.requesterName, createdAt: i.createdAt.toISOString() })) };
  },
});

export const decideClassifiedPhoneRequest = defineRoute({
  ...customer,
  id: 'decideClassifiedPhoneRequest',
  method: 'POST',
  path: '/api/v1/classifieds/phone-reveals/{revealId}/decision',
  summary: 'Advertiser decision on a phone-number request: APPROVED reveals it to that one requester',
  rate: 'write',
  idempotency: 'required',
  errors: writeErrors,
  params: z.object({ revealId: uuid }),
  body: z.object({ decision: z.enum(['APPROVED', 'DECLINED']) }),
  response: z.object({ status: z.enum(['APPROVED', 'DECLINED']) }),
  handler: ({ actor, params, body }) => decidePhoneReveal(actor!, params.revealId, body.decision),
});

export const reportClassifiedListing = defineRoute({
  ...customer,
  id: 'reportClassifiedListing',
  method: 'POST',
  path: '/api/v1/classifieds/listings/{listingId}/report',
  summary: 'Report an ad into the same safety queue as products, stores and users (target type LISTING)',
  rate: 'write',
  idempotency: 'required',
  errors: ['not_found', 'validation_failed', 'conflict'],
  params: z.object({ listingId: uuid }),
  body: z.object({ reason: z.string().trim().min(1).max(40), note: z.string().trim().max(500).optional() }),
  response: z.object({ id: uuid }),
  handler: ({ actor, params, body }) => reportListing(actor!, params.listingId, body.reason, body.note),
});

/* ───────────────────────── Admin ───────────────────────── */

const admin = { api: 'admin' as const, auth: 'admin' as const, tags: ['Admin Classifieds'] };

export const adminClassifiedQueue = defineRoute({
  ...admin,
  id: 'adminClassifiedQueue',
  method: 'GET',
  path: '/api/v1/admin/classifieds/listings',
  summary: '«إعلانات للمراجعة»: ads waiting for a staff decision (safety.review)',
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.enum(['PENDING', 'ACTIVE', 'REJECTED']).optional() }),
  response: z.object({
    items: z.array(
      z.object({
        id: uuid,
        section: sectionEnum,
        categoryLabel: z.string(),
        title: z.string(),
        description: z.string(),
        pricePiasters: piastres,
        area: z.string(),
        governorateName: z.string(),
        advertiserName: z.string(),
        status: z.string(),
        rejectionReason: z.string().nullable(),
        createdAt: isoDateTime,
      }),
    ),
    pending: z.number().int(),
  }),
  handler: async ({ actor, query }) => ({ items: await reviewQueue(actor!, query.status ?? 'PENDING'), pending: await pendingReviewCount(actor!) }),
});

export const adminDecideClassified = defineRoute({
  ...admin,
  id: 'adminDecideClassified',
  method: 'POST',
  path: '/api/v1/admin/classifieds/listings/{listingId}/decision',
  summary: 'Publish or reject a held ad with a reason; audited (safety.review)',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'not_found', 'invalid_state', 'validation_failed'],
  params: z.object({ listingId: uuid }),
  body: z.object({ decision: z.enum(['PUBLISH', 'REJECT']), reason: z.string().trim().max(500).optional() }),
  response: z.object({ status: z.string() }),
  handler: ({ actor, params, body }) => decideListing(actor!, params.listingId, body.decision, body.reason),
});

export const classifiedRoutes = [
  getClassifiedTaxonomy,
  browseClassifieds,
  getClassifiedListing,
  myClassifiedListings,
  createClassifiedListing,
  updateClassifiedListing,
  publishClassifiedListing,
  renewClassifiedListing,
  setClassifiedListingStatus,
  favoriteClassifiedListing,
  myClassifiedFavorites,
  messageClassifiedAdvertiser,
  requestClassifiedPhone,
  myClassifiedPhoneRequests,
  decideClassifiedPhoneRequest,
  reportClassifiedListing,
];

export const adminClassifiedRoutes = [adminClassifiedQueue, adminDecideClassified];

export { ok };
