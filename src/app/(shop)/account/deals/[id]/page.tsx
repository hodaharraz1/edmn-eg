import { randomUUID } from 'node:crypto';
import { DealTimer } from '@/app/_components/deal-timer';
import Link from '@/ui/link';
import { cookies } from 'next/headers';
import { notFound } from 'next/navigation';
import { and, asc, eq, inArray, sql } from 'drizzle-orm';
import { Scale } from 'lucide-react';
import {
  buyerOfferResponseAction,
  cancelDealAction,
  dealConfirmAction,
  dealDeliveredAction,
  dealProofAction,
  regenerateDeliveryOtpAction,
  reportDealAction,
  reportDeliveryExceptionAction,
  reportNotReceivedAction,
  verifyDeliveryOtpAction,
  refreshInviteAction,
  rejectInviteAction,
  revokeInviteAction,
  sellerChangeResponseAction,
  sellerOfferAction,
  startDealPaymentAction,
} from '@/app/_actions/deals';
import { dealGraph, deliveryOtpEvents, deliveryOtpForBuyer, termsHistory, type Terms } from '@/server/modules/deals/service';
import { enabledPaymentMethods, submissionsFor } from '@/server/modules/payments/service';
import { getSetting } from '@/server/modules/settings';
import { buyerDisputeWindowOpen, canEscalateNotReceived, deliveryEscalationAt } from '@/domain/safe-deals';
import type { StoredLocation } from '@/server/modules/locations';
import { isDomainError } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { disputes, governorates, users } from '@/server/db/schema';
import { requireCustomer } from '@/server/web/session';
import { formatDate, formatEGP, toInputAmount } from '@/lib/format';
import { ActionForm, ConfirmSubmit, SubmitButton } from '@/ui/action-form';
import { CopyButton, FileInput } from '@/ui/client';
import { buttonClass, LinkButton } from '@/ui/button';
import { Breadcrumbs, DefinitionList, PageHeader } from '@/ui/data';
import { Alert, Badge, StatusChip } from '@/ui/feedback';
import { Checkbox, Field, Input, Radio, Select, Textarea } from '@/ui/form';
import { TestBadge, TestMoneyNotice } from '@/app/_components/test-money';
import { DealShare } from '@/app/_components/deal-share';
import { DealStatusPanel } from '@/app/_components/deal-status';
import type { DealStatus } from '@/domain/machines';
import { LocationPicker } from '@/app/_components/location-picker';
import { ReturnPolicyFields } from '@/app/_components/return-policy-fields';
import { ReturnPolicyView } from '@/app/_components/return-policy-view';
import { ContactVerification } from '@/app/_components/contact-verification';
import { MessageCtaLink } from '@/app/_components/message-cta';
import { dealMessagingAvailable, unreadForContext } from '@/server/modules/messaging/service';
import { dealUsesPolicy } from '@/server/modules/used/snapshots';
import { UsedDealSection } from './used-section';

const APP_URL = process.env.APP_URL ?? 'http://localhost:3000';
const NEGOTIATION = ['SELLER_JOINED', 'OFFER_PENDING_BUYER', 'CHANGE_REQUESTED'];
const BUYER_CANCELLABLE = ['DRAFT', 'INVITED', 'SELLER_JOINED', 'OFFER_PENDING_BUYER', 'CHANGE_REQUESTED', 'ACCEPTED', 'PAYMENT_PENDING'];

export const metadata = { title: 'صفقة محمية', referrer: 'no-referrer' as const };

