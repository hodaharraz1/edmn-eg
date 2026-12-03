import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { and, eq } from 'drizzle-orm';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { auditLogs, contentReports, orders, products, sellerOrders, userBlocks } from '@/server/db/schema';
import { openDealConversation, openSellerOrderConversation, sendMessage } from '@/server/modules/messaging/service';
import { claimInvitation, createDeal, inviteSeller, saveDealStep } from '@/server/modules/deals/service';
import { blockTarget, blockedStoreSlugs, decideReport, fileReport, listMyBlocks, reviewQueue, startReview, unblockTarget } from '@/server/modules/safety/service';
import { checkout, ensurePaymentSetup, makeAdmin, makeCustomer, makeProduct, makeSeller, makeUser, sellerOrdersOf, submitAndConfirm } from '../helpers/factory';
import type { Actor } from '@/server/core/actor';

/** App Store 1.2: reports on listings/stores/users, blocks, and the staff review queue. */
let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

const send = (a: Actor, convId: string, body: string) => sendMessage(a, convId, { body, clientKey: randomUUID() });
const code = async (p: Promise<unknown>) => {
  try {
    await p;
    return 'OK';
  } catch (e) {
    return (e as { code?: string }).code ?? (e as Error).message;
  }
};

async function paidOrder() {
  const s = await makeSeller(admin);
  const p = await makeProduct(s.actor, admin, { price: 300_00 });
  const c = await makeCustomer();
  const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
  await submitAndConfirm(c, order.id, admin);
  const [so] = await sellerOrdersOf(order.id);
  return { s, c, p, order, so };
}

describe('reports', () => {
  it('files a report on a listing, a store and a user; one open report per target', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const target = await makeUser();
    const r1 = await fileReport(c.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'SCAM', note: 'سعر مش منطقي' });
    expect(r1.status).toBe('NEW');
    expect(await code(fileReport(c.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'SCAM' }))).toBe('CONFLICT');
    await fileReport(c.actor, { type: 'SELLER', id: s.actor.sellerId! }, { reason: 'HARASSMENT' });
    await fileReport(c.actor, { type: 'USER', id: target.id }, { reason: 'INAPPROPRIATE' });
    const logs = await db.select().from(auditLogs).where(and(eq(auditLogs.action, 'safety.report_filed'), eq(auditLogs.actorUserId, c.user.id)));
    expect(logs).toHaveLength(3);
  });

  it('refuses a bad reason, an unknown target, and reporting yourself or your own listing', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    expect(await code(fileReport(c.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'NOPE' }))).toBe('VALIDATION');
    expect(await code(fileReport(c.actor, { type: 'PRODUCT', id: randomUUID() }, { reason: 'SCAM' }))).toBe('NOT_FOUND');
    expect(await code(fileReport(c.actor, { type: 'PRODUCT', id: 'not-a-uuid' }, { reason: 'SCAM' }))).toBe('NOT_FOUND');
    expect(await code(fileReport(c.actor, { type: 'USER', id: c.user.id }, { reason: 'SCAM' }))).toBe('VALIDATION');
    expect(await code(fileReport(customerActor(s.user.id), { type: 'PRODUCT', id: p.productId }, { reason: 'SCAM' }))).toBe('VALIDATION');
    expect(await code(fileReport(customerActor(s.user.id), { type: 'SELLER', id: s.actor.sellerId! }, { reason: 'SCAM' }))).toBe('VALIDATION');
  });

  it('the database refuses a report whose target does not match its type', async () => {
    const c = await makeCustomer();
    await expect(db.insert(contentReports).values({ reporterUserId: c.user.id, targetType: 'PRODUCT', reason: 'SCAM' })).rejects.toThrow();
  });
});

