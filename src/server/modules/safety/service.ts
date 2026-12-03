import { and, desc, eq, inArray, or, sql } from 'drizzle-orm';
import { audit } from '@/server/audit/audit';
import { enforce } from '@/server/auth/rate-limit';
import { hasPermission, requirePermission, requireUser, type Actor } from '@/server/core/actor';
import { conflict, invalidState, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import {
  CONTENT_REPORT_REASONS,
  classifiedListings,
  productAnswers,
  productQuestions,
  CONTENT_REPORT_STATUSES,
  contentReports,
  products,
  sellers,
  stores,
  userBlocks,
  users,
  type ContentReportReason,
  type ContentReportStatus,
} from '@/server/db/schema';
import { moderateProduct } from '@/server/modules/catalog/products';
import { notify } from '@/server/modules/notifications/notify';
import { staffWithPermission } from '@/server/modules/alerts/engine';

/** Arabic (Egyptian) labels for the report reasons: the single source for web, mobile and the admin queue. */
export { CONTENT_REPORT_REASONS, CONTENT_REPORT_STATUSES, CONTENT_REPORT_TARGETS } from '@/server/db/schema';
export const CONTENT_REPORT_REASON_LABELS: Record<ContentReportReason, string> = {
  SCAM: 'نصب أو احتيال',
  PROHIBITED_ITEM: 'منتج ممنوع بيعه',
  COUNTERFEIT: 'منتج مقلّد أو مش أصلي',
  INAPPROPRIATE: 'محتوى مش لائق',
  HARASSMENT: 'إزعاج أو إساءة',
  WRONG_INFO: 'بيانات أو صور مضللة',
  OTHER: 'سبب تاني',
};
export const CONTENT_REPORT_STATUS_LABELS: Record<ContentReportStatus, string> = {
  NEW: 'جديد',
  UNDER_REVIEW: 'تحت المراجعة',
  REMOVED: 'اتشال',
  REJECTED: 'اترفض',
};

const isUuid = (v: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const LIMITS = { reportsPerHour: 20, blocksPerHour: 60 };
const clean = (raw: string | undefined | null, max: number) => (raw ?? '').replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '').trim().slice(0, max);

/* ───────────────────────── Reports (any signed-in user) ───────────────────────── */

export type ReportTargetInput = { type: 'PRODUCT'; id: string } | { type: 'SELLER'; id: string } | { type: 'USER'; id: string } | { type: 'QUESTION'; id: string } | { type: 'ANSWER'; id: string } | { type: 'LISTING'; id: string };

export async function fileReport(actor: Actor, target: ReportTargetInput, input: { reason: string; note?: string | null }) {
  const uid = requireUser(actor);
  if (!isUuid(target.id)) throw notFound();
  if (!(CONTENT_REPORT_REASONS as readonly string[]).includes(input.reason)) throw validation('اختار سبب البلاغ');
  const note = clean(input.note, 500) || null;
  await enforce(`safety:report:${uid}`, LIMITS.reportsPerHour, 3600);
  return db.transaction(async (tx) => {
    const values: typeof contentReports.$inferInsert = { reporterUserId: uid, targetType: target.type, reason: input.reason as ContentReportReason, note };
    if (target.type === 'PRODUCT') {
      const [p] = await tx.select({ id: products.id, sellerId: products.sellerId }).from(products).where(eq(products.id, target.id));
      if (!p) throw notFound('الإعلان');
      const [s] = await tx.select({ owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, p.sellerId));
      if (s?.owner === uid) throw validation('مينفعش تبلّغ عن إعلانك');
      values.productId = p.id;
    } else if (target.type === 'SELLER') {
      const [s] = await tx.select({ id: sellers.id, owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, target.id));
      if (!s) throw notFound('المتجر');
      if (s.owner === uid) throw validation('مينفعش تبلّغ عن متجرك');
      values.sellerId = s.id;
    } else if (target.type === 'USER') {
      if (target.id === uid) throw validation('مينفعش تبلّغ عن نفسك');
      const [u] = await tx.select({ id: users.id }).from(users).where(eq(users.id, target.id));
      if (!u) throw notFound('المستخدم');
      values.targetUserId = u.id;
    } else if (target.type === 'QUESTION') {
      // PKG-QA-SELLERSTATS-01: report a product question.
      const [q] = await tx.select({ id: productQuestions.id, asker: productQuestions.askerUserId }).from(productQuestions).where(eq(productQuestions.id, target.id));
      if (!q) throw notFound('السؤال');
      if (q.asker === uid) throw validation('مينفعش تبلّغ عن سؤالك');
      values.questionId = q.id;
    } else if (target.type === 'LISTING') {
      // PKG-CLASSIFIEDS-01: report a classified listing.
      const [l] = await tx.select({ id: classifiedListings.id, advertiser: classifiedListings.advertiserUserId }).from(classifiedListings).where(eq(classifiedListings.id, target.id));
      if (!l) throw notFound('الإعلان');
      if (l.advertiser === uid) throw validation('مينفعش تبلّغ عن إعلانك');
      values.listingId = l.id;
    } else {
      // PKG-QA-SELLERSTATS-01: report a product answer.
      const [a] = await tx.select({ id: productAnswers.id, answerer: productAnswers.answererUserId }).from(productAnswers).where(eq(productAnswers.id, target.id));
      if (!a) throw notFound('الرد');
      if (a.answerer === uid) throw validation('مينفعش تبلّغ عن ردك');
      values.answerId = a.id;
    }
    const [r] = await tx.insert(contentReports).values(values).onConflictDoNothing().returning();
    if (!r) throw conflict('بلّغت عن ده قبل كده، وفريق اضمن بيراجعه');
    await audit(tx, actor, { action: 'safety.report_filed', entityType: 'content_report', entityId: r.id, newValues: { targetType: target.type, targetId: target.id, reason: input.reason } });
    // PKG-APP-ESSENTIALS-01: tell the safety review team (minus the reporter). The body names the
    // target TYPE only — never the person or content reported.
    const reviewers = (await staffWithPermission(tx, 'safety.review')).filter((id) => id !== uid);
    if (reviewers.length > 0) {
      await notify(tx, {
        event: 'SAFETY_REPORT_FILED',
        userIds: reviewers,
        vars: { target: target.type === 'PRODUCT' ? 'إعلان' : target.type === 'SELLER' ? 'متجر' : 'مستخدم' },
        link: '/admin/safety',
        dedupeKey: `report:${r.id}:filed`,
      });
    }
    return r;
  });
}

/* ───────────────────────── Blocks ───────────────────────── */

export type BlockTarget = { type: 'USER' | 'SELLER'; id: string };

/** Idempotent: blocking twice changes nothing. A block never changes orders, deals or money already in flight. */
/** The apps know a store by its public slug, not its seller id. */
export async function sellerIdOfStoreSlug(slug: string) {
  const [s] = await db.select({ sellerId: stores.sellerId }).from(stores).where(eq(stores.slug, slug));
  if (!s) throw notFound('المتجر');
  return s.sellerId;
}

export async function blockTarget(actor: Actor, target: BlockTarget) {
  const uid = requireUser(actor);
  if (!isUuid(target.id)) throw notFound();
  await enforce(`safety:block:${uid}`, LIMITS.blocksPerHour, 3600);
  await db.transaction(async (tx) => {
    if (target.type === 'USER') {
      if (target.id === uid) throw validation('مينفعش تحظر نفسك');
      const [u] = await tx.select({ id: users.id }).from(users).where(eq(users.id, target.id));
      if (!u) throw notFound('المستخدم');
      const ins = await tx.insert(userBlocks).values({ blockerUserId: uid, blockedUserId: target.id }).onConflictDoNothing().returning({ id: userBlocks.id });
      if (ins.length) await audit(tx, actor, { action: 'safety.user_blocked', entityType: 'user_block', entityId: ins[0].id, newValues: { blockedUserId: target.id } });
    } else {
      const [s] = await tx.select({ id: sellers.id, owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, target.id));
      if (!s) throw notFound('المتجر');
      if (s.owner === uid) throw validation('مينفعش تحظر متجرك');
      const ins = await tx.insert(userBlocks).values({ blockerUserId: uid, blockedSellerId: target.id }).onConflictDoNothing().returning({ id: userBlocks.id });
      if (ins.length) await audit(tx, actor, { action: 'safety.seller_blocked', entityType: 'user_block', entityId: ins[0].id, newValues: { blockedSellerId: target.id } });
    }
  });
  return listMyBlocks(actor);
}

export async function unblockTarget(actor: Actor, target: BlockTarget) {
  const uid = requireUser(actor);
  if (!isUuid(target.id)) throw notFound();
  await db.transaction(async (tx) => {
    const where =
      target.type === 'USER'
        ? and(eq(userBlocks.blockerUserId, uid), eq(userBlocks.blockedUserId, target.id))
        : and(eq(userBlocks.blockerUserId, uid), eq(userBlocks.blockedSellerId, target.id));
    const del = await tx.delete(userBlocks).where(where).returning({ id: userBlocks.id });
    if (del.length) await audit(tx, actor, { action: 'safety.unblocked', entityType: 'user_block', entityId: del[0].id, oldValues: { targetType: target.type, targetId: target.id } });
  });
  return listMyBlocks(actor);
}

export async function listMyBlocks(actor: Actor) {
  const uid = requireUser(actor);
  const rows = await db
    .select({
      id: userBlocks.id,
      blockedUserId: userBlocks.blockedUserId,
      blockedSellerId: userBlocks.blockedSellerId,
      createdAt: userBlocks.createdAt,
      userName: users.fullName,
      storeName: stores.name,
      storeSlug: stores.slug,
    })
    .from(userBlocks)
    .leftJoin(users, eq(users.id, userBlocks.blockedUserId))
    .leftJoin(stores, eq(stores.sellerId, userBlocks.blockedSellerId))
    .where(eq(userBlocks.blockerUserId, uid))
    .orderBy(desc(userBlocks.createdAt))
    .limit(500);
  const items = rows.map((r) =>
    r.blockedSellerId
      ? { id: r.id, type: 'SELLER' as const, targetId: r.blockedSellerId, name: r.storeName ?? 'متجر', storeSlug: r.storeSlug ?? null, createdAt: r.createdAt.toISOString() }
      : { id: r.id, type: 'USER' as const, targetId: r.blockedUserId!, name: r.userName ?? 'مستخدم', storeSlug: null, createdAt: r.createdAt.toISOString() },
  );
  return { items, sellerIds: items.filter((i) => i.type === 'SELLER').map((i) => i.targetId), userIds: items.filter((i) => i.type === 'USER').map((i) => i.targetId) };
}

/** Store slugs the viewer blocked (a product card carries the store slug, so clients and servers can hide by it). */
export async function blockedStoreSlugs(userId: string, conn: DbOrTx = db): Promise<string[]> {
  const rows = await conn
    .select({ slug: stores.slug })
    .from(userBlocks)
    .innerJoin(stores, eq(stores.sellerId, userBlocks.blockedSellerId))
    .where(eq(userBlocks.blockerUserId, userId));
  return rows.map((r) => r.slug).filter((s): s is string => !!s);
}

/**
 * Whether messaging between the buyer and the seller side of a conversation is blocked in EITHER direction:
 * the buyer blocked the store (or its owner / the deal seller), or the store owner / deal seller blocked the buyer.
 */
export async function isConversationBlocked(conn: DbOrTx, conv: { buyerUserId: string; sellerId: string | null; sellerUserId: string | null }): Promise<boolean> {
  let storeOwner: string | null = null;
  if (conv.sellerId) {
    const [s] = await conn.select({ owner: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, conv.sellerId));
    storeOwner = s?.owner ?? null;
  }
  const sellerSideUsers = [conv.sellerUserId, storeOwner].filter((x): x is string => !!x);
  const conds = [];
  if (conv.sellerId) conds.push(and(eq(userBlocks.blockerUserId, conv.buyerUserId), eq(userBlocks.blockedSellerId, conv.sellerId)));
  if (sellerSideUsers.length) {
    conds.push(and(eq(userBlocks.blockerUserId, conv.buyerUserId), inArray(userBlocks.blockedUserId, sellerSideUsers)));
    conds.push(and(inArray(userBlocks.blockerUserId, sellerSideUsers), eq(userBlocks.blockedUserId, conv.buyerUserId)));
  }
  if (!conds.length) return false;
  const [r] = await conn.select({ id: userBlocks.id }).from(userBlocks).where(or(...conds)).limit(1);
  return !!r;
}

export const BLOCKED_CONVERSATION_MESSAGE = 'مينفعش تبعت رسايل في المحادثة دي لأن فيه حظر بين الطرفين.';

/* ───────────────────────── Staff review queue ───────────────────────── */

export async function reviewQueue(actor: Actor, status?: ContentReportStatus) {
  requirePermission(actor, 'safety.review');
  const rows = await db
    .select({
      r: contentReports,
      reporterName: users.fullName,
      productTitle: products.titleAr,
      storeName: stores.name,
    })
    .from(contentReports)
    .innerJoin(users, eq(users.id, contentReports.reporterUserId))
    .leftJoin(products, eq(products.id, contentReports.productId))
    .leftJoin(stores, eq(stores.sellerId, contentReports.sellerId))
    .where(status ? eq(contentReports.status, status) : undefined)
    .orderBy(desc(contentReports.createdAt))
    .limit(200);
  const counts = await db.select({ status: contentReports.status, n: sql<number>`count(*)::int` }).from(contentReports).groupBy(contentReports.status);
  return {
    items: rows.map((x) => ({
      ...x.r,
      reporterName: x.reporterName,
      targetLabel: x.productTitle ?? x.storeName ?? (x.r.targetUserId ? 'مستخدم' : '—'),
    })),
    counts: Object.fromEntries(CONTENT_REPORT_STATUSES.map((s) => [s, counts.find((c) => c.status === s)?.n ?? 0])) as Record<ContentReportStatus, number>,
  };
}

/** Moves NEW → UNDER_REVIEW (a moderator takes it). */
export async function startReview(actor: Actor, reportId: string) {
  requirePermission(actor, 'safety.review');
  if (!isUuid(reportId)) throw notFound('البلاغ');
  await db.transaction(async (tx) => {
    const [r] = await tx.select().from(contentReports).where(eq(contentReports.id, reportId)).for('update');
    if (!r) throw notFound('البلاغ');
    if (r.status !== 'NEW') throw invalidState('البلاغ ده اتاخد للمراجعة قبل كده');
    await tx.update(contentReports).set({ status: 'UNDER_REVIEW', handledBy: actor.userId }).where(eq(contentReports.id, reportId));
    await audit(tx, actor, { action: 'safety.report_review_started', entityType: 'content_report', entityId: reportId, oldValues: { status: 'NEW' }, newValues: { status: 'UNDER_REVIEW' } });
  });
}

/**
 * Decide a report. REMOVED on a listing suspends it through the normal product moderation path, so the moderator
 * ALSO needs `products.moderate` (this queue never widens what a role could already do). Other targets record the
 * decision; stores and accounts are actioned with the existing seller/customer tools, which stay separately audited.
 */
export async function decideReport(actor: Actor, reportId: string, decision: 'REMOVED' | 'REJECTED', note: string) {
  requirePermission(actor, 'safety.review');
  if (!isUuid(reportId)) throw notFound('البلاغ');
  const why = clean(note, 500);
  if (why.length < 3) throw validation('اكتب ملاحظة القرار');
  const [pre] = await db.select().from(contentReports).where(eq(contentReports.id, reportId));
  if (!pre) throw notFound('البلاغ');
  if (decision === 'REMOVED' && pre.productId && !hasPermission(actor, 'products.moderate')) {
    throw invalidState('إزالة إعلان محتاجة صلاحية مراجعة المنتجات كمان');
  }
  // Suspend first (its own transaction + audit); the report is decided right after, in its own transaction.
  if (decision === 'REMOVED' && pre.productId) {
    const [p] = await db.select({ status: products.status }).from(products).where(eq(products.id, pre.productId));
    if (p && p.status !== 'SUSPENDED') await moderateProduct(actor, pre.productId, 'SUSPEND', why, 'USER_REPORT');
  }
  await db.transaction(async (tx) => {
    const [r] = await tx.select().from(contentReports).where(eq(contentReports.id, reportId)).for('update');
    if (!r) throw notFound('البلاغ');
    if (r.status === 'REMOVED' || r.status === 'REJECTED') throw conflict('البلاغ ده اتراجع قبل كده');
    await tx.update(contentReports).set({ status: decision, handledBy: actor.userId, handledAt: new Date(), resolutionNote: why }).where(eq(contentReports.id, reportId));
    // Other open reports on the same listing share the outcome, so the queue does not keep duplicates alive.
    if (r.productId) {
      await tx
        .update(contentReports)
        .set({ status: decision, handledBy: actor.userId, handledAt: new Date(), resolutionNote: why })
        .where(and(eq(contentReports.productId, r.productId), inArray(contentReports.status, ['NEW', 'UNDER_REVIEW'])));
    }
    await audit(tx, actor, { action: 'safety.report_decided', entityType: 'content_report', entityId: reportId, oldValues: { status: r.status }, newValues: { status: decision, targetType: r.targetType }, reason: why });
  });
}

/** Whether this viewer blocked the store (a page for a blocked store is not shown to them). */
export async function viewerBlocksSeller(userId: string | null | undefined, sellerId: string, conn: DbOrTx = db): Promise<boolean> {
  if (!userId) return false;
  const [r] = await conn.select({ id: userBlocks.id }).from(userBlocks).where(and(eq(userBlocks.blockerUserId, userId), eq(userBlocks.blockedSellerId, sellerId))).limit(1);
  return !!r;
}