export default async function DealDetail(props: { params: Promise<{ id: string }> }) {
  const actor = await requireCustomer('/account/deals');
  const { id } = await props.params;
  let g;
  try {
    g = await dealGraph(actor, id);
  } catch (e) {
    if (isDomainError(e)) notFound();
    throw e;
  }
  const { deal, role, payment } = g;
  const [subs, methods, [dispute], versions, govs, mandatoryNotice, [me]] = await Promise.all([
    payment ? submissionsFor(payment.id) : Promise.resolve([]),
    enabledPaymentMethods(),
    // Only an OPEN dispute blocks the delivery actions; a resolved one (e.g. return/replace) must not.
    db.select().from(disputes).where(and(eq(disputes.dealId, deal.id), inArray(disputes.status, ['OPEN', 'UNDER_REVIEW', 'AWAITING_INFORMATION']))),
    termsHistory(actor, deal.id),
    db.select({ id: governorates.id, nameAr: governorates.nameAr }).from(governorates).orderBy(asc(governorates.sortOrder)),
    getSetting('returns.mandatoryRightsNotice'),
    db.select({ phone: users.phone, email: users.email, phoneVerifiedAt: users.phoneVerifiedAt, emailVerifiedAt: users.emailVerifiedAt, fullName: users.fullName }).from(users).where(eq(users.id, actor.userId!)),
  ]);
  // The buyer's handover code (staging test mode only shows the code itself). Never loaded for the seller.
  const otpView = role === 'BUYER' && deal.status === 'DELIVERED' ? await deliveryOtpForBuyer(actor, deal.id) : null;
  const otpEvents = deal.deliveryAttempt > 0 ? await deliveryOtpEvents(deal.id) : [];
  // SAFE-DEALS: the two new types are declared by the delivering side, so their copy and gates differ.
  // "now" comes from the database (server time), never from a clock read during render.
  const [{ now: dbNow }] = (await db.execute<{ now: Date }>(sql`select now() as now`)).rows;
  const declared = deal.dealType !== 'PRODUCT';
  const declarationLocked = deal.dealType === 'ADVANCE' && !!deal.handoverAt && deal.handoverAt.getTime() > dbNow.getTime();
  // The same rule the server enforces: only SERVICE/ADVANCE close the buyer's dispute window; PRODUCT keeps its path.
  const windowExpired = !buyerDisputeWindowOpen({ dealType: deal.dealType, buyerResponseDueAt: deal.buyerResponseDueAt, now: dbNow });
  // A seller who never declares delivery cannot freeze the money: the buyer may escalate after deliverBy + grace.
  const graceHours = await getSetting('safeDeals.deliveryGraceHours');
  const escalationAt = deliveryEscalationAt({ dealType: deal.dealType, deliveryDeadline: deal.deliveryDeadline, handoverAt: deal.handoverAt, graceHours });
  const canEscalate = canEscalateNotReceived({ dealType: deal.dealType, status: deal.status, deliveredAt: deal.deliveredAt, escalationAt, now: dbNow });
  // PRODUCT: the window opens on a verified handover code. SERVICE/ADVANCE: on the seller's declaration.
  const handoverOpen =
    (deal.status === 'DELIVERY_HANDOVER_VERIFIED' || deal.status === 'BUYER_CONFIRMATION_PENDING') &&
    (deal.dealType === 'PRODUCT' ? !!deal.handoverVerifiedAt : !!deal.deliveredAt);
  // Deals that reached BUYER_CONFIRMATION_PENDING before the handover code existed: Operations review only.
  const legacyNoHandover = deal.status === 'BUYER_CONFIRMATION_PENDING' && !deal.handoverVerifiedAt;
  // SAFE-DEALS: on a provider-started deal the creator is the SELLER, so the share link belongs to them.
  const starter = deal.initiatedBy === 'SELLER' ? role === 'SELLER' : role === 'BUYER';
  const flash = starter && deal.status === 'INVITED' ? (await cookies()).get(`edmn_inv_${deal.id}`)?.value : undefined;
  const inviteLink = flash && /^[A-Za-z0-9_-]{30,100}$/.test(flash) ? `${APP_URL}/deal/invite/${flash}` : null;
  const govName = (gid?: number | null) => govs.find((x) => x.id === gid)?.nameAr ?? '—';
  const open = [...versions].reverse().find((v) => v.status === 'PROPOSED');
  const openTerms = open?.terms as Terms | undefined;
  const lastSeller = [...versions].reverse().find((v) => v.proposedBy === 'SELLER');
  const agreed = deal.agreedTerms as Terms | null;
  const dests = (payment?.destinationSnapshot as { label: string; details: Record<string, string>; isTest?: boolean }[] | null) ?? [];
  const isSeller = role === 'SELLER';
  const isBuyer = role === 'BUYER';
  // Conversation opens once the seller has securely claimed the invitation (identity bound to the deal).
  const canMessage = dealMessagingAvailable(deal);
  const unreadMsgs = canMessage ? await unreadForContext(actor, { dealId: deal.id }) : 0;
  // Trusted Used Commerce: documented used item (structured condition, frozen snapshot, structured problems).
  const usedDeal = !!(await dealUsesPolicy(db, deal));
  const problemHref = usedDeal ? `/account/deals/${deal.id}/problem` : `/account/disputes/new?deal=${deal.id}`;

  return (
    <div className="space-y-4">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'الصفقات المحمية', href: '/account/deals' }, { label: g.ref }]} />}
        title={deal.title}
        description={`صفقة محمية · ${g.ref}`}
        actions={<><Badge tone={isBuyer ? 'brand' : 'accent'}>{deal.initiatedBy === 'SELLER' ? (role === 'SELLER' ? 'انت مقدّم الخدمة' : 'انت اللي بتدفع') : isBuyer ? 'انت المشتري' : 'انت البائع'}</Badge><StatusChip status={deal.status === 'DELIVERED' ? 'DEAL_SHIPPED' : deal.status} kind="deal" />{canMessage && <MessageCtaLink href={`/account/messages/open?deal=${deal.id}`} label={isBuyer ? 'تواصل مع البائع' : 'تواصل مع المشتري'} unread={unreadMsgs} />}</>}
      />

      <DealStatusPanel status={deal.status as DealStatus} role={isBuyer ? 'BUYER' : 'SELLER'} openDispute={!!dispute} />

      {inviteLink && <DealShare url={inviteLink} dealRef={g.ref} />}
      {['ACTIVE', 'DELIVERED'].includes(deal.status) && deal.deliveryDeadline && !dispute && (
        <DealTimer
          testid="deal-delivery-timer"
          deadline={deal.deliveryDeadline.toISOString()}
          serverNow={new Date().toISOString()}
          label="الوقت المتبقي للتسليم"
          overdueLabel="متأخر عن الموعد"
          actions={canMessage ? [{ href: `/account/messages/open?deal=${deal.id}`, label: isBuyer ? 'تواصل مع البائع' : 'تواصل مع المشتري' }, ...(isBuyer ? [{ href: `/account/disputes/new?deal=${deal.id}`, label: 'عندي مشكلة' }] : [])] : undefined}
        />
      )}
      {handoverOpen && deal.buyerResponseDueAt && !dispute && (
        <DealTimer
          testid="deal-inspection-timer"
          deadline={deal.buyerResponseDueAt.toISOString()}
          serverNow={new Date().toISOString()}
          label="الوقت المتبقي لتأكيد حالة المنتج"
          overdueLabel="انتهت مهلة تأكيد حالة المنتج — الإدارة بتراجع الاستحقاق"
          actions={isBuyer ? [{ href: '#delivery-choice', label: 'أكّد الاستلام أو بلّغ عن مشكلة' }] : undefined}
        />
      )}
      {isBuyer && deal.status === 'DRAFT' && <Alert tone="info">طلب الصفقة لسه مكملش. <Link href={`/account/deals/new?deal=${deal.id}&step=${Math.min(deal.wizardStep, 6)}`} className="underline">كمّل الطلب</Link></Alert>}
      {starter && deal.status === 'INVITED' && (
        <div className="card space-y-3 p-4 text-sm">
          <p>{deal.initiatedBy === 'SELLER' ? 'مستنيين الطرف التاني يفتح اللينك ويوافق على السعر. لو اللينك ضاع، اعمل لينك جديد (القديم هيبطل يشتغل فورًا).' : 'مستنيين البائع يدخل من الرابط. لو الرابط ضاع، اعمل رابط جديد (القديم هيبطل يشتغل فورًا).'}</p>
          <div className="flex flex-wrap gap-2">
            <form action={refreshInviteAction}><input type="hidden" name="dealId" value={deal.id} /><button className={buttonClass('outline', 'sm')}>اعمل رابط جديد</button></form>
            <form action={revokeInviteAction}><input type="hidden" name="dealId" value={deal.id} /><button className={buttonClass('ghost', 'sm')}>ألغِ الرابط وعدّل الطلب</button></form>
          </div>
        </div>
      )}

      <section className="card p-5">
        <h2 className="mb-3 font-bold text-brand-950">{deal.dealType === 'PRODUCT' ? 'طلب المشتري' : 'تفاصيل الصفقة'}</h2>
        <DefinitionList items={[
          { label: 'المنتج', value: `${deal.title} × ${deal.quantity}` },
          { label: 'الحالة', value: deal.condition === 'NEW' ? 'جديد' : 'مستعمل' },
          { label: deal.dealType === 'PRODUCT' ? 'المشتري' : 'اللي بيدفع', value: g.buyerName },
          { label: deal.dealType === 'PRODUCT' ? 'البائع' : 'مقدّم الخدمة', value: deal.sellerFullName ?? (starter && deal.initiatedBy === 'BUYER' && deal.sellerName ? `${deal.sellerName} (لسه مدخلش)` : 'لسه مدخلش') },
          { label: 'قيمة الصفقة + الشحن', value: formatEGP(deal.totalAmount) },
          // Fees are always read from the frozen columns (an engine snapshot or the SAFE-DEALS settings).
          ...(deal.feeAmount > 0
            ? [isBuyer ? { label: 'رسوم خدمة الضمان من اضمن', value: formatEGP(deal.buyerFeeAmount) } : { label: 'رسوم خدمة الضمان على البائع', value: `−${formatEGP(deal.sellerFeeAmount)}` }]
            : []),
          { label: isBuyer ? 'الإجمالي المطلوب' : 'صافي استحقاقك', value: formatEGP(isBuyer ? deal.buyerPays : deal.sellerReceives) },
          { label: 'التسليم المتوقع', value: `${deal.deliveryMethod ?? '—'} · قبل ${formatDate(deal.deliveryDeadline)}` },
          { label: 'مدة الفحص', value: `${deal.inspectionDays} يوم` },
          { label: 'شروط خاصة', value: deal.customTerms ?? 'مفيش' },
          ...(isSeller && deal.sellerPayoutMasked ? [{ label: 'وسيلة الاستلام المسجّلة في العرض (للمرجع)', value: deal.sellerPayoutMasked }] : []),
        ]} />
        <p className="mt-3 whitespace-pre-line text-sm text-muted">{deal.description}</p>
      </section>

      <UsedDealSection deal={deal} isBuyer={isBuyer} isSeller={isSeller} />

      {(g.buyerLocation || g.sellerLocation) && (
        <section className="card grid gap-4 p-5 sm:grid-cols-2" data-testid="deal-locations">
          {g.buyerLocation && <LocationCard title={isBuyer ? 'عنوان الاستلام (عنوانك)' : 'عنوان المشتري'} loc={g.buyerLocation} gov={govName(g.buyerLocation.governorateId)} />}
          {g.sellerLocation && <LocationCard title={isSeller ? 'عنوان استلام الشحنة منك' : 'عنوان البائع'} loc={g.sellerLocation} gov={govName(g.sellerLocation.governorateId)} />}
          {!(g.buyerLocation && g.sellerLocation) && <p className="text-xs text-muted sm:col-span-2">عنوان الطرف التاني بيظهر بس بعد تأكيد الدفع.</p>}
        </section>
      )}

      {/* ── Seller: first offer ── */}
      {isSeller && deal.status === 'SELLER_JOINED' && (
        <div className="space-y-4">
          {!me.phoneVerifiedAt && (
            <section className="card space-y-2 p-5">
              <h2 className="font-bold">أكّد رقم موبايلك</h2>
              <p className="text-sm text-muted">لازم تأكد رقم موبايلك قبل ما تبعت عرضك.</p>
              <ContactVerification user={me} only={['PHONE']} />
            </section>
          )}
          <div data-testid="seller-offer-form">
          <ActionForm action={sellerOfferAction} className="card space-y-4 p-5">
            <input type="hidden" name="dealId" value={deal.id} />
            <input type="hidden" name="first" value="1" />
            <h2 className="text-lg font-bold">بياناتك وعرضك</h2>
            <div className="grid gap-3 sm:grid-cols-2">
              <Field label="الاسم بالكامل" htmlFor="fullName" required><Input id="fullName" name="fullName" defaultValue={me.fullName} required minLength={3} /></Field>
              <Field label="إيميل للتواصل (اختياري)" htmlFor="contactEmail"><Input id="contactEmail" name="contactEmail" type="email" dir="ltr" defaultValue={me.email ?? ''} /></Field>
            </div>
            <LocationPicker governorates={govs} title="عنوان استلام الشحنة منك" />
            <OfferFields condition={deal.condition} documented={usedDeal} request={{ unitPrice: deal.unitPrice, deliveryMethod: deal.deliveryMethod, deadline: deal.deliveryDeadline }} />
            <ReturnPolicyFields mandatoryNotice={mandatoryNotice} />
            <PayoutFields holder={me.fullName} />
            <Field label="رسالة للمشتري (اختياري)" htmlFor="message"><Textarea id="message" name="message" rows={2} maxLength={1000} /></Field>
            <Checkbox name="acceptTerms" required label={<>أوافق على <Link href="/legal/protected-deal-terms" target="_blank" className="text-brand-700 underline">شروط الصفقات المحمية</Link></>} />
            <SubmitButton variant="success" size="lg" className="w-full sm:w-auto">إرسال العرض للمشتري</SubmitButton>
          </ActionForm>
          </div>
          <details className="card p-4">
            <summary className="cursor-pointer text-sm font-semibold">رفض الصفقة</summary>
            <ActionForm action={rejectInviteAction} className="mt-3 space-y-3">
              <input type="hidden" name="dealId" value={deal.id} />
              <Field label="سبب الرفض" htmlFor="reason" required><Textarea id="reason" name="reason" rows={2} required minLength={3} /></Field>
              <SubmitButton variant="outline">تأكيد الرفض</SubmitButton>
            </ActionForm>
          </details>
        </div>
      )}

      {/* ── Buyer: review seller offer ── */}
      {isBuyer && deal.status === 'OFFER_PENDING_BUYER' && open && openTerms && (
        <section className="card space-y-4 border-brand-200 p-5" data-testid="offer-review">
          <h2 className="text-lg font-bold">عرض البائع (نسخة {open.version})</h2>
          {open.message && <p className="rounded-xl bg-page p-2 text-sm">{open.message}</p>}
          <TermsTable t={openTerms} />
          <div className="flex flex-col gap-2 sm:flex-row">
            <ActionForm action={buyerOfferResponseAction} className="sm:flex-1">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="version" value={open.version} />
              <input type="hidden" name="decision" value="ACCEPT" />
              <SubmitButton variant="success" size="lg" className="w-full">موافق على العرض</SubmitButton>
            </ActionForm>
            <ActionForm action={buyerOfferResponseAction} className="sm:flex-1">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="version" value={open.version} />
              <input type="hidden" name="decision" value="REJECT" />
              <ConfirmSubmit confirm="ترفض العرض وتلغي الصفقة؟" variant="outline" size="lg" className="w-full">رفض</ConfirmSubmit>
            </ActionForm>
          </div>
          <details className="rounded-xl border border-line p-4">
            <summary className="cursor-pointer text-sm font-semibold">طلب تعديل</summary>
            <ActionForm action={buyerOfferResponseAction} className="mt-3 space-y-3">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="version" value={open.version} />
              <input type="hidden" name="decision" value="REQUEST_CHANGE" />
              <ReturnPolicyFields defaults={openTerms.returnPolicy} mandatoryNotice={mandatoryNotice} title="سياسة الإرجاع المطلوبة" />
              <Field label="اكتب التعديل المطلوب" htmlFor="change-message" required><Textarea id="change-message" name="message" rows={2} required minLength={3} /></Field>
              <SubmitButton variant="secondary">إرسال طلب التعديل</SubmitButton>
            </ActionForm>
          </details>
        </section>
      )}
      {isSeller && deal.status === 'OFFER_PENDING_BUYER' && <Alert tone="info">عرضك اتبعت. مستنيين المشتري يراجعه.</Alert>}
      {isBuyer && deal.status === 'SELLER_JOINED' && <Alert tone="info">البائع دخل الصفقة وبيجهّز عرضه (الشحن وسياسة الإرجاع).</Alert>}
      {isBuyer && deal.status === 'CHANGE_REQUESTED' && <Alert tone="info">طلب التعديل اتبعت. مستنيين رد البائع.</Alert>}

      {/* ── Seller: answer a change request ── */}
      {isSeller && deal.status === 'CHANGE_REQUESTED' && open && openTerms && (
        <section className="card space-y-4 border-amber-200 p-5" data-testid="change-request">
          <h2 className="text-lg font-bold">المشتري طلب تعديل (نسخة {open.version})</h2>
          {open.message && <p className="rounded-xl bg-amber-50 p-2 text-sm">{open.message}</p>}
          <div><p className="text-sm font-semibold">سياسة الإرجاع المطلوبة</p><ReturnPolicyView policy={openTerms.returnPolicy} mandatoryNotice={openTerms.mandatoryRightsNotice} /></div>
          <div className="flex flex-col gap-2 sm:flex-row">
            <ActionForm action={sellerChangeResponseAction} className="sm:flex-1">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="version" value={open.version} />
              <input type="hidden" name="decision" value="ACCEPT" />
              <SubmitButton variant="success" size="lg" className="w-full">قبول التعديل</SubmitButton>
            </ActionForm>
            <ActionForm action={sellerChangeResponseAction} className="sm:flex-1">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="version" value={open.version} />
              <input type="hidden" name="decision" value="REJECT" />
              <SubmitButton variant="outline" size="lg" className="w-full">رفض التعديل (عرضي السابق قائم)</SubmitButton>
            </ActionForm>
          </div>
          <details className="rounded-xl border border-line p-4">
            <summary className="cursor-pointer text-sm font-semibold">عرض مقابل</summary>
            <ActionForm action={sellerOfferAction} className="mt-3 space-y-3">
              <input type="hidden" name="dealId" value={deal.id} />
              <input type="hidden" name="first" value="0" />
              <OfferFields condition={deal.condition} documented={usedDeal} request={{ unitPrice: deal.unitPrice, deliveryMethod: deal.deliveryMethod, deadline: deal.deliveryDeadline }} defaults={(lastSeller?.terms as Terms | undefined) ?? openTerms} />
              <ReturnPolicyFields defaults={openTerms.returnPolicy} mandatoryNotice={mandatoryNotice} />
              <Field label="رسالة للمشتري" htmlFor="counter-message"><Textarea id="counter-message" name="message" rows={2} maxLength={1000} /></Field>
              <Checkbox name="acceptTerms" required label="أؤكد صحة العرض وأوافق على شروط الصفقات المحمية" />
              <SubmitButton>ابعت العرض المقابل</SubmitButton>
            </ActionForm>
          </details>
        </section>
      )}

      {/* ── Agreed snapshot (immutable) ── */}
      {agreed && (
        <section className="card space-y-3 p-5" data-testid="agreed-terms">
          <h2 className="font-bold">الشروط المتفق عليها (نسخة {deal.agreedVersion}) <span className="text-xs font-normal text-muted">· {formatDate(deal.agreedAt, true)}</span></h2>
          <TermsTable t={agreed} />
        </section>
      )}

      {isBuyer && deal.status === 'PAYMENT_PENDING' && !payment && (
        <ActionForm action={startDealPaymentAction} className="card space-y-3 p-5">
          <input type="hidden" name="dealId" value={deal.id} />
          <h2 className="font-bold">اختار طريقة الدفع</h2>
          {methods.map((m, i) => <Radio key={m.code} name="method" value={m.code} defaultChecked={i === 0} label={m.nameAr} />)}
          <SubmitButton>متابعة</SubmitButton>
        </ActionForm>
      )}

      {isBuyer && payment && (payment.status === 'AWAITING_PAYMENT' || payment.status === 'REJECTED') && (
        <section className="card grid gap-5 p-5 lg:grid-cols-2">
          <div className="space-y-3">
            <h2 className="font-bold">حوّل {formatEGP(payment.amountDue, { fixed: true })} إلى:</h2>
            {(payment.isTest || dests.some((d) => d.isTest !== false)) && <TestMoneyNotice />}
            {dests.map((d, i) => (
              <dl key={i} className="space-y-1 rounded-xl border border-line p-3 text-sm">
                <dt className="flex items-center gap-2 font-semibold">{d.label} {d.isTest !== false && <TestBadge />}</dt>
                {Object.entries(d.details).map(([k, v]) => <dd key={k} className="flex justify-between gap-2"><span className="text-muted">{k}</span><span className="flex items-center gap-2 ltr">{v} <CopyButton value={v} /></span></dd>)}
              </dl>
            ))}
            {payment.status === 'REJECTED' && <Alert tone="danger">إثبات الدفع اللي فات اترفض: {subs[0]?.reviewReason}</Alert>}
          </div>
          <ActionForm action={dealProofAction} className="space-y-3" encType="multipart/form-data">
            <input type="hidden" name="dealId" value={deal.id} />
            <input type="hidden" name="paymentId" value={payment.id} />
            <input type="hidden" name="clientKey" value={randomUUID()} />
            <FileInput name="proof" label="إثبات التحويل" accept="image/jpeg,image/png,image/webp,application/pdf" required />
            <Field label="المبلغ المحوّل" htmlFor="claimedAmount"><Input id="claimedAmount" name="claimedAmount" defaultValue={toInputAmount(payment.amountDue)} dir="ltr" required /></Field>
            <Field label="رقم العملية" htmlFor="reference"><Input id="reference" name="reference" dir="ltr" /></Field>
            <SubmitButton>رفع إثبات الدفع</SubmitButton>
          </ActionForm>
        </section>
      )}
      {deal.status === 'PAYMENT_UNDER_REVIEW' && <Alert tone="info">فريق اضمن بيراجع إثبات الدفع.</Alert>}
      {deal.status === 'ACTIVE' && isBuyer && (
        <Alert tone="success" title="الصفقة شغالة">
          اضمن أكّد إن الدفع وصل. البائع مش هيستحق المبلغ غير بعد التحقق من التسليم برمز الاستلام، وبعدها تأكيدك إن المنتج مطابق (أو انتهاء مهلتك بدون اعتراض)، ومش هيتاح له غير بموافقة الإدارة.
          {!dispute && <span className="mt-2 block"><Link href={`/account/disputes/new?deal=${deal.id}&reason=NOT_RECEIVED`} className="underline">لسه مستلمتش</Link></span>}
        </Alert>
      )}

      {isSeller && deal.status === 'ACTIVE' && !declarationLocked && (
        <ActionForm action={dealDeliveredAction} className="card space-y-3 p-5" encType="multipart/form-data">
          <input type="hidden" name="dealId" value={deal.id} />
          <Alert tone="success">
            {declared
              ? 'اضمن أكّد إن الطرف التاني دفع. سجّل التسليم بملاحظة وإثبات (ملف أو صورة) — ده دليل التسليم للنوع ده، ومفيش رمز استلام. بعدها بتفتح مهلته للاعتراض.'
              : 'اضمن أكّد إن المشتري دفع. اشحن المنتج حسب الاتفاق، وبعدها سجّل الشحن. وقت التسليم الفعلي المشتري هيديك رمز الاستلام.'}
          </Alert>
          <Field label={declared ? 'وصف التسليم (إجباري)' : 'تفاصيل الشحن'} htmlFor="note" required={declared}>
            <Textarea id="note" name="note" rows={2} required={declared} placeholder={declared ? 'مثال: سلمت ملفات الشعار النهائية على الإيميل المتفق عليه' : 'اتشحن مع… رقم البوليصة…'} />
          </Field>
          <FileInput name="proof" multiple label={declared ? 'إثبات التسليم (إجباري — ملف أو صورة)' : 'إثبات الشحن (بوليصة / صورة)'} accept="image/jpeg,image/png,image/webp,application/pdf" />
          <SubmitButton>{declared ? 'سلّمت' : 'تسجيل الشحن'}</SubmitButton>
        </ActionForm>
      )}
      {isSeller && deal.status === 'ACTIVE' && declarationLocked && (
        <Alert tone="info" title="ميعاد الاستلام لسه مجاش">
          تقدر تسجّل «سلّمت» بعد {formatDate(deal.handoverAt, true)}، لأن ده الميعاد المتفق عليه والمهلة بتبدأ منه.
        </Alert>
      )}

      {canEscalate && (
        <section className="card space-y-3 border-amber-200 bg-amber-50 p-5" data-testid="not-received-escalation">
          <h2 className="font-bold">ما استلمتش؟</h2>
          <p className="text-sm">الميعاد المتفق عليه عدّى ومفيش تسليم متسجّل. تقدر تفتح بلاغ عدم استلام، والفلوس تفضل محجوزة عند اضمن لحد ما الإدارة تقرر.</p>
          <ActionForm action={reportNotReceivedAction} className="space-y-2">
            <input type="hidden" name="dealId" value={deal.id} />
            <Field label="احكي اللي حصل" htmlFor="escalate-desc" required><Textarea id="escalate-desc" name="description" rows={2} required minLength={3} /></Field>
            <SubmitButton variant="outline">ما استلمتش — افتح بلاغ</SubmitButton>
          </ActionForm>
        </section>
      )}

      {['ACTIVE', 'DELIVERED', 'DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING', 'BUYER_CONFIRMED_RECEIPT', 'ENTITLED_AWAITING_RELEASE'].includes(deal.status) && (
        <details className="card p-4 text-sm" data-testid="deal-report">
          <summary className="cursor-pointer font-semibold">بلّغ عن مشكلة في الصفقة</summary>
          <ActionForm action={reportDealAction} className="mt-3 space-y-2">
            <input type="hidden" name="dealId" value={deal.id} />
            <Field label="السبب" htmlFor="report-reason" required>
              <Select id="report-reason" name="reason" defaultValue="NOT_AS_DESCRIBED">
                <option value="NOT_AS_DESCRIBED">مش زي المتفق عليه</option>
                <option value="NO_DELIVERY">مفيش تسليم</option>
                <option value="ABUSE">إساءة أو تهديد</option>
                <option value="FRAUD">اشتباه نصب</option>
                <option value="OTHER">حاجة تانية</option>
              </Select>
            </Field>
            <Field label="تفاصيل (اختياري)" htmlFor="report-note"><Textarea id="report-note" name="note" rows={2} /></Field>
            <SubmitButton variant="outline" size="sm">ابعت البلاغ</SubmitButton>
          </ActionForm>
          <p className="mt-2 text-xs text-muted">البلاغ بيتسجل لفريق العمليات، ومش بيحوّل فلوس ولا بيفتح نزاع لوحده.</p>
        </details>
      )}

      {/* ── Buyer: handover code (belongs to the buyer; never shown to the seller) ── */}
      {isBuyer && deal.status === 'DELIVERED' && !dispute && (
        <section className="card space-y-3 border-brand-200 p-5" data-testid="buyer-handover-code">
          <h2 className="font-bold">رمز الاستلام</h2>
          <p className="text-sm">البائع سجّل الشحن يوم {formatDate(deal.deliveredAt, true)}. {deal.deliveryNote}</p>
          <p className="text-sm">ادّي الرمز للبائع أو المندوب <strong>بس لما تستلم المنتج فعلًا</strong>. الرمز بيثبت التسليم بس، ومش معناه إنك موافق على حالة المنتج، ومفيش أي مبلغ بيتصرف للبائع بيه.</p>
          {otpView?.active ? (
            <>
              {otpView.testCode ? (
                <div className="rounded-xl border-2 border-dashed border-amber-400 bg-amber-50 p-3 text-center" data-testid="staging-otp">
                  <p className="text-xs font-bold text-amber-900">رمز تجريبي — بيئة Staging</p>
                  <p className="mt-1 text-3xl font-bold tracking-[0.4em] ltr" data-testid="staging-otp-code">{otpView.testCode}</p>
                  <p className="text-[11px] text-amber-900">في النسخة الحقيقية الرمز بيوصلك في رسالة SMS بس.</p>
                </div>
              ) : (
                <p className="rounded-xl bg-page p-2 text-sm">بعتنالك الرمز في رسالة SMS على رقم موبايلك.</p>
              )}
              <p className="text-xs text-muted">صالح لحد {formatDate(otpView.expiresAt ?? null, true)} · المحاولات الباقية: {otpView.attemptsLeft}</p>
            </>
          ) : (
            <p className="rounded-xl bg-amber-50 p-2 text-sm">مفيش رمز صالح دلوقتي (صلاحيته خلصت أو المحاولات خلصت). اطلب رمز جديد.</p>
          )}
          <ActionForm action={regenerateDeliveryOtpAction}>
            <input type="hidden" name="dealId" value={deal.id} />
            <SubmitButton variant="outline" size="sm">ابعت رمز جديد</SubmitButton>
          </ActionForm>
          <details className="rounded-xl border border-line p-3 text-sm">
            <summary className="cursor-pointer font-semibold">المنتج موصلش / مشكلة في التسليم</summary>
            <ActionForm action={reportNotReceivedAction} className="mt-2 space-y-2">
              <input type="hidden" name="dealId" value={deal.id} />
              <Field label="احكي اللي حصل" htmlFor="nr-desc" required><Textarea id="nr-desc" name="description" rows={2} required minLength={3} /></Field>
              <SubmitButton variant="outline" size="sm">افتح نزاع عدم استلام</SubmitButton>
            </ActionForm>
          </details>
        </section>
      )}

      {legacyNoHandover && !dispute && (
        <section className="card space-y-2 border-amber-200 bg-amber-50 p-5 text-sm" data-testid="legacy-handover">
          <p className="font-semibold">الصفقة دي متمّش فيها تحقق من التسليم برمز الاستلام.</p>
          <p>مفيش أي مبلغ هيتصرف تلقائيًا. اطلب مراجعة من فريق العمليات عشان يأكدوا التسليم أو يحلوا المشكلة.</p>
          <ActionForm action={reportDeliveryExceptionAction} className="space-y-2">
            <input type="hidden" name="dealId" value={deal.id} />
            <Field label="اشرح الموقف" htmlFor="legacy-desc" required><Textarea id="legacy-desc" name="description" rows={2} required minLength={3} /></Field>
            <SubmitButton variant="outline" size="sm">اطلب مراجعة العمليات</SubmitButton>
          </ActionForm>
        </section>
      )}

      {/* ── Seller: handover verification. There is NO "buyer received" button for the seller. ── */}
      {isSeller && deal.status === 'DELIVERED' && !dispute && (
        <section className="card space-y-3 border-brand-200 p-5" data-testid="handover-verify">
          <h2 className="font-bold">تأكيد التسليم</h2>
          <p className="text-sm text-muted">لما تسلّم المنتج للمشتري إيد بإيد أو مع المندوب، اطلب منه رمز الاستلام واكتبه هنا. الرمز بيوصل للمشتري بس.</p>
          <ActionForm action={verifyDeliveryOtpAction} className="flex flex-col gap-2 sm:flex-row sm:items-end">
            <input type="hidden" name="dealId" value={deal.id} />
            <Field label="رمز الاستلام" htmlFor="otp-code" className="sm:flex-1"><Input id="otp-code" name="code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} required dir="ltr" className="text-center text-lg tracking-[0.3em]" /></Field>
            <SubmitButton size="lg">تأكيد الرمز</SubmitButton>
          </ActionForm>
          <div className="flex flex-wrap gap-2">
            <ActionForm action={regenerateDeliveryOtpAction}>
              <input type="hidden" name="dealId" value={deal.id} />
              <SubmitButton variant="ghost" size="sm">ابعت رمز جديد للمشتري</SubmitButton>
            </ActionForm>
          </div>
          <details className="rounded-xl border border-line p-3 text-sm">
            <summary className="cursor-pointer font-semibold">مش قادر تتحقق بالرمز؟</summary>
            <ActionForm action={reportDeliveryExceptionAction} className="mt-2 space-y-2">
              <input type="hidden" name="dealId" value={deal.id} />
              <Field label="إيه اللي منع التحقق؟" htmlFor="ex-desc" required><Textarea id="ex-desc" name="description" rows={2} required minLength={3} /></Field>
              <SubmitButton variant="outline" size="sm">اطلب مراجعة العمليات</SubmitButton>
            </ActionForm>
          </details>
        </section>
      )}

      {isSeller && handoverOpen && !dispute && (
        <Alert tone="success" title="التسليم اتأكد برمز الاستلام.">مستنيين المشتري يأكد إن المنتج مطابق (أو تنتهي مهلته{deal.buyerResponseDueAt ? ` ${formatDate(deal.buyerResponseDueAt, true)}` : ''} بدون اعتراض). بعدها مستحقك بيتراجع ويتعتمد يدويًا من الإدارة قبل الإتاحة.</Alert>
      )}

      {/* ── Buyer: explicit final choice after a verified handover (OTP ≠ acceptance) ── */}
      {isBuyer && handoverOpen && !dispute && (
        <section id="delivery-choice" className="card space-y-3 border-emerald-200 bg-emerald-50 p-5" data-testid="delivery-choice">
          <p className="font-semibold">{usedDeal ? 'تم استلام المنتج. أموالك ما زالت محمية.' : 'تسليم المنتج ليك اتأكد برمز الاستلام.'}</p>
          <p className="text-sm">رمز الاستلام بيثبت التسليم بس، مش موافقتك على المنتج. افحص المنتج واختار قبل {deal.buyerResponseDueAt ? formatDate(deal.buyerResponseDueAt, true) : `${deal.inspectionDays} يوم`}. لو المهلة خلصت من غير ما تبلّغ عن مشكلة، البائع بيبقى مستحق للمبلغ (من غير ما يتحسب إنك أكدت)، والمبلغ مش بيتاح له غير بموافقة الإدارة.</p>
          <div className="flex flex-col gap-2 sm:flex-row">
            <ActionForm action={dealConfirmAction} className="sm:flex-1">
              <input type="hidden" name="dealId" value={deal.id} />
              <ConfirmSubmit variant="success" size="lg" className="w-full" confirm="لو أكدت إن المنتج مطابق، البائع بيبقى مستحق للمبلغ والإدارة بتراجع وتوافق على إتاحته. حقوقك القانونية محفوظة. متأكد؟">{usedDeal ? 'المنتج مطابق' : 'استلمت والمنتج مطابق'}</ConfirmSubmit>
            </ActionForm>
            {windowExpired ? (
              <span className="sm:flex-1 rounded-xl border border-line bg-white p-3 text-center text-sm font-semibold text-muted" data-testid="window-expired">انتهت مهلة الاعتراض</span>
            ) : (
              <LinkButton href={problemHref} variant="outline" size="lg" className="sm:flex-1" data-testid="problem-link"><Scale className="size-4" aria-hidden /> {usedDeal ? 'توجد مشكلة' : 'استلمت بس فيه مشكلة'}</LinkButton>
            )}
          </div>
          <details className="rounded-xl border border-line bg-white p-3 text-sm">
            <summary className="cursor-pointer font-semibold">لم أستلم المنتج فعليًا</summary>
            <ActionForm action={reportNotReceivedAction} className="mt-2 space-y-2">
              <input type="hidden" name="dealId" value={deal.id} />
              <p className="text-xs text-muted">أي صرف هيتوقف، والصفقة هتتحول لمراجعة فريق العمليات (تعارض في التسليم).</p>
              <Field label="احكي اللي حصل" htmlFor="conflict-desc" required><Textarea id="conflict-desc" name="description" rows={2} required minLength={3} /></Field>
              <SubmitButton variant="outline" size="sm">ابعت البلاغ</SubmitButton>
            </ActionForm>
          </details>
        </section>
      )}
      {['ACTIVE', 'DELIVERY_HANDOVER_VERIFIED', 'BUYER_CONFIRMATION_PENDING'].includes(deal.status) && !dispute && isSeller && (
        <LinkButton href={`/account/disputes/new?deal=${deal.id}`} variant="ghost" size="sm"><Scale className="size-4" aria-hidden /> بلّغ عن مشكلة</LinkButton>
      )}
      {otpEvents.length > 0 && (
        <details className="card p-4 text-sm" data-testid="handover-history">
          <summary className="cursor-pointer font-semibold">سجل رموز الاستلام ({otpEvents.length})</summary>
          <ul className="mt-2 space-y-1 text-xs">
            {otpEvents.map((o) => (
              <li key={o.id}>
                صدر {formatDate(o.createdAt, true)} · المحاولات {o.attempts}/{o.maxAttempts} ·{' '}
                {o.usedAt ? `اتستخدم ${formatDate(o.usedAt, true)}` : o.invalidatedAt ? `غير صالح (${OTP_REASON[o.invalidReason ?? ''] ?? o.invalidReason})` : `صالح لحد ${formatDate(o.expiresAt, true)}`}
              </li>
            ))}
          </ul>
        </details>
      )}
      {dispute && <LinkButton href={`/account/disputes/${dispute.id}`} variant="secondary">متابعة النزاع #{dispute.number}</LinkButton>}
      {(deal.status === 'BUYER_CONFIRMED_RECEIPT' || deal.status === 'ENTITLED_AWAITING_RELEASE') && (
        <Alert tone="info" title="مستحق وفي انتظار موافقة الإدارة">{deal.status === 'BUYER_CONFIRMED_RECEIPT' ? 'المشتري أكد الاستلام.' : 'انتهت مهلة المشتري بدون اعتراض.'} المبلغ لسه عند اضمن لحد ما الإدارة توافق على الإتاحة. {isBuyer ? 'لو ظهرت مشكلة قبل الإتاحة تقدر تبلّغ.' : ''}</Alert>
      )}
      {(deal.status === 'BUYER_CONFIRMED_RECEIPT' || deal.status === 'ENTITLED_AWAITING_RELEASE') && isBuyer && !dispute && (
        <LinkButton href={problemHref} variant="ghost" size="sm"><Scale className="size-4" aria-hidden /> ظهرت مشكلة؟ بلّغ قبل الإتاحة</LinkButton>
      )}
      {deal.status === 'REFUND_PENDING' && <Alert tone="warning" title="استرداد قيد الاعتماد">قرار النزاع استرداد كامل للمشتري، والإدارة بتراجع وتعتمد الاسترداد قبل التحويل.</Alert>}
      {deal.status === 'COMPLETED' && <Alert tone="success" title="الصفقة خلصت">{isSeller ? `الإدارة أتاحت مستحقك ${formatEGP(g.payout?.amount ?? deal.sellerReceives)} في «رصيد الصفقات المحمية». ${g.payout?.status === 'PAID' ? 'الحالة: تم التحويل.' : 'الحالة: مستحق — لم يُحوَّل بعد. اطلب سحبه من «مستحقاتي من البيع» على «بيانات استلام الأموال» المتحقق منها.'}` : 'شكرًا إنك استخدمت اضمن.'}</Alert>}

      {versions.length > 0 && (
        <details className="card p-4" data-testid="terms-history">
          <summary className="cursor-pointer text-sm font-semibold">سجل نسخ الشروط ({versions.length})</summary>
          <ol className="mt-3 space-y-2 text-sm">
            {versions.map((v) => {
              const t = v.terms as Terms;
              return (
                <li key={v.id} className="rounded-xl border border-line p-2">
                  <span className="font-semibold">نسخة {v.version}</span> · {v.proposedBy === 'SELLER' ? 'عرض البائع' : 'طلب تعديل من المشتري'} · {VERSION_STATUS[v.status] ?? v.status} · {formatDate(v.createdAt, true)}
                  <div className="text-xs text-muted">الإجمالي {formatEGP(t.price.buyerPays)} · <ReturnPolicyView policy={t.returnPolicy} compact /></div>
                  {v.message && <p className="text-xs">{v.message}</p>}
                </li>
              );
            })}
          </ol>
        </details>
      )}

      {isBuyer && BUYER_CANCELLABLE.includes(deal.status) && (
        <form action={async (fd) => { 'use server'; await cancelDealAction({}, fd); }} className="flex items-end gap-2">
          <input type="hidden" name="dealId" value={deal.id} />
          <input type="hidden" name="reason" value="ألغى المشتري الصفقة قبل الدفع" />
          <ConfirmSubmit confirm="تلغي الصفقة؟" variant="outline" size="sm">ألغِ الصفقة</ConfirmSubmit>
        </form>
      )}
      {NEGOTIATION.includes(deal.status) && <p className="text-xs text-muted">مفيش أي دفع قبل ما الطرفين يوافقوا على نفس نسخة الشروط.</p>}
      <p className="text-xs text-muted"><Link href="/legal/protected-deal-terms" className="underline">شروط الصفقات المحمية</Link></p>
    </div>
  );
}

