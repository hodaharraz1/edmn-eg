'use server';

import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { cookies } from 'next/headers';
import { regenerateDeliveryOtp, reportDeal, reportDeliveryException, reportNotReceived, verifyDeliveryOtp, refreshInvitation, addDealPhotos, cancelDeal, claimInvitation, confirmDealReceipt, createDeal, createProviderDeal, inviteSeller, markDealDelivered, rejectInvitation, respondToChangeRequest, respondToOffer, revokeInvitation, saveDealStep, startDealPayment, submitSellerOffer } from '@/server/modules/deals/service';
import { returnPolicyFromValues } from '@/domain/return-policy';
import { submitProof } from '@/server/modules/payments/service';
import { bool, fileOf, filesOf, int, runAction, str, type ActionState } from '@/server/web/action';
import { requireCustomer } from '@/server/web/session';
import { cairoLocalToDate } from '@/lib/cairo-time';

export async function dealStepAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals/new');
  const step = int(fd, 'step') ?? 1;
  let dealId = str(fd, 'dealId');
  const values = Object.fromEntries([...fd.entries()].filter(([, v]) => typeof v === 'string')) as Record<string, string>;
  // The handover moment is typed in Cairo time; the server would otherwise read it in its own zone (UTC).
  if (values.handoverAt) values.handoverAt = cairoLocalToDate(values.handoverAt).toISOString();
  const res = await runAction(async () => {
    if (!dealId) {
      const d = await createDeal(actor, values as never);
      dealId = d.id;
    } else if (step <= 5) {
      await saveDealStep(actor, dealId, step, values);
    }
    const photos = await filesOf(fd, 'photos');
    if (photos.length) await addDealPhotos(actor, dealId, photos);
  });
  if (res.ok) redirect(`/account/deals/new?deal=${dealId}&step=${Math.min(step + 1, 6)}`);
  return res;
}

/**
 * The raw invitation token exists only once (only its hash is stored). It is handed to the buyer's
 * share screen through a short-lived, httpOnly, path-scoped cookie — never in a URL / browser history.
 */
async function flashInvite(dealId: string, link: string) {
  (await cookies()).set(`edmn_inv_${dealId}`, link.split('/').pop()!, { httpOnly: true, secure: process.env.NODE_ENV === 'production', sameSite: 'strict', path: `/account/deals/${dealId}`, maxAge: 15 * 60 });
}

export async function inviteSellerAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  let link = '';
  const res = await runAction(async () => {
    link = (await inviteSeller(actor, dealId, bool(fd, 'acceptTerms'))).link;
  });
  if (res.ok) {
    await flashInvite(dealId, link);
    redirect(`/account/deals/${dealId}`);
  }
  return res;
}

export async function refreshInviteAction(fd: FormData) {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  let link = '';
  const res = await runAction(async () => {
    link = (await refreshInvitation(actor, dealId)).link;
  });
  if (res.ok) {
    await flashInvite(dealId, link);
    redirect(`/account/deals/${dealId}`);
  }
}

export async function startDealPaymentAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const res = await runAction(async () => {
    await startDealPayment(actor, str(fd, 'dealId'), str(fd, 'method') as 'INSTAPAY');
  });
  revalidatePath(`/account/deals/${str(fd, 'dealId')}`);
  return res;
}

export async function dealProofAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const res = await runAction(async () => {
    await submitProof(actor, str(fd, 'paymentId'), { claimedAmount: str(fd, 'claimedAmount'), reference: str(fd, 'reference'), clientKey: str(fd, 'clientKey') }, await fileOf(fd, 'proof'));
    return { message: 'إثبات الدفع وصلنا، وبنراجعه دلوقتي.' };
  });
  revalidatePath(`/account/deals/${str(fd, 'dealId')}`);
  return res;
}

export async function dealDeliveredAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const res = await runAction(async () => {
    await markDealDelivered(actor, str(fd, 'dealId'), str(fd, 'note'), await filesOf(fd, 'proof'));
    return { message: 'الشحن اتسجل. وقت التسليم اطلب رمز الاستلام من المشتري.' };
  });
  revalidatePath(`/account/deals/${str(fd, 'dealId')}`);
  return res;
}

export async function dealConfirmAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const res = await runAction(async () => {
    await confirmDealReceipt(actor, str(fd, 'dealId'));
    return { message: 'أكدت الاستلام وإن المنتج مطابق. مستحقات البائع مش هتتاح له غير بعد مراجعة وموافقة الإدارة.' };
  });
  revalidatePath(`/account/deals/${str(fd, 'dealId')}`);
  return res;
}

export async function cancelDealAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const res = await runAction(async () => cancelDeal(actor, str(fd, 'dealId'), str(fd, 'reason')));
  revalidatePath(`/account/deals/${str(fd, 'dealId')}`);
  return res;
}

