'use server';

import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { changePassword, confirmVerificationCode, sendVerificationCode } from '@/server/auth/service';
import { confirmReceipt, reportOrderProblem, requestCancellation } from '@/server/modules/commerce/fulfilment';
import { archiveAddress } from '@/server/modules/customers/addresses';
import { markRead } from '@/server/modules/notifications/notify';
import { addDisputeMessage, openDispute } from '@/server/modules/postpurchase/disputes';
import { customerShipsReturn, escalateReturn, requestReturn } from '@/server/modules/postpurchase/returns';
import { createProductReview, createSellerReview, reportReview } from '@/server/modules/reviews/service';
import { openTicket, replyToTicket } from '@/server/modules/support/service';
import { respondToStaffInvitation } from '@/server/modules/sellers/service';
import { db } from '@/server/db/client';
import { orderItems, orders, sellerOrders, users } from '@/server/db/schema';
import { and, eq } from 'drizzle-orm';
import { fileOf, filesOf, int, runAction, str, type ActionState } from '@/server/web/action';
import { requestMeta, requireCustomer, setSessionCookie, WEB_COOKIE } from '@/server/web/session';
import { env } from '@/server/core/env';

export async function confirmReceiptAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/orders');
  const res = await runAction(async () => {
    const r = await confirmReceipt(actor, str(fd, 'sellerOrderId'));
    return { message: r.alreadyConfirmed ? 'أكّدت الاستلام قبل كده.' : 'شكراً! الاستلام اتأكد. تقدر دلوقتي تقيّم المنتج والبائع.' };
  });
  revalidatePath(`/account/orders/${str(fd, 'orderId')}`);
  return res;
}

/** Buyer cancellation of a paid sub-order before shipment (immediate, or a request while being prepared). */
export async function requestCancellationAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/orders');
  const res = await runAction(async () => {
    const r = await requestCancellation(actor, str(fd, 'sellerOrderId'), str(fd, 'reason'));
    return { message: r.status === 'CANCELLED' ? 'الطلب اتلغى. طلب استرداد المبلغ اتسجل وبيتراجع من الإدارة قبل التحويل.' : 'طلب الإلغاء اتبعت للبائع، والشحن موقوف لحد ما يتحسم.' };
  });
  revalidatePath(`/account/orders/${str(fd, 'orderId')}`);
  return res;
}

/** «ماستلمتش» / «استلمت بس فيه مشكلة» → dispute + protective hold (no money moves). */
export async function reportProblemAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/orders');
  const res = await runAction(async () => {
    const kind = str(fd, 'kind') === 'NOT_RECEIVED' ? 'NOT_RECEIVED' : 'PRODUCT_PROBLEM';
    await reportOrderProblem(actor, str(fd, 'sellerOrderId'), kind, str(fd, 'description'));
    return { message: 'البلاغ وصل. المبلغ متوقّف عند اضمن ومش هيتحوّل للبائع لحد ما فريق اضمن يراجع.' };
  });
  revalidatePath(`/account/orders/${str(fd, 'orderId')}`);
  return res;
}

export async function accountClosureAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/security');
  const { requestAccountClosure, withdrawAccountClosure, CLOSURE_BLOCKED_MESSAGE, closureBlockerLabel } = await import('@/server/modules/customers/closure');
  const res = await runAction(async () => {
    if (str(fd, 'op') === 'withdraw') {
      await withdrawAccountClosure(actor);
      return { message: 'تم إلغاء طلب الإغلاق' };
    }
    const r = await requestAccountClosure(actor, str(fd, 'reason'));
    if (r.blockers.length) return { ok: false, message: `${CLOSURE_BLOCKED_MESSAGE} (${r.blockers.map((b) => closureBlockerLabel(b.code)).join('، ')})` };
    return { message: 'طلب الإغلاق اتسجل. فريق اضمن هيراجعه ويعيد التأكد إن مفيش أي عمليات مفتوحة.' };
  });
  revalidatePath('/account/security');
  return res;
}

export async function requestReturnAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/returns');
  const items = fd
    .getAll('item')
    .map((v) => String(v))
    .map((id) => ({ orderItemId: id, quantity: int(fd, `qty_${id}`) ?? 1 }));
  let id = '';
  const res = await runAction(async () => {
    const r = await requestReturn(actor, { sellerOrderId: str(fd, 'sellerOrderId'), reason: str(fd, 'reason') as 'OTHER', description: str(fd, 'description'), items }, await filesOf(fd, 'evidence'));
    id = r.id;
  });
  if (res.ok) redirect(`/account/returns/${id}`);
  return res;
}

export async function shipReturnAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/returns');
  const res = await runAction(async () => {
    await customerShipsReturn(actor, str(fd, 'returnId'), str(fd, 'carrier'), str(fd, 'tracking'));
    return { message: 'بيانات شحن الإرجاع اتسجلت' };
  });
  revalidatePath(`/account/returns/${str(fd, 'returnId')}`);
  return res;
}

