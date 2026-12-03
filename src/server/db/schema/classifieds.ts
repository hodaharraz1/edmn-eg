import { sql } from 'drizzle-orm';
import { bigint, boolean, check, index, integer, jsonb, pgTable, primaryKey, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, money, ts, updatedAt } from './_helpers';
import { files } from './files';
import { governorates, users } from './identity';

/**
 * PKG-CLASSIFIEDS-01: classified ads (vehicles + real estate), dubizzle-style. These are NOT catalog
 * products: no cart, no checkout, no protected deal, no payment inside EDMN. Contact happens through
 * in-app messaging; the advertiser's phone is revealed only with their explicit approval.
 */
export const CLASSIFIED_SECTIONS = ['vehicles', 'real-estate'] as const;
export type ClassifiedSection = (typeof CLASSIFIED_SECTIONS)[number];

/** Fixed taxonomy per section (owner spec). No DB table: the slugs are code constants like the report enums. */
export const VEHICLE_CATEGORY_SLUGS = ['cars-for-sale', 'cars-for-rent', 'motorcycles-vehicles', 'commercial-vehicles', 'vehicles-other'] as const;
export const REAL_ESTATE_CATEGORY_SLUGS = ['apartments-sale', 'apartments-rent', 'villas', 'commercial-property', 'land', 'vacation-homes', 'real-estate-other'] as const;
export const CLASSIFIED_CATEGORY_SLUGS = [...VEHICLE_CATEGORY_SLUGS, ...REAL_ESTATE_CATEGORY_SLUGS] as const;
export type ClassifiedCategorySlug = (typeof CLASSIFIED_CATEGORY_SLUGS)[number];

/** DRAFT = being composed; PENDING = manual review (first listing or filter hit); ACTIVE = live;
 * SOLD/RENTED = marked by the advertiser; EXPIRED = 60 days passed; REJECTED/REMOVED = moderation. */
export const CLASSIFIED_STATUSES = ['DRAFT', 'PENDING', 'ACTIVE', 'SOLD', 'RENTED', 'EXPIRED', 'REJECTED', 'REMOVED'] as const;
export type ClassifiedStatus = (typeof CLASSIFIED_STATUSES)[number];

export const CLASSIFIED_LISTING_DAYS = 60;
export const CLASSIFIED_MAX_ACTIVE_PER_USER = 5;

export const classifiedListings = pgTable(
  'classified_listings',
  {
    id: uuid().primaryKey().defaultRandom(),
    section: text({ enum: CLASSIFIED_SECTIONS }).notNull(),
    categorySlug: text().notNull(),
    advertiserUserId: uuid()
      .notNull()
      .references(() => users.id),
    title: text().notNull(),
    description: text().notNull(),
    pricePiasters: money().notNull(),
    negotiable: boolean().notNull().default(false),
    /** Per-category specification payload, verified server-side against the category's zod schema. */
    specs: jsonb().notNull(),
    governorateId: integer()
      .notNull()
      .references(() => governorates.id),
    /** District/area shown publicly (the only location visitors see). */
    area: text().notNull(),
    /** Optional map pin, encrypted at rest (encryptJson); NEVER returned to visitors — privacy rule. */
    locationEnc: text(),
    status: text({ enum: CLASSIFIED_STATUSES }).notNull().default('DRAFT'),
    rejectionReason: text(),
    publishedAt: ts(),
    expiresAt: ts(),
    renewedCount: integer().notNull().default(0),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('classified_listings_browse_idx').on(t.section, t.categorySlug, t.status, t.publishedAt),
    index('classified_listings_expiry_idx').on(t.status, t.expiresAt),
    index('classified_listings_advertiser_idx').on(t.advertiserUserId, t.status),
    index('classified_listings_geo_idx').on(t.governorateId, t.status),
    // Section and category slugs are lowercase, so they use an inline CHECK (inList only allows [A-Z0-9_]).
    check('classified_listings_section_chk', sql`${t.section} in ('vehicles', 'real-estate')`),
    check('classified_listings_category_chk', sql`${t.categorySlug} in ('cars-for-sale', 'cars-for-rent', 'motorcycles-vehicles', 'commercial-vehicles', 'vehicles-other', 'apartments-sale', 'apartments-rent', 'villas', 'commercial-property', 'land', 'vacation-homes', 'real-estate-other')`),
    enumCheck('classified_listings_status_chk', t.status, CLASSIFIED_STATUSES),
    check('classified_listings_title_chk', sql`char_length(${t.title}) between 3 and 120`),
    check('classified_listings_desc_chk', sql`char_length(${t.description}) between 30 and 2000`),
    check('classified_listings_price_chk', sql`${t.pricePiasters} >= 0`),
    check('classified_listings_area_chk', sql`char_length(${t.area}) between 2 and 100`),
  ],
);

export const classifiedListingImages = pgTable(
  'classified_listing_images',
  {
    id: uuid().primaryKey().defaultRandom(),
    listingId: uuid()
      .notNull()
      .references(() => classifiedListings.id, { onDelete: 'cascade' }),
    fileId: uuid()
      .notNull()
      .references(() => files.id),
    sortOrder: integer().notNull().default(0),
    createdAt: createdAt(),
  },
  (t) => [index('classified_listing_images_listing_idx').on(t.listingId, t.sortOrder)],
);

/** «اطلب رقم التليفون»: the advertiser approves/declines from the conversation; the phone is never public. */
export const PHONE_REVEAL_STATUSES = ['PENDING', 'APPROVED', 'DECLINED'] as const;
export type PhoneRevealStatus = (typeof PHONE_REVEAL_STATUSES)[number];

export const classifiedPhoneReveals = pgTable(
  'classified_phone_reveals',
  {
    id: uuid().primaryKey().defaultRandom(),
    listingId: uuid()
      .notNull()
      .references(() => classifiedListings.id, { onDelete: 'cascade' }),
    requesterUserId: uuid()
      .notNull()
      .references(() => users.id),
    status: text({ enum: PHONE_REVEAL_STATUSES }).notNull().default('PENDING'),
    decidedAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [
    index('classified_phone_reveals_listing_idx').on(t.listingId, t.status),
    index('classified_phone_reveals_requester_idx').on(t.requesterUserId, t.status),
    uniqueIndex('classified_phone_reveals_open_uq').on(t.listingId, t.requesterUserId).where(sql`${t.status} = 'PENDING'`),
    enumCheck('classified_phone_reveals_status_chk', t.status, PHONE_REVEAL_STATUSES),
  ],
);

/** «احفظ» on a listing (the product wishlist is product-bound, so listings get their own). */
export const classifiedFavorites = pgTable(
  'classified_favorites',
  {
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    listingId: uuid()
      .notNull()
      .references(() => classifiedListings.id, { onDelete: 'cascade' }),
    createdAt: createdAt(),
  },
  (t) => [primaryKey({ columns: [t.userId, t.listingId] })],
);