function payoutFrom(fd: FormData) {
  const type = str(fd, 'payoutType');
  return type === 'BANK_ACCOUNT'
    ? { type: 'BANK_ACCOUNT' as const, holderName: str(fd, 'holderName'), bankName: str(fd, 'bankName'), accountNumber: str(fd, 'accountNumber'), iban: str(fd, 'iban') }
    : type === 'MOBILE_WALLET'
      ? { type: 'MOBILE_WALLET' as const, holderName: str(fd, 'holderName'), walletProvider: str(fd, 'walletProvider'), walletNumber: str(fd, 'walletNumber') }
      : { type: 'INSTAPAY' as const, holderName: str(fd, 'holderName'), instapayAddress: str(fd, 'instapayAddress') };
}
const fdValues = (fd: FormData) => Object.fromEntries([...fd.entries()].filter(([, v]) => typeof v === 'string')) as Record<string, string>;
const policyFrom = (fd: FormData) => returnPolicyFromValues((k) => str(fd, k), (k) => fd.getAll(k).map(String));

/** "Accept and continue": binds the invitation to the signed-in account, then opens the deal page. */
export async function claimInviteAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const token = str(fd, 'token');
  const actor = await requireCustomer(`/deal/invite/${token}`);
  let dealId = '';
  const res = await runAction(async () => {
    dealId = await claimInvitation(actor, token);
  });
  if (res.ok) redirect(`/account/deals/${dealId}`);
  return res;
}

