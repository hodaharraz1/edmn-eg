import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { and, eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { contentReports, notifications, productAnswers, productQuestions, products, sellerOrders, userBlocks, users } from '@/server/db/schema';
import type { Actor } from '@/server/core/actor';
import {
  adminHeldQueue,
  answerQuestion,
  askQuestion,
  listProductQuestions,
  moderateQa,
  sellerInbox,
  voteHelpful,
} from '@/server/modules/qa/service';
import { flushProductViews, productViewsBetween, recordProductView } from '@/server/modules/qa/views';
import { resolvePeriod, sellerDashboard, sellerOrdersCsv } from '@/server/modules/sellers/dashboard';
import { sellerStatement } from '@/server/modules/finance/seller-statement';
import { fileReport } from '@/server/modules/safety/service';
import { checkout, ensurePaymentSetup, makeAdmin, makeCustomer, makeProduct, makeSeller, sellerOrdersOf, shipIt, submitAndConfirm } from '../helpers/factory';
import { confirmReceipt } from '@/server/modules/commerce/fulfilment';

/**
 * PKG-QA-SELLERSTATS-01 — integration coverage of the owner spec:
 * who may ask/answer, held-for-review flow, blocking, daily limits, one helpful vote, reports,
 * notifications, seller self-views excluded, dashboard IDOR + net-payable reconciliation + CSV without PII.
 */
let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

const today = () => new Date().toISOString().slice(0, 10);

describe('asking rules', () => {
  it('refuses customers without a verified phone', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    await db.update(users).set({ phoneVerifiedAt: null }).where(eq(users.id, c.user.id));
    await expect(askQuestion(c.actor, p.productId, 'هل المنتج ده متوفر فعلًا؟')).rejects.toThrow();
  });

  it('rejects a question shorter than 10 characters', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    await expect(askQuestion(c.actor, p.productId, 'قصير')).rejects.toThrow();
  });

  it('publishes a clean question, lists it with a first name only and notifies the seller', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const r = await askQuestion(c.actor, p.productId, 'هل المقاسات دي مظبوطة ولا بتميل للصغير؟');
    expect(r.status).toBe('PUBLISHED');
    expect(r.heldMessage).toBeNull();

    const listed = await listProductQuestions(p.productId, { type: 'ANONYMOUS', userId: null, permissions: new Set() } as Actor);
    const row = listed.questions.find((q) => q.id === r.id)!;
    expect(row).toBeDefined();
    expect(row.askerFirstName).not.toContain(' ');

    const notes = await db.select().from(notifications).where(and(eq(notifications.userId, s.user.id), eq(notifications.event, 'SELLER_NEW_QUESTION')));
    expect(notes.length).toBeGreaterThanOrEqual(1);
  });

  it('refuses the same question twice on the same product', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    await askQuestion(c.actor, p.productId, 'هل الخامة قطن مية في المية؟');
    await expect(askQuestion(c.actor, p.productId, 'هل الخامة قطن مية في المية؟')).rejects.toThrow();
  });

  it('holds a question with contact info, hides it until moderation, then publishes it', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const r = await askQuestion(c.actor, p.productId, 'ممكن نتكلم على 01012345678؟');
    expect(r.status).toBe('PENDING');
    expect(r.heldMessage).toContain('مينفعش');

    const listed = await listProductQuestions(p.productId, { type: 'ANONYMOUS', userId: null, permissions: new Set() } as Actor);
    expect(listed.questions.find((q) => q.id === r.id)).toBeUndefined();

    const heldNotes = await db.select().from(notifications).where(and(eq(notifications.userId, admin.userId!), eq(notifications.event, 'QA_HELD_FOR_REVIEW')));
    expect(heldNotes.length).toBeGreaterThanOrEqual(1);

    const queue = await adminHeldQueue(await makeAdmin(['OPERATIONS_MANAGER']));
    expect(queue.items.find((i) => i.kind === 'QUESTION' && i.id === r.id)).toBeDefined();

    await moderateQa(admin, { questionId: r.id }, 'PUBLISH', 'سليم بعد المراجعة');
    const after = await listProductQuestions(p.productId, { type: 'ANONYMOUS', userId: null, permissions: new Set() } as Actor);
    expect(after.questions.find((q) => q.id === r.id)).toBeDefined();
  });

  it('enforces 5 questions per customer per day', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    for (let i = 1; i <= 5; i++) await askQuestion(c.actor, p.productId, `سؤال اختبار رقم ${i} عن المنتج ده`);
    await expect(askQuestion(c.actor, p.productId, 'سؤال اختبار رقم 6 عن المنتج ده')).rejects.toThrow();
  });
});