const OTP_REASON: Record<string, string> = { REGENERATED: 'اتغيّر برمز جديد', EXPIRED: 'صلاحيته خلصت', LOCKED: 'المحاولات خلصت', CLOSED: 'اتقفل للمراجعة' };
const VERSION_STATUS: Record<string, string> = { PROPOSED: 'مستنية الرد', ACCEPTED: 'متفق عليها', REJECTED: 'اترفضت', SUPERSEDED: 'اتغيّرت' };

function TermsTable({ t }: { t: Terms }) {
  return (
    <DefinitionList items={[
      { label: 'السعر', value: formatEGP(t.price.goodsTotal) },
      { label: 'مصاريف الشحن', value: t.price.shippingFee ? formatEGP(t.price.shippingFee) : 'مجاني / مشمول' },
      { label: 'طريقة الشحن', value: t.delivery.method ?? '—' },
      { label: 'مدة التجهيز', value: `${t.delivery.processingDays} يوم` },
      {
        label: 'موعد التسليم المتوقع',
        value: t.delivery.expectedMaxDays != null ? `خلال ${t.delivery.expectedMinDays}–${t.delivery.expectedMaxDays} يوم بعد التجهيز` : t.delivery.deadline ? `قبل ${formatDate(new Date(t.delivery.deadline))}` : '—',
      },
      { label: 'حالة المنتج', value: <span>{t.product.condition === 'NEW' ? 'جديد' : 'مستعمل'}{t.disclosure.defects ? ` · العيوب: ${t.disclosure.defects}` : ''}{t.disclosure.accessories ? ` · الملحقات: ${t.disclosure.accessories}` : ''}{t.disclosure.warranty ? ` · الضمان: ${t.disclosure.warranty}` : ''}</span> },
      { label: 'سياسة الإرجاع', value: <ReturnPolicyView policy={t.returnPolicy} mandatoryNotice={t.mandatoryRightsNotice} /> },
      { label: 'الشروط الخاصة', value: t.customTerms ?? 'مفيش' },
      { label: 'قيمة الصفقة', value: formatEGP(t.price.goodsTotal) },
      ...(t.price.buyerFee !== undefined
        ? [
            { label: 'رسوم خدمة الضمان من اضمن (على المشتري)', value: formatEGP(t.price.buyerFee) },
            { label: 'الإجمالي المطلوب من المشتري', value: <strong>{formatEGP(t.price.buyerPays)}</strong> },
            { label: 'رسوم خدمة الضمان على البائع', value: `−${formatEGP(t.price.sellerFee ?? 0)}` },
            { label: 'صافي استحقاق البائع (قيمة + شحن − رسوم)', value: formatEGP(t.price.sellerReceives) },
          ]
        : [
            { label: `رسوم الخدمة (${t.price.feePayer === 'BUYER' ? 'على المشتري' : 'على البائع'})`, value: formatEGP(t.price.feeAmount) },
            { label: 'الإجمالي المطلوب من المشتري', value: <strong>{formatEGP(t.price.buyerPays)}</strong> },
            { label: 'صافي البائع', value: formatEGP(t.price.sellerReceives) },
          ]),
    ]} />
  );
}