export async function escalateReturnAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/returns');
  let id = '';
  const res = await runAction(async () => {
    const d = await escalateReturn(actor, str(fd, 'returnId'), str(fd, 'description'));
    id = d.id;
  });
  if (res.ok) redirect(`/account/disputes/${id}`);
  return res;
}

export async function openDisputeAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account');
  let id = '';
  const res = await runAction(async () => {
    const d = await openDispute(
      actor,
      { sellerOrderId: str(fd, 'sellerOrderId') || undefined, dealId: str(fd, 'dealId') || undefined, reasonCode: str(fd, 'reasonCode'), description: str(fd, 'description'), claimedAmount: str(fd, 'claimedAmount') },
      await filesOf(fd, 'evidence'),
    );
    id = d.id;
  });
  if (res.ok) redirect(`/account/disputes/${id}`);
  return res;
}

export async function disputeMessageAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account');
  const res = await runAction(async () => addDisputeMessage(actor, str(fd, 'disputeId'), str(fd, 'body'), false, await fileOf(fd, 'attachment')));
  revalidatePath(`/account/disputes/${str(fd, 'disputeId')}`);
  return res;
}

export async function productReviewAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/reviews');
  const res = await runAction(async () => {
    await createProductReview(actor, { orderItemId: str(fd, 'orderItemId'), rating: int(fd, 'rating') ?? 0, title: str(fd, 'title'), body: str(fd, 'body') }, await filesOf(fd, 'photos'));
    return { message: 'شكراً لتقييمك!' };
  });
  revalidatePath('/account/reviews');
  return res;
}

export async function sellerReviewAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/reviews');
  const opt = (k: string) => int(fd, k) || undefined;
  const res = await runAction(async () => {
    await createSellerReview(actor, { sellerOrderId: str(fd, 'sellerOrderId'), rating: int(fd, 'rating') ?? 0, deliveryRating: opt('deliveryRating'), packagingRating: opt('packagingRating'), accuracyRating: opt('accuracyRating'), body: str(fd, 'body') });
    return { message: 'شكراً لتقييم البائع!' };
  });
  revalidatePath('/account/reviews');
  return res;
}

export async function reportReviewAction(fd: FormData) {
  const actor = await requireCustomer('/');
  await runAction(async () => reportReview(actor, str(fd, 'type') as 'PRODUCT', str(fd, 'reviewId'), str(fd, 'reason')));
}

export async function openTicketAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/support');
  let id = '';
  const res = await runAction(async () => {
    const t = await openTicket(actor, { type: str(fd, 'type') as 'ORDER', subject: str(fd, 'subject'), body: str(fd, 'body'), relatedType: str(fd, 'relatedType'), relatedId: str(fd, 'relatedId') }, await fileOf(fd, 'attachment'));
    id = t.id;
  });
  if (res.ok) redirect(`/account/support/${id}`);
  return res;
}

export async function replyTicketAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/support');
  const res = await runAction(async () => replyToTicket(actor, str(fd, 'ticketId'), str(fd, 'body'), { attachment: await fileOf(fd, 'attachment') }));
  revalidatePath(`/account/support/${str(fd, 'ticketId')}`);
  return res;
}

export async function archiveAddressAction(fd: FormData) {
  const actor = await requireCustomer('/account/addresses');
  await runAction(async () => archiveAddress(actor, str(fd, 'id')));
  revalidatePath('/account/addresses');
}

export async function markNotificationsReadAction() {
  const actor = await requireCustomer('/account/notifications');
  await markRead(db, actor.userId!);
  revalidatePath('/', 'layout');
}

export async function changePasswordAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/security');
  if (str(fd, 'next') !== str(fd, 'confirm')) return { ok: false, error: 'كلمة المرور وتأكيدها مش زي بعض', at: Date.now() };
  return runAction(async () => {
    const { token } = await changePassword(actor.userId!, str(fd, 'current'), str(fd, 'next'), { ...(await requestMeta()) });
    await setSessionCookie(WEB_COOKIE, token, env().SESSION_TTL_HOURS);
    return { message: 'كلمة المرور اتغيّرت، واتسجّل خروجك من الأجهزة التانية.' };
  });
}

export async function marketingConsentAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/profile');
  const res = await runAction(async () => {
    const { setMarketingConsent } = await import('@/server/modules/customers/marketing');
    const r = await setMarketingConsent(actor, str(fd, 'marketing') === 'on', 'WEB');
    return { message: r.marketingOptIn ? 'هتوصلك عروضنا وأخبارنا. تقدر تلغيها من هنا في أي وقت.' : 'اتلغت رسائل التسويق. سحب الموافقة اتسجّل بتاريخه.' };
  });
  revalidatePath('/account/profile');
  return res;
}

export async function updateProfileAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/profile');
  const name = str(fd, 'fullName');
  if (name.length < 3) return { ok: false, error: 'الاسم قصير أوي', at: Date.now() };
  return runAction(async () => {
    await db.update(users).set({ fullName: name.slice(0, 120) }).where(eq(users.id, actor.userId!));
    return { message: 'بياناتك اتحفظت' };
  });
}