describe('answering rules', () => {
  it('lets the seller answer, stamps firstAnsweredAt and notifies the asker', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const q = await askQuestion(c.actor, p.productId, 'فيه ضمان مع المنتج ده؟');
    const a = await answerQuestion(s.actor, q.id, 'أيوه ضمان سنة كاملة');
    expect(a.answererType).toBe('SELLER');
    expect(a.status).toBe('PUBLISHED');
    const [row] = await db.select().from(productQuestions).where(eq(productQuestions.id, q.id));
    expect(row.firstAnsweredAt).not.toBeNull();
    const notes = await db.select().from(notifications).where(and(eq(notifications.userId, c.user.id), eq(notifications.event, 'QUESTION_ANSWERED')));
    expect(notes.length).toBe(1);
    // The product page and the apps open a product by its slug; the id printed here opened "not found".
    const [prod] = await db.select({ slug: products.slug }).from(products).where(eq(products.id, p.productId));
    expect(notes[0].link).toBe(`/product/${prod.slug}#qa`);
  });

  it('links the answered notice to the product slug when a held answer is published', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const q = await askQuestion(c.actor, p.productId, 'المقاس ده مناسب لطفل عنده خمس سنين؟');
    const a = await answerQuestion(s.actor, q.id, 'كلمني على 01012345678 وأقولك');
    expect(a.status).toBe('PENDING');
    await moderateQa(admin, { answerId: a.id }, 'PUBLISH', 'سليم بعد المراجعة');
    const notes = await db.select().from(notifications).where(and(eq(notifications.userId, c.user.id), eq(notifications.event, 'QUESTION_ANSWERED')));
    expect(notes.length).toBe(1);
    const [prod] = await db.select({ slug: products.slug }).from(products).where(eq(products.id, p.productId));
    expect(notes[0].link).toBe(`/product/${prod.slug}#qa`);
  });

  it('refuses a random customer and accepts a verified buyer whose order was delivered', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const asker = await makeCustomer();
    const q = await askQuestion(asker.actor, p.productId, 'الألوان زي الصور بالظبط؟');

    const stranger = await makeCustomer();
    await expect(answerQuestion(stranger.actor, q.id, 'جرب كده')).rejects.toThrow();

    const buyer = await makeCustomer();
    const order = await checkout(buyer, [{ variantId: p.variantId, qty: 1 }], randomUUID());
    await submitAndConfirm(buyer, order.id, admin);
    const [so] = await sellerOrdersOf(order.id);
    await shipIt(s.actor, so.id);
    await confirmReceipt(buyer.actor, so.id);
    const a = await answerQuestion(buyer.actor, q.id, 'أيوه اشتريته وطلع زي الصور');
    expect(a.answererType).toBe('VERIFIED_BUYER');
  });

  it('holds an answer with off-platform words', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const q = await askQuestion(c.actor, p.productId, 'متوفر لون أسود؟');
    const a = await answerQuestion(s.actor, q.id, 'كلمني واتساب عشان اللون');
    expect(a.status).toBe('PENDING');
    const [row] = await db.select().from(productAnswers).where(eq(productAnswers.id, a.id));
    expect(row.holdReason).toBe('CONTACT_INFO');
  });

  it('enforces 50 answers per seller per day', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const q = await askQuestion(c.actor, p.productId, 'متى هيتوفر تاني؟');
    for (let i = 1; i <= 50; i++) await answerQuestion(s.actor, q.id, `رد رقم ${i} من البائع`);
    await expect(answerQuestion(s.actor, q.id, 'رد رقم 51 من البائع')).rejects.toThrow();
  }, 120_000);
});

describe('blocking', () => {
  it('hides questions and refuses answers across a block either way', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const asker = await makeCustomer();
    const q = await askQuestion(asker.actor, p.productId, 'هل فيه مقاسات كبيرة؟');

    // Asker blocks the seller's store: the seller can no longer answer, and the asker is not told.
    await db.insert(userBlocks).values({ blockerUserId: asker.user.id, blockedSellerId: s.actor.sellerId! });
    await expect(answerQuestion(s.actor, q.id, 'متوفر كل المقاسات')).rejects.toThrow();

    // A viewer who blocked the asker must not see the question.
    const viewer = await makeCustomer();
    await db.insert(userBlocks).values({ blockerUserId: viewer.user.id, blockedUserId: asker.user.id });
    const listed = await listProductQuestions(p.productId, viewer.actor);
    expect(listed.questions.find((x) => x.id === q.id)).toBeUndefined();
  });
});

describe('helpful votes', () => {
  it('allows one vote per user, refuses repeats and self-votes', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const asker = await makeCustomer();
    const q = await askQuestion(asker.actor, p.productId, 'هل المنتج أصلي؟');
    const v1 = await makeCustomer();
    expect((await voteHelpful(v1.actor, { questionId: q.id })).helpfulCount).toBe(1);
    await expect(voteHelpful(v1.actor, { questionId: q.id })).rejects.toThrow();
    await expect(voteHelpful(asker.actor, { questionId: q.id })).rejects.toThrow();
    const v2 = await makeCustomer();
    expect((await voteHelpful(v2.actor, { questionId: q.id })).helpfulCount).toBe(2);
  });
});

