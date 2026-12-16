import { and, asc, desc, eq, inArray, or, sql, type SQL } from 'drizzle-orm';
import { z } from 'zod';
import { audit } from '@/server/audit/audit';
import { enforce } from '@/server/auth/rate-limit';
import { requirePermission, requireSeller, requireUser, type Actor } from '@/server/core/actor';
import { conflict, forbidden, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import {
  productAnswers,
  productQuestions,
  products,
  qaHelpfulVotes,
  sellers,
  sellerOrders,
  orderItems,
  orders,
  userBlocks,
  users,
} from '@/server/db/schema';
import { parse, pageOf } from '@/server/modules/_shared';
import { staffWithPermission } from '@/server/modules/alerts/engine';
import { notify } from '@/server/modules/notifications/notify';
import { QA_HELD_MESSAGE, qaFilter, normalizeForFilter } from './filters';

export { QA_HELD_MESSAGE };

/** Owner spec limits: 5 questions per customer per day, 50 answers per seller per day. */
const LIMITS = { questionsPerDay: 5, sellerAnswersPerDay: 50 };

const questionSchema = z.string().trim().min(10, 'السؤال لازم يبقى 10 حروف على الأقل').max(300, 'السؤال طويل — الحد 300 حرف');
const answerSchema = z.string().trim().min(2, 'الرد قصير أوي').max(500, 'الرد طويل — الحد 500 حرف');

export interface AskResult {
  id: string;
  status: 'PUBLISHED' | 'PENDING';
  /** Writer-facing note when the question was held (the off-platform / profanity rule). */
  heldMessage: string | null;
}

/** A block in either direction between a user and the product's seller (owner account). */
async function blockExists(tx: DbOrTx, userA: string, userB: string, sellerId: string): Promise<boolean> {
  const [b] = await tx
    .select({ id: userBlocks.id })
    .from(userBlocks)
    .where(
      or(
        and(eq(userBlocks.blockerUserId, userA), or(eq(userBlocks.blockedUserId, userB), eq(userBlocks.blockedSellerId, sellerId))),
        and(eq(userBlocks.blockerUserId, userB), or(eq(userBlocks.blockedUserId, userA), eq(userBlocks.blockedSellerId, sellerId))),
      ),
    )
    .limit(1);
  return !!b;
}

/** Questions the viewer must not see: asked by users with a block either way against the viewer. */
function notBlockedByViewer(viewerId: string | null): SQL | undefined {
  if (!viewerId) return undefined;
  return sql`not exists (
    select 1 from user_blocks ub
    where (ub.blocker_user_id = ${viewerId} and ub.blocked_user_id = ${productQuestions.askerUserId})
       or (ub.blocked_user_id = ${viewerId} and ub.blocker_user_id = ${productQuestions.askerUserId})
  )`;
}

async function loadLiveProduct(tx: DbOrTx, productId: string) {
  const [p] = await tx
    .select({ id: products.id, slug: products.slug, sellerId: products.sellerId, titleAr: products.titleAr, condition: products.condition, status: products.status })
    .from(products)
    .where(eq(products.id, productId));
  if (!p || p.status !== 'LIVE') throw notFound('المنتج');
  return p;
}

/** Ask a public question on a LIVE product. Signed-in customers with a verified phone only — never guests. */
export async function askQuestion(actor: Actor, productId: string, rawText: unknown): Promise<AskResult> {
  const uid = requireUser(actor);
  const questionText = parse(questionSchema, rawText);
  return db.transaction(async (tx) => {
    const [me] = await tx.select({ phoneVerifiedAt: users.phoneVerifiedAt }).from(users).where(eq(users.id, uid));
    if (!me?.phoneVerifiedAt) throw forbidden('لازم يكون رقم موبايلك متأكد منه علشان تسأل');
    const p = await loadLiveProduct(tx, productId);
    await enforce(`qa:ask:${uid}`, LIMITS.questionsPerDay, 24 * 3600);
    // The same question from the same customer on the same product is never repeated. Compare in JS:
    // normalizeForFilter folds ة/ى/hamza/tatweel/Arabic-Indic digits, which SQL lower() does not.
    const normalized = normalizeForFilter(questionText).replace(/\s+/g, ' ').trim();
    const asked = await tx
      .select({ id: productQuestions.id, text: productQuestions.questionText })
      .from(productQuestions)
      .where(and(eq(productQuestions.productId, p.id), eq(productQuestions.askerUserId, uid)));
    if (asked.some((q) => normalizeForFilter(q.text).replace(/\s+/g, ' ').trim() === normalized)) {
      throw conflict('سألت نفس السؤال على المنتج ده قبل كده');
    }
    const hit = qaFilter(questionText);
    const status = hit.held ? 'PENDING' : 'PUBLISHED';
    const [q] = await tx
      .insert(productQuestions)
      .values({ productId: p.id, askerUserId: uid, questionText, status, holdReason: hit.held ? hit.reason : null })
      .returning({ id: productQuestions.id });
    await audit(tx, actor, { action: 'qa.question_asked', entityType: 'product_question', entityId: q.id, newValues: { productId: p.id, status, holdReason: hit.held ? hit.reason : null } });
    if (!hit.held) await notifySellerOfQuestion(tx, p, q.id, uid);
    else await notifyReviewersOfHeldQa(tx, 'QUESTION', q.id);
    return { id: q.id, status, heldMessage: hit.held ? QA_HELD_MESSAGE : null };
  });
}

async function notifySellerOfQuestion(tx: DbOrTx, p: { id: string; sellerId: string; titleAr: string }, questionId: string, askerId: string) {
  const [s] = await tx.select({ owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, p.sellerId));
  if (!s || s.owner === askerId) return;
  // A block either way means the seller neither sees nor is told about the question.
  if (await blockExists(tx, askerId, s.owner, p.sellerId)) return;
  await notify(tx, { event: 'SELLER_NEW_QUESTION', userIds: [s.owner], vars: { product: p.titleAr }, link: `/seller/questions`, dedupeKey: `qa:new-question:${questionId}` });
}

async function notifyReviewersOfHeldQa(tx: DbOrTx, kind: 'QUESTION' | 'ANSWER', id: string) {
  const reviewers = await staffWithPermission(tx, 'safety.review');
  if (!reviewers.length) return;
  await notify(tx, { event: 'QA_HELD_FOR_REVIEW', userIds: reviewers, vars: { kind: kind === 'QUESTION' ? 'سؤال' : 'رد' }, link: '/admin/safety/qa', dedupeKey: `qa:held:${kind}:${id}` });
}

/** True when the user bought this product and the order was delivered («اشترى المنتج»). */
async function isVerifiedBuyer(tx: DbOrTx, userId: string, productId: string): Promise<boolean> {
  const [row] = await tx
    .select({ id: orderItems.id })
    .from(orderItems)
    .innerJoin(sellerOrders, eq(orderItems.sellerOrderId, sellerOrders.id))
    .innerJoin(orders, eq(sellerOrders.orderId, orders.id))
    .where(and(eq(orderItems.productId, productId), eq(orders.customerId, userId), sql`${sellerOrders.status} in ('DELIVERED','COMPLETED')`))
    .limit(1);
  return !!row;
}

export interface AnswerResult {
  id: string;
  status: 'PUBLISHED' | 'PENDING';
  heldMessage: string | null;
  answererType: 'SELLER' | 'VERIFIED_BUYER';
}

/** Answer a published question: the product's seller, or a buyer whose order of this product was delivered. */
export async function answerQuestion(actor: Actor, questionId: string, rawText: unknown): Promise<AnswerResult> {
  const uid = requireUser(actor);
  const answerText = parse(answerSchema, rawText);
  return db.transaction(async (tx) => {
    const [q] = await tx
      .select({ id: productQuestions.id, productId: productQuestions.productId, askerUserId: productQuestions.askerUserId, status: productQuestions.status, firstAnsweredAt: productQuestions.firstAnsweredAt })
      .from(productQuestions)
      .where(eq(productQuestions.id, questionId));
    if (!q || q.status !== 'PUBLISHED') throw notFound('السؤال');
    const p = await loadLiveProduct(tx, q.productId);
    const [s] = await tx.select({ owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, p.sellerId));
    let answererType: 'SELLER' | 'VERIFIED_BUYER';
    if (s?.owner === uid || actor.sellerId === p.sellerId) {
      answererType = 'SELLER';
      await enforce(`qa:answer:${uid}`, LIMITS.sellerAnswersPerDay, 24 * 3600);
    } else if (await isVerifiedBuyer(tx, uid, p.id)) {
      answererType = 'VERIFIED_BUYER';
    } else {
      throw forbidden('الرد متاح للبائع أو لعميل اشترى المنتج واتسلّم طلبه بس');
    }
    // Block rule (owner spec 6): with a block either way, the other side cannot answer.
    if (await blockExists(tx, uid, q.askerUserId, p.sellerId)) throw forbidden('مش متاح');
    const hit = qaFilter(answerText);
    const status = hit.held ? 'PENDING' : 'PUBLISHED';
    const [a] = await tx
      .insert(productAnswers)
      .values({ questionId: q.id, answererUserId: uid, answererType, answerText, status, holdReason: hit.held ? hit.reason : null })
      .returning({ id: productAnswers.id });
    await audit(tx, actor, { action: 'qa.answer_posted', entityType: 'product_answer', entityId: a.id, newValues: { questionId: q.id, answererType, status, holdReason: hit.held ? hit.reason : null } });
    if (!hit.held) {
      if (!q.firstAnsweredAt) await tx.update(productQuestions).set({ firstAnsweredAt: new Date() }).where(eq(productQuestions.id, q.id));
      if (q.askerUserId !== uid) {
        await notify(tx, { event: 'QUESTION_ANSWERED', userIds: [q.askerUserId], vars: { product: p.titleAr }, link: `/product/${p.slug}#qa`, dedupeKey: `qa:answered:${a.id}` });
      }
    } else {
      await notifyReviewersOfHeldQa(tx, 'ANSWER', a.id);
    }
    return { id: a.id, status, heldMessage: hit.held ? QA_HELD_MESSAGE : null, answererType };
  });
}

/** «مفيد 👍» — one vote per user per question or answer; self-votes and repeats are refused. */
export async function voteHelpful(actor: Actor, target: { questionId: string } | { answerId: string }): Promise<{ helpfulCount: number }> {
  const uid = requireUser(actor);
  return db.transaction(async (tx) => {
    let ownerId: string;
    let table: typeof productQuestions | typeof productAnswers;
    let id: string;
    if ('questionId' in target) {
      const [q] = await tx.select({ id: productQuestions.id, asker: productQuestions.askerUserId, status: productQuestions.status }).from(productQuestions).where(eq(productQuestions.id, target.questionId));
      if (!q || q.status !== 'PUBLISHED') throw notFound('السؤال');
      ownerId = q.asker;
      table = productQuestions;
      id = q.id;
    } else {
      const [a] = await tx.select({ id: productAnswers.id, answerer: productAnswers.answererUserId, status: productAnswers.status }).from(productAnswers).where(eq(productAnswers.id, target.answerId));
      if (!a || a.status !== 'PUBLISHED') throw notFound('الرد');
      ownerId = a.answerer;
      table = productAnswers;
      id = a.id;
    }
    if (ownerId === uid) throw validation('مينفعش تصوّت على كلامك');
    const values: typeof qaHelpfulVotes.$inferInsert = { voterUserId: uid };
    if ('questionId' in target) values.questionId = id;
    else values.answerId = id;
    const [v] = await tx.insert(qaHelpfulVotes).values(values).onConflictDoNothing().returning({ id: qaHelpfulVotes.id });
    if (!v) throw conflict('صوّتت «مفيد» على ده قبل كده');
    const [updated] = await tx
      .update(table)
      .set({ helpfulCount: sql`${table.helpfulCount} + 1` })
      .where(eq(table.id, id))
      .returning({ helpfulCount: table.helpfulCount });
    return { helpfulCount: updated.helpfulCount };
  });
}

/* ───────────────────────── Reads ───────────────────────── */

export interface PublicAnswer {
  id: string;
  answerText: string;
  answererType: 'SELLER' | 'VERIFIED_BUYER';
  answererFirstName: string;
  helpfulCount: number;
  createdAt: string;
}
export interface PublicQuestion {
  id: string;
  questionText: string;
  askerFirstName: string;
  helpfulCount: number;
  createdAt: string;
  answers: PublicAnswer[];
}

const firstName = sql<string>`nullif(split_part(${users.fullName}, ' ', 1), '')`;

/** Published Q&A for a product page. Only first names ever leave the server (owner SEO/privacy rule). */
export async function listProductQuestions(productId: string, viewer: Actor, opts: { page?: unknown; search?: string | null; answeredOnly?: boolean } = {}) {
  const { page, limit, offset } = pageOf(opts.page, 20);
  const viewerId = viewer.userId;
  const conds: (SQL | undefined)[] = [eq(productQuestions.productId, productId), eq(productQuestions.status, 'PUBLISHED'), notBlockedByViewer(viewerId)];
  const search = (opts.search ?? '').trim();
  if (search) conds.push(sql`${productQuestions.questionText} ilike ${'%' + search.replace(/[%_]/g, '') + '%'}`);
  if (opts.answeredOnly) conds.push(sql`${productQuestions.firstAnsweredAt} is not null`);
  const rows = await db
    .select({ id: productQuestions.id, questionText: productQuestions.questionText, helpfulCount: productQuestions.helpfulCount, createdAt: productQuestions.createdAt, firstAnsweredAt: productQuestions.firstAnsweredAt, askerFirstName: firstName })
    .from(productQuestions)
    .innerJoin(users, eq(productQuestions.askerUserId, users.id))
    .where(and(...conds))
    .orderBy(sql`(${productQuestions.firstAnsweredAt} is not null) desc`, desc(productQuestions.helpfulCount), desc(productQuestions.createdAt))
    .limit(limit)
    .offset(offset);
  const ids = rows.map((r) => r.id);
  const answers = ids.length
    ? await db
        .select({ id: productAnswers.id, questionId: productAnswers.questionId, answerText: productAnswers.answerText, answererType: productAnswers.answererType, helpfulCount: productAnswers.helpfulCount, createdAt: productAnswers.createdAt, answererFirstName: firstName })
        .from(productAnswers)
        .innerJoin(users, eq(productAnswers.answererUserId, users.id))
        .where(and(inArray(productAnswers.questionId, ids), eq(productAnswers.status, 'PUBLISHED')))
        .orderBy(asc(productAnswers.answererType), desc(productAnswers.helpfulCount), productAnswers.createdAt)
    : [];
  const byQ = new Map<string, PublicAnswer[]>();
  for (const a of answers) {
    const list = byQ.get(a.questionId) ?? [];
    list.push({ id: a.id, answerText: a.answerText, answererType: a.answererType, answererFirstName: a.answererFirstName ?? 'عميل', helpfulCount: a.helpfulCount, createdAt: a.createdAt.toISOString() });
    byQ.set(a.questionId, list);
  }
  const [{ n }] = await db.select({ n: sql<number>`count(*)::int` }).from(productQuestions).where(and(...conds));
  return {
    total: n,
    page,
    limit,
    questions: rows.map((r) => ({ id: r.id, questionText: r.questionText, askerFirstName: r.askerFirstName ?? 'عميل', helpfulCount: r.helpfulCount, createdAt: r.createdAt.toISOString(), answers: byQ.get(r.id) ?? [] })),
  };
}

/** «أسئلتي» — the customer's own questions with their moderation state and answers. */
export async function myQuestions(actor: Actor, opts: { page?: unknown } = {}) {
  const uid = requireUser(actor);
  const { page, limit, offset } = pageOf(opts.page, 20);
  const rows = await db
    .select({ id: productQuestions.id, questionText: productQuestions.questionText, status: productQuestions.status, holdReason: productQuestions.holdReason, helpfulCount: productQuestions.helpfulCount, createdAt: productQuestions.createdAt, productId: productQuestions.productId, productTitle: products.titleAr, slug: products.slug })
    .from(productQuestions)
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .where(eq(productQuestions.askerUserId, uid))
    .orderBy(desc(productQuestions.createdAt))
    .limit(limit)
    .offset(offset);
  return { page, limit, questions: rows.map((r) => ({ ...r, createdAt: r.createdAt.toISOString() })) };
}

/** Seller inbox: questions on the seller's products, unanswered first, blocks hidden. */
export async function sellerInbox(actor: Actor, opts: { page?: unknown } = {}) {
  const sellerId = requireSeller(actor);
  const uid = requireUser(actor);
  const { page, limit, offset } = pageOf(opts.page, 20);
  const conds: (SQL | undefined)[] = [
    eq(products.sellerId, sellerId),
    eq(productQuestions.status, 'PUBLISHED'),
    // Block rule: neither direction sees the question.
    sql`not exists (
      select 1 from user_blocks ub
      where (ub.blocker_user_id = ${uid} and (ub.blocked_user_id = ${productQuestions.askerUserId}))
         or (ub.blocker_user_id = ${productQuestions.askerUserId} and (ub.blocked_user_id = ${uid} or ub.blocked_seller_id = ${sellerId}))
    )`,
  ];
  const rows = await db
    .select({ id: productQuestions.id, questionText: productQuestions.questionText, helpfulCount: productQuestions.helpfulCount, createdAt: productQuestions.createdAt, firstAnsweredAt: productQuestions.firstAnsweredAt, productId: products.id, productTitle: products.titleAr, askerFirstName: firstName })
    .from(productQuestions)
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .innerJoin(users, eq(productQuestions.askerUserId, users.id))
    .where(and(...conds))
    .orderBy(sql`(${productQuestions.firstAnsweredAt} is null) desc`, desc(productQuestions.createdAt))
    .limit(limit)
    .offset(offset);
  const [{ pending, total }] = await db
    .select({ pending: sql<number>`count(*) filter (where ${productQuestions.firstAnsweredAt} is null)::int`, total: sql<number>`count(*)::int` })
    .from(productQuestions)
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .where(and(...conds));
  const answers = rows.length
    ? await db
        .select({ id: productAnswers.id, questionId: productAnswers.questionId, answerText: productAnswers.answerText, answererType: productAnswers.answererType, createdAt: productAnswers.createdAt })
        .from(productAnswers)
        .where(and(inArray(productAnswers.questionId, rows.map((r) => r.id)), eq(productAnswers.status, 'PUBLISHED')))
    : [];
  const byQ = new Map<string, typeof answers>();
  for (const a of answers) {
    const list = byQ.get(a.questionId) ?? [];
    list.push(a);
    byQ.set(a.questionId, list);
  }
  return {
    page,
    limit,
    total,
    pendingCount: pending,
    avgFirstResponseMinutes: await sellerAvgResponseMinutes(sellerId),
    questions: rows.map((r) => ({
      id: r.id,
      questionText: r.questionText,
      helpfulCount: r.helpfulCount,
      createdAt: r.createdAt.toISOString(),
      answered: r.firstAnsweredAt != null,
      productId: r.productId,
      productTitle: r.productTitle,
      askerFirstName: r.askerFirstName ?? 'عميل',
      answers: (byQ.get(r.id) ?? []).map((a) => ({ ...a, createdAt: a.createdAt.toISOString() })),
    })),
  };
}

/** Average minutes from question to first published answer (last 90 days) — feeds the seller dashboard. */
export async function sellerAvgResponseMinutes(sellerId: string): Promise<number | null> {
  const [{ avg }] = await db
    .select({ avg: sql<number | null>`round(avg(extract(epoch from (${productQuestions.firstAnsweredAt} - ${productQuestions.createdAt})) / 60)::numeric, 1)` })
    .from(productQuestions)
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .where(and(eq(products.sellerId, sellerId), sql`${productQuestions.firstAnsweredAt} is not null`, sql`${productQuestions.createdAt} > now() - interval '90 days'`));
  return avg === null ? null : Number(avg);
}

/* ───────────────────────── Moderation (safety.review) ───────────────────────── */

export async function adminHeldQueue(actor: Actor, opts: { page?: unknown } = {}) {
  requirePermission(actor, 'safety.review');
  const { page, limit, offset } = pageOf(opts.page, 20);
  const questions = await db
    .select({ id: productQuestions.id, kind: sql<'QUESTION'>`'QUESTION'`, text: productQuestions.questionText, holdReason: productQuestions.holdReason, createdAt: productQuestions.createdAt, productTitle: products.titleAr, authorFirstName: firstName })
    .from(productQuestions)
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .innerJoin(users, eq(productQuestions.askerUserId, users.id))
    .where(eq(productQuestions.status, 'PENDING'))
    .orderBy(productQuestions.createdAt)
    .limit(limit)
    .offset(offset);
  const answers = await db
    .select({ id: productAnswers.id, kind: sql<'ANSWER'>`'ANSWER'`, text: productAnswers.answerText, holdReason: productAnswers.holdReason, createdAt: productAnswers.createdAt, productTitle: products.titleAr, authorFirstName: firstName })
    .from(productAnswers)
    .innerJoin(productQuestions, eq(productAnswers.questionId, productQuestions.id))
    .innerJoin(products, eq(productQuestions.productId, products.id))
    .innerJoin(users, eq(productAnswers.answererUserId, users.id))
    .where(eq(productAnswers.status, 'PENDING'))
    .orderBy(productAnswers.createdAt)
    .limit(limit)
    .offset(offset);
  const items = [...questions, ...answers].sort((a, b) => a.createdAt.getTime() - b.createdAt.getTime());
  return { page, limit, items: items.map((i) => ({ ...i, createdAt: i.createdAt.toISOString() })) };
}

/** Publish / reject / hide a held (or published) question or answer. Mandatory reason; every decision audited. */
export async function moderateQa(actor: Actor, target: { questionId: string } | { answerId: string }, decision: 'PUBLISH' | 'REJECT' | 'HIDE', reason: string) {
  requirePermission(actor, 'safety.review');
  const why = (reason ?? '').trim();
  if (why.length < 3) throw validation('لازم تكتب سبب القرار');
  const newStatus = decision === 'PUBLISH' ? 'PUBLISHED' : decision === 'REJECT' ? 'REJECTED' : 'HIDDEN';
  return db.transaction(async (tx) => {
    if ('questionId' in target) {
      const [q] = await tx.select().from(productQuestions).where(eq(productQuestions.id, target.questionId));
      if (!q) throw notFound('السؤال');
      await tx.update(productQuestions).set({ status: newStatus, moderatedBy: actor.userId ?? null, moderatedAt: new Date(), moderationNote: why }).where(eq(productQuestions.id, q.id));
      await audit(tx, actor, { action: 'qa.question_moderated', entityType: 'product_question', entityId: q.id, oldValues: { status: q.status }, newValues: { status: newStatus }, reason: why });
      if (newStatus === 'PUBLISHED' && q.status === 'PENDING') {
        const [p] = await tx.select({ id: products.id, sellerId: products.sellerId, titleAr: products.titleAr }).from(products).where(eq(products.id, q.productId));
        if (p) await notifySellerOfQuestion(tx, p, q.id, q.askerUserId);
      }
    } else {
      const [a] = await tx.select().from(productAnswers).where(eq(productAnswers.id, target.answerId));
      if (!a) throw notFound('الرد');
      await tx.update(productAnswers).set({ status: newStatus, moderatedBy: actor.userId ?? null, moderatedAt: new Date(), moderationNote: why }).where(eq(productAnswers.id, a.id));
      await audit(tx, actor, { action: 'qa.answer_moderated', entityType: 'product_answer', entityId: a.id, oldValues: { status: a.status }, newValues: { status: newStatus }, reason: why });
      if (newStatus === 'PUBLISHED' && a.status === 'PENDING') {
        const [q] = await tx.select().from(productQuestions).where(eq(productQuestions.id, a.questionId));
        if (q) {
          if (!q.firstAnsweredAt) await tx.update(productQuestions).set({ firstAnsweredAt: new Date() }).where(eq(productQuestions.id, q.id));
          if (q.askerUserId !== a.answererUserId) {
            const [p] = await tx.select({ titleAr: products.titleAr, slug: products.slug }).from(products).where(eq(products.id, q.productId));
            await notify(tx, { event: 'QUESTION_ANSWERED', userIds: [q.askerUserId], vars: { product: p?.titleAr ?? '' }, link: p ? `/product/${p.slug}#qa` : undefined, dedupeKey: `qa:answered:${a.id}` });
          }
        }
      }
    }
    return { status: newStatus };
  });
}

/**
 * Can this viewer publicly answer questions on this product? The seller (owner or staff) or a
 * verified buyer with a delivered order containing it. Used to decide whether to render the
 * answer form; answerQuestion re-checks the same rule server-side.
 */
export async function viewerCanAnswerOnProduct(actor: Actor, productId: string): Promise<'SELLER' | 'VERIFIED_BUYER' | null> {
  const uid = actor.userId;
  if (!uid) return null;
  const [p] = await db.select({ sellerId: products.sellerId }).from(products).where(eq(products.id, productId)).limit(1);
  if (!p) return null;
  if (actor.sellerId === p.sellerId) return 'SELLER';
  const [s] = await db.select({ owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, p.sellerId)).limit(1);
  if (s?.owner === uid) return 'SELLER';
  return (await isVerifiedBuyer(db, uid, productId)) ? 'VERIFIED_BUYER' : null;
}