function OfferFields({ condition, defaults, request, documented }: { condition: string | null; defaults?: Terms; request: { unitPrice: number | null; deliveryMethod: string | null; deadline: Date | null }; documented?: boolean }) {
  // A documented used item carries its defects in the Product Passport; this free text is then an optional note.
  const needDefects = condition === 'USED' && !documented;
  return (
    <fieldset className="space-y-3 rounded-xl border border-line p-4">
      <legend className="px-1 text-sm font-bold">تفاصيل العرض</legend>
      <p className="text-xs text-muted">
        المشتري طلب: السعر {request.unitPrice != null ? formatEGP(request.unitPrice) : '—'} للوحدة · {request.deliveryMethod ?? '—'}
        {request.deadline ? ` · يفضّل يستلم قبل ${formatDate(request.deadline)}` : ''}. انت اللي بتحدد السعر النهائي وطريقة ومدة التوصيل.
      </p>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="السعر النهائي للوحدة (ج.م)" htmlFor="unitPrice" required><Input id="unitPrice" name="unitPrice" inputMode="decimal" dir="ltr" required defaultValue={toInputAmount(defaults?.price.unitPrice ?? request.unitPrice)} /></Field>
        <Field label="مصاريف الشحن (ج.م)" htmlFor="shippingFee" hint="اكتب 0 لو الشحن مجاني أو التسليم إيد بإيد"><Input id="shippingFee" name="shippingFee" inputMode="decimal" dir="ltr" defaultValue={defaults ? toInputAmount(defaults.price.shippingFee) : '0'} /></Field>
      </div>
      <Field label="طريقة الشحن / التسليم" htmlFor="deliveryMethod" required><Input id="deliveryMethod" name="deliveryMethod" required minLength={3} defaultValue={defaults?.delivery.method ?? request.deliveryMethod ?? ''} placeholder="شحن مع شركة… / تسليم إيد بإيد في…" /></Field>
      <div className="grid grid-cols-3 gap-3">
        <Field label="مدة التجهيز (أيام)" htmlFor="processingDays" required><Input id="processingDays" name="processingDays" type="number" min={0} max={30} defaultValue={defaults?.delivery.processingDays ?? 1} required /></Field>
        <Field label="التوصيل من (يوم)" htmlFor="deliveryMinDays" required><Input id="deliveryMinDays" name="deliveryMinDays" type="number" min={0} max={60} defaultValue={defaults?.delivery.expectedMinDays ?? 1} required /></Field>
        <Field label="إلى (يوم)" htmlFor="deliveryMaxDays" required><Input id="deliveryMaxDays" name="deliveryMaxDays" type="number" min={0} max={90} defaultValue={defaults?.delivery.expectedMaxDays ?? 3} required /></Field>
      </div>
      <Field label={documented ? 'ملاحظة إضافية عن العيوب (العيوب موثّقة في جواز المنتج)' : needDefects ? 'العيوب المعروفة (مطلوب للمستعمل)' : 'العيوب المعروفة'} htmlFor="defects" required={needDefects}><Textarea id="defects" name="defects" rows={2} defaultValue={defaults?.disclosure.defects ?? ''} required={needDefects} placeholder={documented ? 'اختياري' : 'اكتب "لا يوجد" لو مفيش'} /></Field>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="الملحقات المرفقة" htmlFor="accessories"><Input id="accessories" name="accessories" defaultValue={defaults?.disclosure.accessories ?? ''} /></Field>
        <Field label="الضمان" htmlFor="warranty"><Input id="warranty" name="warranty" defaultValue={defaults?.disclosure.warranty ?? ''} placeholder="بدون / ضمان وكيل حتى…" /></Field>
      </div>
    </fieldset>
  );
}

