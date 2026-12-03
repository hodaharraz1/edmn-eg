import { sql } from 'drizzle-orm';
import { check, index, pgTable, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, ts } from './_helpers';
import { products } from './catalog';
import { classifiedListings } from './classifieds';
import { users } from './identity';
import { productAnswers, productQuestions } from './qa';
import { sellers } from './sellers';

/**
 * User safety (App Store guideline 1.2): reports on listings, stores and users, and per-user blocks.
 * Reports are an audited review queue; a block is the blocker's own choice and never touches money, orders or deals.
 */
export const CONTENT_REPORT_TARGETS = ['PRODUCT', 'SELLER', 'USER', 'QUESTION', 'ANSWER', 'LISTING'] as const; // PKG-QA-SELLERSTATS-01: QUESTION/ANSWER; PKG-CLASSIFIEDS-01: LISTING
export type ContentReportTarget = (typeof CONTENT_REPORT_TARGETS)[number];
export const CONTENT_REPORT_REASONS = ['SCAM', 'PROHIBITED_ITEM', 'COUNTERFEIT', 'INAPPROPRIATE', 'HARASSMENT', 'WRONG_INFO', 'OTHER'] as const;
export type ContentReportReason = (typeof CONTENT_REPORT_REASONS)[number];
/** NEW = just filed, UNDER_REVIEW = a moderator took it, REMOVED = content/account action taken, REJECTED = no action. */
export const CONTENT_REPORT_STATUSES = ['NEW', 'UNDER_REVIEW', 'REMOVED', 'REJECTED'] as const;
export type ContentReportStatus = (typeof CONTENT_REPORT_STATUSES)[number];

export const contentReports = pgTable(
  'content_reports',
  {
    id: uuid().primaryKey().defaultRandom(),
    reporterUserId: uuid()
      .notNull()
      .references(() => users.id),
    targetType: text({ enum: CONTENT_REPORT_TARGETS }).notNull(),
    productId: uuid().references(() => products.id),
    sellerId: uuid().references(() => sellers.id),
    targetUserId: uuid().references(() => users.id),
    /** PKG-QA-SELLERSTATS-01: a reported question or answer. */
    questionId: uuid().references(() => productQuestions.id),
    answerId: uuid().references(() => productAnswers.id),
    /** PKG-CLASSIFIEDS-01: a reported classified listing. */
    listingId: uuid().references(() => classifiedListings.id),
    reason: text({ enum: CONTENT_REPORT_REASONS }).notNull(),
    note: text(),
    status: text({ enum: CONTENT_REPORT_STATUSES }).notNull().default('NEW'),
    handledBy: uuid().references(() => users.id),
    handledAt: ts(),
    resolutionNote: text(),
    createdAt: createdAt(),
  },
  (t) => [
    index('content_reports_status_idx').on(t.status, t.createdAt),
    index('content_reports_reporter_idx').on(t.reporterUserId, t.createdAt),
    // One report per reporter and target while it is still open; a decided one may be filed again.
    uniqueIndex('content_reports_open_product_uq').on(t.reporterUserId, t.productId).where(sql`${t.productId} is not null and ${t.status} in ('NEW','UNDER_REVIEW')`),
    uniqueIndex('content_reports_open_seller_uq').on(t.reporterUserId, t.sellerId).where(sql`${t.targetType} = 'SELLER' and ${t.status} in ('NEW','UNDER_REVIEW')`),
    uniqueIndex('content_reports_open_user_uq').on(t.reporterUserId, t.targetUserId).where(sql`${t.targetType} = 'USER' and ${t.status} in ('NEW','UNDER_REVIEW')`),
    uniqueIndex('content_reports_open_question_uq').on(t.reporterUserId, t.questionId).where(sql`${t.targetType} = 'QUESTION' and ${t.status} in ('NEW','UNDER_REVIEW')`),
    uniqueIndex('content_reports_open_answer_uq').on(t.reporterUserId, t.answerId).where(sql`${t.targetType} = 'ANSWER' and ${t.status} in ('NEW','UNDER_REVIEW')`),
    uniqueIndex('content_reports_open_listing_uq').on(t.reporterUserId, t.listingId).where(sql`${t.targetType} = 'LISTING' and ${t.status} in ('NEW','UNDER_REVIEW')`),
    enumCheck('content_reports_target_chk', t.targetType, CONTENT_REPORT_TARGETS),
    enumCheck('content_reports_reason_chk', t.reason, CONTENT_REPORT_REASONS),
    enumCheck('content_reports_status_chk', t.status, CONTENT_REPORT_STATUSES),
    check('content_reports_note_chk', sql`${t.note} is null or char_length(${t.note}) <= 500`),
    check(
      'content_reports_binding_chk',
      sql`(${t.targetType} = 'PRODUCT' and ${t.productId} is not null and ${t.targetUserId} is null and ${t.questionId} is null and ${t.answerId} is null and ${t.listingId} is null)
       or (${t.targetType} = 'SELLER' and ${t.sellerId} is not null and ${t.productId} is null and ${t.targetUserId} is null and ${t.questionId} is null and ${t.answerId} is null and ${t.listingId} is null)
       or (${t.targetType} = 'USER' and ${t.targetUserId} is not null and ${t.productId} is null and ${t.sellerId} is null and ${t.questionId} is null and ${t.answerId} is null and ${t.listingId} is null)
       or (${t.targetType} = 'QUESTION' and ${t.questionId} is not null and ${t.productId} is null and ${t.sellerId} is null and ${t.targetUserId} is null and ${t.answerId} is null and ${t.listingId} is null)
       or (${t.targetType} = 'ANSWER' and ${t.answerId} is not null and ${t.productId} is null and ${t.sellerId} is null and ${t.targetUserId} is null and ${t.questionId} is null and ${t.listingId} is null)
       or (${t.targetType} = 'LISTING' and ${t.listingId} is not null and ${t.productId} is null and ${t.sellerId} is null and ${t.targetUserId} is null and ${t.questionId} is null and ${t.answerId} is null)`,
    ),
  ],
);

/** A block: the blocker no longer sees the blocked store, and cannot exchange messages with the blocked store or user. */
export const userBlocks = pgTable(
  'user_blocks',
  {
    id: uuid().primaryKey().defaultRandom(),
    blockerUserId: uuid()
      .notNull()
      .references(() => users.id),
    blockedUserId: uuid().references(() => users.id),
    blockedSellerId: uuid().references(() => sellers.id),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('user_blocks_user_uq').on(t.blockerUserId, t.blockedUserId).where(sql`${t.blockedUserId} is not null`),
    uniqueIndex('user_blocks_seller_uq').on(t.blockerUserId, t.blockedSellerId).where(sql`${t.blockedSellerId} is not null`),
    index('user_blocks_blocked_user_idx').on(t.blockedUserId),
    check('user_blocks_one_target_chk', sql`(${t.blockedUserId} is not null) <> (${t.blockedSellerId} is not null)`),
    check('user_blocks_not_self_chk', sql`${t.blockedUserId} is null or ${t.blockedUserId} <> ${t.blockerUserId}`),
  ],
);
