import { sql } from 'drizzle-orm';
import { bigint, check, date, index, integer, pgTable, primaryKey, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, ts } from './_helpers';
import { products } from './catalog';
import { users } from './identity';

/**
 * PKG-QA-SELLERSTATS-01: public product Q&A.
 * A question is PUBLISHED immediately when it passes the contact-info and profanity filters;
 * anything caught by a filter stays PENDING until a moderator publishes or rejects it (safety.review).
 * REJECTED/HIDDEN are terminal moderation outcomes that are never shown publicly.
 */
export const QA_STATUSES = ['PENDING', 'PUBLISHED', 'REJECTED', 'HIDDEN'] as const;
export type QaStatus = (typeof QA_STATUSES)[number];
/** Why a question/answer was held for review instead of publishing directly. */
export const QA_HOLD_REASONS = ['CONTACT_INFO', 'PROFANITY'] as const;
export type QaHoldReason = (typeof QA_HOLD_REASONS)[number];
export const QA_ANSWERER_TYPES = ['SELLER', 'VERIFIED_BUYER'] as const;
export type QaAnswererType = (typeof QA_ANSWERER_TYPES)[number];

export const productQuestions = pgTable(
  'product_questions',
  {
    id: uuid().primaryKey().defaultRandom(),
    productId: uuid()
      .notNull()
      .references(() => products.id),
    askerUserId: uuid()
      .notNull()
      .references(() => users.id),
    questionText: text().notNull(),
    status: text({ enum: QA_STATUSES }).notNull().default('PENDING'),
    holdReason: text({ enum: QA_HOLD_REASONS }),
    helpfulCount: integer().notNull().default(0),
    /** First PUBLISHED answer time — the seller's average response time is computed from this. */
    firstAnsweredAt: ts(),
    moderatedBy: uuid().references(() => users.id),
    moderatedAt: ts(),
    moderationNote: text(),
    createdAt: createdAt(),
  },
  (t) => [
    index('product_questions_product_idx').on(t.productId, t.status, t.createdAt),
    index('product_questions_asker_idx').on(t.askerUserId, t.createdAt),
    index('product_questions_status_idx').on(t.status, t.createdAt),
    enumCheck('product_questions_status_chk', t.status, QA_STATUSES),
    enumCheck('product_questions_hold_chk', t.holdReason, QA_HOLD_REASONS),
    check('product_questions_text_chk', sql`char_length(${t.questionText}) between 10 and 300`),
    check('product_questions_helpful_chk', sql`${t.helpfulCount} >= 0`),
  ],
);

export const productAnswers = pgTable(
  'product_answers',
  {
    id: uuid().primaryKey().defaultRandom(),
    questionId: uuid()
      .notNull()
      .references(() => productQuestions.id),
    answererUserId: uuid()
      .notNull()
      .references(() => users.id),
    answererType: text({ enum: QA_ANSWERER_TYPES }).notNull(),
    answerText: text().notNull(),
    status: text({ enum: QA_STATUSES }).notNull().default('PENDING'),
    holdReason: text({ enum: QA_HOLD_REASONS }),
    helpfulCount: integer().notNull().default(0),
    moderatedBy: uuid().references(() => users.id),
    moderatedAt: ts(),
    moderationNote: text(),
    createdAt: createdAt(),
  },
  (t) => [
    index('product_answers_question_idx').on(t.questionId, t.status, t.createdAt),
    index('product_answers_answerer_idx').on(t.answererUserId, t.createdAt),
    index('product_answers_status_idx').on(t.status, t.createdAt),
    enumCheck('product_answers_type_chk', t.answererType, QA_ANSWERER_TYPES),
    enumCheck('product_answers_status_chk', t.status, QA_STATUSES),
    enumCheck('product_answers_hold_chk', t.holdReason, QA_HOLD_REASONS),
    check('product_answers_text_chk', sql`char_length(${t.answerText}) between 2 and 500`),
    check('product_answers_helpful_chk', sql`${t.helpfulCount} >= 0`),
  ],
);

/** «مفيد» — one vote per user per question or answer (never self-votes; enforced in the service). */
export const qaHelpfulVotes = pgTable(
  'qa_helpful_votes',
  {
    id: uuid().primaryKey().defaultRandom(),
    voterUserId: uuid()
      .notNull()
      .references(() => users.id),
    questionId: uuid().references(() => productQuestions.id),
    answerId: uuid().references(() => productAnswers.id),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('qa_helpful_question_uq').on(t.voterUserId, t.questionId).where(sql`${t.questionId} is not null`),
    uniqueIndex('qa_helpful_answer_uq').on(t.voterUserId, t.answerId).where(sql`${t.answerId} is not null`),
    check('qa_helpful_one_target_chk', sql`(${t.questionId} is not null) <> (${t.answerId} is not null)`),
  ],
);

/**
 * PKG-QA-SELLERSTATS-01: daily product page views (aggregate only — nothing about visitors is stored).
 * Written by the `qa.flush_product_views` job from an in-memory buffer, never per request.
 */
export const productViewDaily = pgTable(
  'product_view_daily',
  {
    productId: uuid()
      .notNull()
      .references(() => products.id),
    day: date({ mode: 'string' }).notNull(),
    views: bigint({ mode: 'number' }).notNull().default(0),
  },
  (t) => [primaryKey({ columns: [t.productId, t.day] }), check('product_view_daily_views_chk', sql`${t.views} >= 0`)],
);