function PayoutFields({ holder }: { holder: string }) {
  return (
    <fieldset className="space-y-3 rounded-xl border border-line p-4">
      <legend className="px-1 text-sm font-bold">وسيلة الاستلام (بتتسجل مع العرض)</legend>
      <p className="text-xs text-muted">للمرجع في العرض بس، ومش بتُستخدم للصرف. مستحقات الصفقة بتتحوّل لما تطلب سحب من «مستحقاتي من البيع» على «بيانات استلام الأموال» المتحقق منها والإدارة تعتمده.</p>
      <Field label="الوسيلة" htmlFor="payoutType"><Select id="payoutType" name="payoutType" defaultValue="INSTAPAY"><option value="INSTAPAY">إنستاباي</option><option value="MOBILE_WALLET">محفظة موبايل</option><option value="BANK_ACCOUNT">حساب بنكي</option></Select></Field>
      <Field label="اسم صاحب الحساب" htmlFor="holderName" required><Input id="holderName" name="holderName" defaultValue={holder} required /></Field>
      <Field label="عنوان إنستاباي (لإنستاباي)" htmlFor="instapayAddress"><Input id="instapayAddress" name="instapayAddress" dir="ltr" /></Field>
      <div className="grid gap-2 sm:grid-cols-2">
        <Field label="مزود المحفظة" htmlFor="walletProvider"><Input id="walletProvider" name="walletProvider" placeholder="فودافون كاش" /></Field>
        <Field label="رقم المحفظة" htmlFor="walletNumber"><Input id="walletNumber" name="walletNumber" dir="ltr" /></Field>
      </div>
      <div className="grid gap-2 sm:grid-cols-3">
        <Field label="البنك" htmlFor="bankName"><Input id="bankName" name="bankName" /></Field>
        <Field label="رقم الحساب" htmlFor="accountNumber"><Input id="accountNumber" name="accountNumber" dir="ltr" /></Field>
        <Field label="IBAN" htmlFor="iban"><Input id="iban" name="iban" dir="ltr" /></Field>
      </div>
    </fieldset>
  );
}

function LocationCard({ title, loc, gov }: { title: string; loc: StoredLocation; gov: string }) {
  const line = [gov, loc.city, loc.street, loc.building && `عمارة ${loc.building}`, loc.floor && `دور ${loc.floor}`, loc.apartment && `شقة ${loc.apartment}`].filter(Boolean).join('، ');
  return (
    <div className="space-y-1 text-sm">
      <p className="font-semibold">{title}</p>
      <p>{line}</p>
      {loc.landmark && <p className="text-muted">علامة مميزة: {loc.landmark}</p>}
      {loc.notes && <p className="text-muted">{loc.notes}</p>}
      {loc.gps && <p className="text-xs text-muted ltr" data-testid="gps-coords">GPS {loc.gps.lat}, {loc.gps.lng}{loc.gps.accuracy ? ` (±${loc.gps.accuracy}m)` : ''}</p>}
    </div>
  );
}