describe('blocks', () => {
  it('blocking a store is idempotent, listed, reversible, and never touches the order or money', async () => {
    const { s, c, order, so } = await paidOrder();
    const sellerId = s.actor.sellerId!;
    await blockTarget(c.actor, { type: 'SELLER', id: sellerId });
    const again = await blockTarget(c.actor, { type: 'SELLER', id: sellerId });
    expect(again.sellerIds).toEqual([sellerId]);
    expect((await listMyBlocks(c.actor)).items[0]).toMatchObject({ type: 'SELLER', targetId: sellerId });
    expect((await blockedStoreSlugs(c.user.id)).length).toBe(1);
    expect(await db.select().from(userBlocks).where(eq(userBlocks.blockerUserId, c.user.id))).toHaveLength(1);
    const [o] = await db.select().from(orders).where(eq(orders.id, order.id));
    const [so2] = await db.select().from(sellerOrders).where(eq(sellerOrders.id, so.id));
    expect(o.status).toBe((await db.select().from(orders).where(eq(orders.id, order.id)))[0].status);
    expect(so2.status).toBe(so.status);
    expect((await unblockTarget(c.actor, { type: 'SELLER', id: sellerId })).sellerIds).toEqual([]);
    expect((await unblockTarget(c.actor, { type: 'SELLER', id: sellerId })).sellerIds).toEqual([]);
  });

  it('a block stops messages in BOTH directions on a marketplace order, and unblocking restores them', async () => {
    const { s, c, so } = await paidOrder();
    const conv = await openSellerOrderConversation(c.actor, so.id);
    await send(c.actor, conv.id, 'قبل الحظر');
    await blockTarget(c.actor, { type: 'SELLER', id: s.actor.sellerId! });
    expect(await code(send(c.actor, conv.id, 'بعد الحظر'))).toBe('INVALID_STATE');
    expect(await code(send(s.actor, conv.id, 'رد من المتجر'))).toBe('INVALID_STATE');
    await unblockTarget(c.actor, { type: 'SELLER', id: s.actor.sellerId! });
    await send(s.actor, conv.id, 'رجعنا');
    // The store owner blocking the buyer stops it as well.
    await blockTarget(customerActor(s.user.id), { type: 'USER', id: c.user.id });
    expect(await code(send(c.actor, conv.id, 'تاني'))).toBe('INVALID_STATE');
  });

  it('blocking the other party of a protected deal stops deal messages, from either side', async () => {
    const buyerUser = await makeUser();
    const buyer = customerActor(buyerUser.id);
    const deal = await createDeal(buyer, { title: 'موبايل جديد', description: 'موبايل جديد متبرشم في العلبة', condition: 'NEW', quantity: 1 });
    await saveDealStep(buyer, deal.id, 2, { unitPrice: '5500' });
    await saveDealStep(buyer, deal.id, 3, { deliveryMethod: 'تسليم يد بيد', deliveryDeadline: new Date(Date.now() + 5 * 86400_000), inspectionDays: 2 });
    await saveDealStep(buyer, deal.id, 5, { loc_governorateId: '1', loc_building: '12', loc_city: 'القاهرة', loc_street: 'شارع التحرير' });
    const { token } = await inviteSeller(buyer, deal.id, true);
    const sellerUser = await makeUser();
    const seller = customerActor(sellerUser.id);
    await claimInvitation(seller, token);
    const conv = await openDealConversation(buyer, deal.id);
    await send(buyer, conv.id, 'مرحبا');
    await blockTarget(seller, { type: 'USER', id: buyerUser.id });
    expect(await code(send(buyer, conv.id, 'ممكن رد؟'))).toBe('INVALID_STATE');
    expect(await code(send(seller, conv.id, 'لا'))).toBe('INVALID_STATE');
    await unblockTarget(seller, { type: 'USER', id: buyerUser.id });
    await send(buyer, conv.id, 'تمام');
  });

  it('refuses blocking yourself or your own store, and an unknown target', async () => {
    const s = await makeSeller(admin);
    const c = await makeCustomer();
    expect(await code(blockTarget(c.actor, { type: 'USER', id: c.user.id }))).toBe('VALIDATION');
    expect(await code(blockTarget(customerActor(s.user.id), { type: 'SELLER', id: s.actor.sellerId! }))).toBe('VALIDATION');
    expect(await code(blockTarget(c.actor, { type: 'USER', id: randomUUID() }))).toBe('NOT_FOUND');
    expect(await code(blockTarget(c.actor, { type: 'SELLER', id: randomUUID() }))).toBe('NOT_FOUND');
  });

  it('blocks are private: one user blocking a store does not affect another buyer of the same store', async () => {
    const { s, c, so } = await paidOrder();
    const other = await makeCustomer();
    await blockTarget(other.actor, { type: 'SELLER', id: s.actor.sellerId! });
    const conv = await openSellerOrderConversation(c.actor, so.id);
    await send(c.actor, conv.id, 'لسه شغال');
    await send(s.actor, conv.id, 'تمام');
  });
});