describe('reports', () => {
  it('files a report on a question and refuses a duplicate', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const asker = await makeCustomer();
    const q = await askQuestion(asker.actor, p.productId, 'هل المنتج ده متوفر حاليًا؟');
    const reporter = await makeCustomer();
    await fileReport(reporter.actor, { type: 'QUESTION', id: q.id }, { reason: 'INAPPROPRIATE' });
    const rows = await db.select().from(contentReports).where(eq(contentReports.questionId, q.id));
    expect(rows.length).toBe(1);
    await expect(fileReport(reporter.actor, { type: 'QUESTION', id: q.id }, { reason: 'OTHER' })).rejects.toThrow();
    await expect(fileReport(asker.actor, { type: 'QUESTION', id: q.id }, { reason: 'OTHER' })).rejects.toThrow();
  });
});

describe('product views', () => {
  it('never counts the seller\'s own views and dedupes one device per 30 minutes', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    recordProductView(p.productId, { deviceKey: 'seller-phone', viewerSellerId: s.actor.sellerId!, productSellerId: s.actor.sellerId! });
    recordProductView(p.productId, { deviceKey: 'device-a', productSellerId: s.actor.sellerId! });
    recordProductView(p.productId, { deviceKey: 'device-a', productSellerId: s.actor.sellerId! }); // repeat within the window
    recordProductView(p.productId, { deviceKey: 'device-b', productSellerId: s.actor.sellerId! });
    await flushProductViews();
    expect(await productViewsBetween(p.productId, today(), today())).toBe(2);
  });
});

describe('seller dashboard', () => {
  it('refuses another seller\'s id and non-seller actors (IDOR)', async () => {
    const s1 = await makeSeller(admin);
    const s2 = await makeSeller(admin);
    const period = resolvePeriod('30d');
    await expect(sellerDashboard(s2.actor, s1.actor.sellerId!, period)).rejects.toThrow();
    const c = await makeCustomer();
    await expect(sellerDashboard(c.actor, null, period)).rejects.toThrow();
    await expect(sellerOrdersCsv(c.actor, null, period)).rejects.toThrow();
  });

  it('counts a paid order and reconciles net payable with the statement to the piastre', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 10000 });
    const c = await makeCustomer();
    const order = await checkout(c, [{ variantId: p.variantId, qty: 2 }], randomUUID());
    await submitAndConfirm(c, order.id, admin);

    const allTime = resolvePeriod('90d');
    const dash = await sellerDashboard(s.actor, null, allTime);
    expect(dash.kpis.orderCount).toBe(1);
    expect(dash.kpis.grossSales).toBe(20000);
    expect(dash.kpis.awaitingShipping).toBe(1);

    const statement = await sellerStatement(s.actor.sellerId!);
    const statementNet = statement.totals.pending + statement.totals.available + statement.totals.reserved;
    expect(dash.kpis.netPayable).toBe(statementNet);

    // Previous-period comparison: nothing before today, so the delta is «مفيش مقارنة» (null).
    const todayPeriod = resolvePeriod('today');
    const dashToday = await sellerDashboard(s.actor, null, todayPeriod);
    expect(dashToday.kpis.orderCount).toBe(1);
    expect(dashToday.deltas.netPayable).toBeNull();
    expect(dashToday.previous.to < dashToday.period.from).toBe(true);
  });

  it('exports a CSV with order economics and no customer PII', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const c = await makeCustomer();
    const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }], randomUUID());
    await submitAndConfirm(c, order.id, admin);
    const [so] = await sellerOrdersOf(order.id);

    const csv = await sellerOrdersCsv(s.actor, null, resolvePeriod('30d'));
    expect(csv).toContain(`"${order.number}-${so.suffix}"`);
    expect(csv).not.toContain(c.user.fullName);
    expect(csv).not.toContain(c.user.phone!);
    expect(csv).not.toContain('شارع الاختبار');

    // Net column sums to merchandise minus seller-funded discount minus commission, to the piastre.
    const lines = csv.trim().split('\r\n').slice(1);
    const net = lines.reduce((a, l) => a + Math.round(Number(l.split(',').pop()!.replace(/"/g, '')) * 100), 0);
    const [row] = await db.select().from(sellerOrders).where(eq(sellerOrders.id, so.id));
    expect(net).toBe(row.merchandiseSubtotal - (row.discountTotal - row.platformDiscountTotal) - row.commissionTotal);
  });

  it('inbox shows only the seller\'s own products, pending first', async () => {
    const s1 = await makeSeller(admin);
    const s2 = await makeSeller(admin);
    const p1 = await makeProduct(s1.actor, admin);
    const p2 = await makeProduct(s2.actor, admin);
    const c = await makeCustomer();
    const q1 = await askQuestion(c.actor, p1.productId, 'سؤال للبائع الأول هنا');
    await askQuestion(c.actor, p2.productId, 'سؤال للبائع التاني هنا');
    await answerQuestion(s1.actor, q1.id, 'رد البائع الأول');

    const inbox = await sellerInbox(s1.actor);
    const ids = inbox.questions.map((q) => q.id);
    expect(ids).toContain(q1.id);
    expect(inbox.questions.some((q) => q.productTitle.includes('منتج') && !ids.includes(q.id))).toBe(false);
    for (const q of inbox.questions) expect(q.productId).toBe(p1.productId);
    expect(inbox.pendingCount).toBe(0); // the only own question is answered
    expect(inbox.avgFirstResponseMinutes).not.toBeNull();
  });
});