export async function sendCodeAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/security');
  return runAction(async () => {
    await sendVerificationCode(actor.userId!, str(fd, 'channel') === 'EMAIL' ? 'EMAIL' : 'PHONE');
    return { message: 'رمز التحقق اتبعت' };
  });
}

export async function confirmCodeAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/security');
  const res = await runAction(async () => {
    const ok = await confirmVerificationCode(actor.userId!, str(fd, 'channel') === 'EMAIL' ? 'EMAIL' : 'PHONE', str(fd, 'code'));
    if (!ok) return { ok: false, error: 'الرمز غلط أو صلاحيته خلصت' };
    return { message: 'البيانات اتأكدت' };
  });
  revalidatePath('/account/security');
  revalidatePath('/seller/onboarding');
  revalidatePath('/account/deals/[id]', 'page');
  return res;
}

/** Store team invitation (F-6): only the invited, signed-in account can accept or decline it. */
export async function respondStoreInvitationAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/store-invitations');
  const decision = str(fd, 'decision') === 'ACCEPT' ? 'ACCEPT' : 'DECLINE';
  const res = await runAction(async () => {
    await respondToStaffInvitation(actor, str(fd, 'invitationId'), decision);
    return { message: decision === 'ACCEPT' ? 'انضميت لفريق المتجر. تقدر تدخل مركز البائع دلوقتي.' : 'رفضت الدعوة.' };
  });
  revalidatePath('/account/store-invitations');
  return res;
}

/* ───────── Account deletion request (PKG-WEB-PARITY-01 row 29) ───────── */

export async function closureRequestAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deletion');
  const res = await runAction(async () => {
    const { requestAccountClosure } = await import('@/server/modules/customers/closure');
    const r = await requestAccountClosure(actor, str(fd, 'reason') || undefined);
    return { message: r.status === 'PENDING' ? 'طلبك اتسجّل وهيتم مراجعته.' : undefined };
  });
  revalidatePath('/account/deletion');
  return res;
}

export async function closureWithdrawAction(_p: ActionState, _fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deletion');
  const res = await runAction(async () => {
    const { withdrawAccountClosure } = await import('@/server/modules/customers/closure');
    await withdrawAccountClosure(actor);
    return { message: 'تم سحب طلب الحذف.' };
  });
  revalidatePath('/account/deletion');
  return res;
}

/* ───────── Reorder (PKG-WEB-PARITY-01 row 20) ───────── */

export async function reorderAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/reorder');
  const res = await runAction(async () => {
    const { addToCart } = await import('@/server/modules/commerce/cart');
    // Ownership check: only items of the requester's own order are re-added.
    const items = await db
      .select({ variantId: orderItems.variantId, quantity: orderItems.quantity })
      .from(orderItems)
      .innerJoin(sellerOrders, eq(sellerOrders.id, orderItems.sellerOrderId))
      .innerJoin(orders, eq(orders.id, sellerOrders.orderId))
      .where(and(eq(orders.id, str(fd, 'orderId')), eq(orders.customerId, actor.userId!)));
    let added = 0;
    let failed = 0;
    for (const it of items) {
      try {
        await addToCart({ userId: actor.userId! }, it.variantId, it.quantity);
        added++;
      } catch {
        failed++; // unavailable now / out of stock: reported, never silently swapped
      }
    }
    if (added === 0 && failed > 0) return { ok: false, error: `المنتجات دي مش متاحة دلوقتي (${failed})`, at: Date.now() };
    return { message: failed === 0 ? `اتضاف ${added} منتج للسلة` : `اتضاف ${added} منتج، و${failed} مش متاحين دلوقتي` };
  });
  revalidatePath('/cart');
  revalidatePath('/account/reorder');
  return res;
}

/* ───────── Wallet deposit (PKG-WEB-PARITY-01 row 52) ───────── */

export async function walletDepositAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/wallet/deposit');
  const res = await runAction(async () => {
    const { submitTopup, topupSchema } = await import('@/server/modules/finance/wallet-topups');
    const input = topupSchema.parse({ amount: str(fd, 'amount'), method: str(fd, 'method'), payerReference: str(fd, 'payerReference'), clientKey: str(fd, 'clientKey') });
    await submitTopup(actor, input, await fileOf(fd, 'proof'));
    return { message: 'الإيصال اتبعت للمراجعة. هيوصلك إشعار أول ما يتأكد.' };
  });
  revalidatePath('/account/wallet/deposit');
  revalidatePath('/account/wallet');
  return res;
}

export async function walletDepositCancelAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/wallet/deposit');
  const res = await runAction(async () => {
    const { cancelTopup } = await import('@/server/modules/finance/wallet-topups');
    await cancelTopup(actor, str(fd, 'topupId'));
    return { message: 'اتلغت الشحنة.' };
  });
  revalidatePath('/account/wallet/deposit');
  revalidatePath('/account/wallet');
  return res;
}