/** Seller offer (first offer with own details, or a counter-offer). */
export async function sellerOfferAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const values = fdValues(fd);
  const first = str(fd, 'first') === '1';
  const res = await runAction(async () => {
    await submitSellerOffer(
      actor,
      dealId,
      {
        ...(first ? { details: { fullName: str(fd, 'fullName'), contactEmail: str(fd, 'contactEmail') }, location: Object.fromEntries(Object.entries(values).filter(([k]) => k.startsWith('loc_')).map(([k, v]) => [k.slice(4), v])), payout: payoutFrom(fd) } : {}),
        offer: { unitPrice: str(fd, 'unitPrice'), shippingFee: str(fd, 'shippingFee'), deliveryMethod: str(fd, 'deliveryMethod'), processingDays: str(fd, 'processingDays') as unknown as number, deliveryMinDays: str(fd, 'deliveryMinDays') as unknown as number, deliveryMaxDays: str(fd, 'deliveryMaxDays') as unknown as number, defects: str(fd, 'defects'), accessories: str(fd, 'accessories'), warranty: str(fd, 'warranty') },
        returnPolicy: policyFrom(fd),
        message: str(fd, 'message'),
      },
      bool(fd, 'acceptTerms'),
    );
    return { message: 'عرضك اتبعت للمشتري يراجعه.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** Buyer: accept the seller's offer / request a return-policy change / reject. */
export async function buyerOfferResponseAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const decision = str(fd, 'decision') as 'ACCEPT' | 'REQUEST_CHANGE' | 'REJECT';
  const res = await runAction(async () => {
    await respondToOffer(actor, dealId, int(fd, 'version') ?? 0, decision, decision === 'REQUEST_CHANGE' ? { returnPolicy: policyFrom(fd), message: str(fd, 'message') } : undefined);
    return { message: decision === 'ACCEPT' ? 'اتفقتوا على الشروط. تقدر تدفع دلوقتي.' : decision === 'REJECT' ? 'العرض اترفض والصفقة اتلغت.' : 'طلب التعديل اتبعت للبائع.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** Seller: accept or reject the buyer's change request (counter-offer goes through sellerOfferAction). */
export async function sellerChangeResponseAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const decision = str(fd, 'decision') === 'ACCEPT' ? 'ACCEPT' : 'REJECT';
  const res = await runAction(async () => {
    await respondToChangeRequest(actor, dealId, int(fd, 'version') ?? 0, decision);
    return { message: decision === 'ACCEPT' ? 'التعديل اتقبل، واتفقتوا على الشروط.' : 'التعديل اترفض، وعرضك السابق لسه قائم.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

export async function revokeInviteAction(fd: FormData) {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  await runAction(async () => revokeInvitation(actor, dealId));
  revalidatePath(`/account/deals/${dealId}`);
}

export async function rejectInviteAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const token = str(fd, 'token');
  const dealId = str(fd, 'dealId');
  const actor = await requireCustomer(token ? `/deal/invite/${token}` : '/account/deals');
  const res = await runAction(async () => {
    await rejectInvitation(actor, token ? { token } : { dealId }, str(fd, 'reason'));
    return { message: 'بلّغنا المشتري إنك رفضت الصفقة.' };
  });
  if (dealId) revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** Seller / courier enters the buyer's handover code at physical handover. Moves no money. */
export async function verifyDeliveryOtpAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const res = await runAction(async () => {
    await verifyDeliveryOtp(actor, dealId, str(fd, 'code'));
    return { message: 'التسليم اتأكد برمز الاستلام.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** New handover code (always delivered to the BUYER); the previous one stops working. */
export async function regenerateDeliveryOtpAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const res = await runAction(async () => {
    await regenerateDeliveryOtp(actor, dealId);
    return { message: 'رمز استلام جديد اتبعت للمشتري. الرمز القديم مبقاش صالح.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** Buyer: "لم أستلم المنتج فعليًا" — a delivery conflict after a verified handover; funds stay held. */
export async function reportNotReceivedAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const res = await runAction(async () => {
    const r = await reportNotReceived(actor, dealId, str(fd, 'description'));
    return { message: r.conflict ? 'البلاغ اتسجل، والصفقة اتحولت لمراجعة فريق العمليات. المبلغ متوقّف عند اضمن لحد القرار.' : 'نزاع عدم الاستلام اتفتح. المبلغ متوقّف عند اضمن لحد القرار.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/** Buyer or seller: the handover code cannot be used → Operations review (never an automatic release). */
export async function reportDeliveryExceptionAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const res = await runAction(async () => {
    await reportDeliveryException(actor, dealId, str(fd, 'description'));
    return { message: 'التسليم اتحوّل لمراجعة فريق العمليات. مفيش أي مبلغ هيتصرف قبل القرار.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}

/**
 * SAFE-DEALS: a provider starts a SERVICE/ADVANCE deal in one screen. The price they set becomes the
 * offer the claimer must accept; the raw link is flashed into a short-lived httpOnly cookie and never
 * put in the URL.
 */
export async function providerDealAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals/new-service');
  const values = fdValues(fd);
  let dealId = '';
  let link = '';
  const res = await runAction(async () => {
    if (!bool(fd, 'lawful')) throw new Error('لازم تقرّ إن الصفقة مش مخالفة للقانون المصري');
    const r = await createProviderDeal(actor, {
      dealType: str(fd, 'dealType') as 'SERVICE' | 'ADVANCE',
      title: str(fd, 'title'),
      description: str(fd, 'description'),
      unitPrice: str(fd, 'unitPrice'),
      deliveryMethod: str(fd, 'deliveryMethod'),
      processingDays: str(fd, 'processingDays') as unknown as number,
      deliveryMinDays: str(fd, 'deliveryMinDays') as unknown as number,
      deliveryMaxDays: str(fd, 'deliveryMaxDays') as unknown as number,
      deliverBy: cairoLocalToDate(str(fd, 'deliverBy')),
      handoverPlace: str(fd, 'handoverPlace'),
      inspectionDays: str(fd, 'inspectionDays') as unknown as number,
      details: { fullName: str(fd, 'fullName'), contactEmail: str(fd, 'contactEmail') },
      location: Object.fromEntries(Object.entries(values).filter(([k]) => k.startsWith('loc_')).map(([k, v]) => [k.slice(4), v])) as never,
      payout: payoutFrom(fd),
      returnPolicy: { type: 'NONE', conditions: [], shippingPayer: 'BY_REASON', notes: '' },
      message: str(fd, 'message'),
      acceptTerms: bool(fd, 'acceptTerms'),
    });
    dealId = r.dealId;
    link = r.link;
    return { message: 'الصفقة اتعملت. ابعت اللينك للطرف التاني يفتحه ويوافق على السعر.' };
  });
  if (res.ok) {
    await flashInvite(dealId, link);
    redirect(`/account/deals/${dealId}`);
  }
  return res;
}

/** The claimer accepts the provider's price from the link page (after the link is bound to them). */
export async function acceptProviderPriceAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const token = str(fd, 'token');
  const actor = await requireCustomer(`/deal/invite/${token}`);
  let dealId = '';
  const res = await runAction(async () => {
    if (!bool(fd, 'lawful')) throw new Error('لازم تقرّ إن الصفقة مش مخالفة للقانون المصري');
    dealId = await claimInvitation(actor, token);
    await respondToOffer(actor, dealId, int(fd, 'version') ?? 0, 'ACCEPT');
    return { message: 'وافقت على السعر. تقدر تدفع دلوقتي من صفحة الصفقة.' };
  });
  if (res.ok) redirect(`/account/deals/${dealId}`);
  return res;
}

/** Either party: report a problem on the deal (a record for Operations; no money moves). */
export async function reportDealAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/account/deals');
  const dealId = str(fd, 'dealId');
  const res = await runAction(async () => {
    await reportDeal(actor, dealId, { reason: str(fd, 'reason') as never, note: str(fd, 'note') });
    return { message: 'البلاغ اتسجل، وفريق العمليات هيراجعه.' };
  });
  revalidatePath(`/account/deals/${dealId}`);
  return res;
}