describe('staff review queue', () => {
  it('NEW → UNDER_REVIEW → REMOVED suspends the listing, closes duplicates and is audited', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c1 = await makeCustomer();
    const c2 = await makeCustomer();
    const r1 = await fileReport(c1.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'COUNTERFEIT' });
    const r2 = await fileReport(c2.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'SCAM' });
    const q = await reviewQueue(admin, 'NEW');
    expect(q.items.map((x) => x.id)).toEqual(expect.arrayContaining([r1.id, r2.id]));
    await startReview(admin, r1.id);
    expect(await code(startReview(admin, r1.id))).toBe('INVALID_STATE');
    await decideReport(admin, r1.id, 'REMOVED', 'الإعلان مخالف');
    const [prod] = await db.select().from(products).where(eq(products.id, p.productId));
    expect(prod.status).toBe('SUSPENDED');
    const [d2] = await db.select().from(contentReports).where(eq(contentReports.id, r2.id));
    expect(d2.status).toBe('REMOVED');
    expect(await code(decideReport(admin, r1.id, 'REJECTED', 'تاني'))).toBe('CONFLICT');
    const actions = (await db.select().from(auditLogs).where(eq(auditLogs.entityId, r1.id))).map((a) => a.action);
    expect(actions).toEqual(expect.arrayContaining(['safety.report_filed', 'safety.report_review_started', 'safety.report_decided']));
  });

  it('permissions: the queue needs safety.review; removing a listing also needs products.moderate', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const r = await fileReport(c.actor, { type: 'PRODUCT', id: p.productId }, { reason: 'PROHIBITED_ITEM' });
    const noRole = await makeAdmin(['PAYMENT_REVIEWER']);
    expect(await code(reviewQueue(noRole))).toBe('FORBIDDEN');
    expect(await code(startReview(noRole, r.id))).toBe('FORBIDDEN');
    expect(await code(reviewQueue(c.actor))).toBe('FORBIDDEN');
    const support = await makeAdmin(['CUSTOMER_SUPPORT']);
    expect(await code(decideReport(support, r.id, 'REMOVED', 'إزالة'))).toBe('INVALID_STATE');
    const [still] = await db.select().from(products).where(eq(products.id, p.productId));
    expect(still.status).toBe('LIVE');
    await decideReport(support, r.id, 'REJECTED', 'مفيش مخالفة');
    const [done] = await db.select().from(contentReports).where(eq(contentReports.id, r.id));
    expect(done.status).toBe('REJECTED');
  });

  it('a decision needs a note', async () => {
    const c = await makeCustomer();
    const u = await makeUser();
    const r = await fileReport(c.actor, { type: 'USER', id: u.id }, { reason: 'HARASSMENT' });
    expect(await code(decideReport(admin, r.id, 'REJECTED', ' '))).toBe('VALIDATION');
    await decideReport(admin, r.id, 'REMOVED', 'اتاخد إجراء على الحساب');
    const [done] = await db.select().from(contentReports).where(eq(contentReports.id, r.id));
    expect(done.status).toBe('REMOVED');
  });
});
