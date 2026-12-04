import { bigint, customType, index, integer, pgTable, primaryKey, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, ts } from './_helpers';
import { users } from './identity';

export const FILE_VISIBILITIES = ['PUBLIC', 'PRIVATE'] as const;
export const FILE_PURPOSES = [
  'PRODUCT_IMAGE',
  'STORE_LOGO',
  'STORE_BANNER',
  'CATEGORY_IMAGE',
  'BRAND_LOGO',
  'CMS_IMAGE',
  'REVIEW_PHOTO',
  'SELLER_DOCUMENT',
  'PAYMENT_PROOF',
  'SHIPPING_WAYBILL',
  'RETURN_EVIDENCE',
  'DISPUTE_EVIDENCE',
  'DEAL_EVIDENCE',
  'WITHDRAWAL_PROOF',
  'REFUND_PROOF',
  'SUPPORT_ATTACHMENT',
  'MESSAGE_ATTACHMENT',
  /** National ID front/back for the global identity verification (highly sensitive, private, audited). */
  'IDENTITY_DOCUMENT',
  /** Used-product condition evidence that must not be public (identifier photos, deal evidence, inspection reports). */
  'CONDITION_EVIDENCE',
  /** PKG-SHIPPING-01: generated «إيصال طلب» PDF — private, readable by order owner, order sellers and staff with orders.view. */
  'ORDER_RECEIPT',
] as const;
export type FilePurpose = (typeof FILE_PURPOSES)[number];
/**
 * Malware scanning lifecycle. UNSCANNED = no scanner was active at upload (honest, never shown as clean).
 * With a scanner: QUARANTINED → SCANNING → CLEAN | INFECTED | REJECTED | SCAN_FAILED. Only CLEAN (or UNSCANNED
 * where the environment does not require scanning) is ever served.
 */
export const FILE_SCAN_STATUSES = ['UNSCANNED', 'QUARANTINED', 'SCANNING', 'CLEAN', 'INFECTED', 'REJECTED', 'SCAN_FAILED'] as const;

/**
 * Metadata for every stored object. PRIVATE files are never reachable by a predictable URL:
 * they are streamed by /api/files/[id] only after an authorization check bound to `purpose`.
 */
export const files = pgTable(
  'files',
  {
    id: uuid().primaryKey().defaultRandom(),
    visibility: text({ enum: FILE_VISIBILITIES }).notNull(),
    purpose: text({ enum: FILE_PURPOSES }).notNull(),
    storageKey: text().notNull(),
    mimeType: text().notNull(),
    sizeBytes: bigint({ mode: 'number' }).notNull(),
    sha256: text().notNull(),
    width: integer(),
    height: integer(),
    /** For images: storage keys of derived renditions {thumb, medium} */
    variantKeys: text().array(),
    originalName: text(), // display only — never used to build paths
    ownerUserId: uuid().references(() => users.id),
    createdAt: createdAt(),
    deletedAt: ts(),
    /** Reserved: set if the stored bytes are ever removed for good by an owner-decided purge (none runs today, owner decision 2026-11-25). */
    purgedAt: ts(),
    scanStatus: text({ enum: FILE_SCAN_STATUSES }).notNull().default('UNSCANNED'),
    scannedAt: ts(),
    scanEngine: text(),
    scanDetail: text(),
  },
  (t) => [
    enumCheck('files_scan_status_chk', t.scanStatus, FILE_SCAN_STATUSES),
    uniqueIndex('files_storage_key_uq').on(t.storageKey),
    index('files_owner_idx').on(t.ownerUserId),
    enumCheck('files_visibility_chk', t.visibility, FILE_VISIBILITIES),
    enumCheck('files_purpose_chk', t.purpose, FILE_PURPOSES),
  ],
);

const bytea = customType<{ data: Buffer; driverData: Buffer }>({ dataType: () => 'bytea' });

/**
 * Object bytes for STORAGE_DRIVER=database (hosts without a persistent disk, e.g. free staging).
 * Same keys and visibility split as the disk driver; access control stays in the `files` rules.
 */
export const storedObjects = pgTable(
  'stored_objects',
  {
    visibility: text({ enum: FILE_VISIBILITIES }).notNull(),
    key: text().notNull(),
    data: bytea().notNull(),
    size: integer().notNull(),
    createdAt: createdAt(),
  },
  (t) => [primaryKey({ columns: [t.visibility, t.key] })],
);
