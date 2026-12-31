'use server';

import { decideReport, startReview as startSafetyReview } from '@/server/modules/safety/service';
import { redirect } from 'next/navigation';
import { revalidatePath, revalidateTag } from 'next/cache';
import { CATEGORY_NAV_TAG } from '@/server/web/context';
import { and, eq } from 'drizzle-orm';
import { audit } from '@/server/audit/audit';
import { addRiskFlag, resolveRiskFlag } from '@/server/modules/risk/service';
import { requirePermission, requireStepUp } from '@/server/core/actor';
import { parseEgp, parsePercentToBps } from '@/server/core/money';
import { validation } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { users, notificationTemplates } from '@/server/db/schema';
import { addPolicyRule, saveAttribute, saveBrand, saveCategory, setCategoryAttribute, togglePolicyRule } from '@/server/modules/catalog/taxonomy';
import { moderateProduct, moderateRevision, type ModerationDecision } from '@/server/modules/catalog/products';
import {
  cancelSellerOrder,
  decideCancellationRequest,
  recordDeliveryEvent,
  recordShipmentException,
  releaseSellerOrder,
  resolveShipmentException,
  reviewDeliveryException,
  setFinancialHold,
} from '@/server/modules/commerce/fulfilment';
import type { CancellationReasonCode, ShipmentExceptionCode } from '@/domain/machines';
import { createRule, setRuleEnabled } from '@/server/modules/finance/commissions';
import { approveWithdrawal, createAdjustment, decideAdjustment, markDealPayoutPaid, markRefundPaid, markWithdrawalFailedBeforeTransfer, markWithdrawalPaid, markWithdrawalProcessing, markWithdrawalTransferUncertain, recordWithdrawalReturned, revealPayoutDetails, rejectWithdrawal, reviewWithdrawal, runScheduledSettlement } from '@/server/modules/finance/withdrawals';
import { confirmPayment, rejectPayment, saveDestination, startReview, updatePaymentMethod } from '@/server/modules/payments/service';
import { addDisputeMessage, assignDispute, closeDispute, resolveDispute, setDisputeStatus } from '@/server/modules/postpurchase/disputes';
import { acceptReturnRefund, approveReturn, rejectReturn } from '@/server/modules/postpurchase/returns';
import { moderateReview } from '@/server/modules/reviews/service';
import { decideSeller, revealNationalId, verifyPayoutMethod, type SellerDecision } from '@/server/modules/sellers/service';
import { replyToTicket, updateTicket } from '@/server/modules/support/service';
import { deleteBlock, publishLegal, saveBlock, saveLegalDraft, savePage, type BlockType, type LegalCode } from '@/server/modules/cms/service';
import { SETTINGS_SCHEMA, updateSetting, type SettingKey } from '@/server/modules/settings';
import { createStaffUser, decidePrivilegedRoleRequest, requestPrivilegedRole, setRolePermissions, setStaffRole, setStaffStatus } from '@/server/rbac/staff';
import { bool, fileOf, int, runAction, str, type ActionState } from '@/server/web/action';
import { requireAdmin } from '@/server/web/session';

/** Runs an admin action; if a fresh 2FA step-up is required, sends the admin to re-authenticate. */
async function adminRun(fd: FormData, fn: (actor: Awaited<ReturnType<typeof requireAdmin>>) => Promise<ActionState | void>, revalidate?: string[]) {
  const actor = await requireAdmin();
  const res = await runAction(() => fn(actor));
  for (const p of (revalidate ?? []).filter(Boolean)) revalidatePath(p);
  const back = str(fd, 'back');
  if (res.code === 'STEP_UP_REQUIRED') redirect(`/admin/step-up?next=${encodeURIComponent(back || '/admin')}`);
  return res;
}
const done = (message = 'تم التنفيذ') => ({ message });
const money = (v: string) => {
  try {
    return parseEgp(v);
  } catch {
    throw validation('المبلغ غير صحيح');
  }
};

/* Sellers */
export async function sellerDecisionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await decideSeller(a, str(fd, 'sellerId'), str(fd, 'decision') as SellerDecision, str(fd, 'reason')); return done('تم تسجيل القرار'); }, ['/admin/seller-verification', `/admin/sellers/${str(fd, 'sellerId')}`]);
}
export async function revealNationalIdAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => ({ message: 'تم الكشف (مسجل في سجل التدقيق)', data: { nationalId: await revealNationalId(a, str(fd, 'sellerId')) } }));
}
export async function verifyPayoutAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await verifyPayoutMethod(a, str(fd, 'payoutMethodId'), str(fd, 'decision') === 'approve', str(fd, 'reason')); return done(); }, [`/admin/sellers/${str(fd, 'sellerId')}`]);
}
export async function riskFlagAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    // Authorization, conflict of interest, step-up and the atomic audit live in the risk service (S-H1).
    if (str(fd, 'op') === 'resolve') {
      await resolveRiskFlag(a, str(fd, 'flagId'), str(fd, 'reason'));
      return done('تم إغلاق المؤشر');
    }
    await addRiskFlag(a, { entityType: str(fd, 'entityType'), entityId: str(fd, 'entityId'), code: str(fd, 'code') || undefined, severity: (str(fd, 'severity') || undefined) as 'MEDIUM' | undefined, note: str(fd, 'note') });
    return done();
  }, [str(fd, 'back')]);
}

/* Catalog */
export async function categoryAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    await saveCategory(a, str(fd, 'id') || null, {
      parentId: str(fd, 'parentId') || null, nameAr: str(fd, 'nameAr'), nameEn: str(fd, 'nameEn'), slug: str(fd, 'slug'), descriptionAr: str(fd, 'descriptionAr'), icon: str(fd, 'icon'),
      isActive: bool(fd, 'isActive'), sortOrder: int(fd, 'sortOrder') ?? 0, seoTitle: str(fd, 'seoTitle'), seoDescription: str(fd, 'seoDescription'), isRestricted: bool(fd, 'isRestricted'), isProhibited: bool(fd, 'isProhibited'),
    }, await fileOf(fd, 'image'));
    revalidateTag(CATEGORY_NAV_TAG, { expire: 0 }); // header/menus show the change on the next request
    return done('تم حفظ التصنيف');
  }, ['/admin/categories']);
}
export async function categoryAttributeAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    await setCategoryAttribute(a, str(fd, 'categoryId'), str(fd, 'attributeId'), str(fd, 'op') === 'remove' ? null : { isRequired: bool(fd, 'isRequired'), isFilterable: bool(fd, 'isFilterable'), isVariantAxis: bool(fd, 'isVariantAxis'), sortOrder: int(fd, 'sortOrder') ?? 0 });
    return done();
  }, ['/admin/categories']);
}
export async function brandAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await saveBrand(a, str(fd, 'id') || null, { name: str(fd, 'name'), nameAr: str(fd, 'nameAr'), slug: str(fd, 'slug'), isActive: bool(fd, 'isActive'), seoTitle: str(fd, 'seoTitle'), seoDescription: str(fd, 'seoDescription') }, await fileOf(fd, 'logo')); return done('تم الحفظ'); }, ['/admin/brands']);
}
export async function attributeAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const options = str(fd, 'options').split('\n').map((l) => l.trim()).filter(Boolean).map((l) => {
      const [value, labelAr] = l.split('|').map((x) => x.trim());
      return { value, labelAr: labelAr || value };
    });
    await saveAttribute(a, str(fd, 'id') || null, { code: str(fd, 'code'), nameAr: str(fd, 'nameAr'), nameEn: str(fd, 'nameEn'), type: str(fd, 'type') as 'TEXT', unit: str(fd, 'unit'), options });
    return done('تم الحفظ');
  }, ['/admin/attributes']);
}
export async function policyRuleAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    if (str(fd, 'op') === 'toggle') await togglePolicyRule(a, str(fd, 'id'), bool(fd, 'isActive'), str(fd, 'reason'));
    else await addPolicyRule(a, { kind: str(fd, 'kind') as 'BLOCK_KEYWORD', pattern: str(fd, 'pattern'), reasonCode: str(fd, 'reasonCode'), description: str(fd, 'description') });
    return done();
  }, ['/admin/policy']);
}
export async function moderateProductAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await moderateProduct(a, str(fd, 'productId'), str(fd, 'decision') as ModerationDecision, str(fd, 'reason'), str(fd, 'reasonCode') || null); return done('تم تسجيل القرار'); }, ['/admin/moderation', `/admin/products/${str(fd, 'productId')}`]);
}
export async function moderateRevisionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await moderateRevision(a, str(fd, 'revisionId'), str(fd, 'decision') === 'approve', str(fd, 'reason')); return done('تم تسجيل القرار'); }, ['/admin/moderation']);
}

/* Payments */
export async function paymentDecisionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    if (op === 'review') await startReview(a, str(fd, 'paymentId'));
    else if (op === 'confirm') {
      const expected = str(fd, 'expectedAmount');
      const r = await confirmPayment(a, str(fd, 'paymentId'), str(fd, 'submissionId'), str(fd, 'note'), expected ? Number(expected) : undefined);
      return done(r.alreadyConfirmed ? 'تم تأكيد هذا الدفع مسبقاً (لم يتم تكرار أي قيد)' : 'تم تأكيد الدفع وإبلاغ العميل والبائعين');
    } else await rejectPayment(a, str(fd, 'paymentId'), str(fd, 'submissionId'), str(fd, 'reason'), op === 'newproof');
    return done();
  }, ['/admin/payments', `/admin/payments/${str(fd, 'paymentId')}`]);
}
export async function destinationAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const details: Record<string, string> = {};
    for (const k of ['bankName', 'accountName', 'accountNumber', 'iban', 'instapayAddress', 'walletNumber']) if (str(fd, k)) details[k] = str(fd, k);
    await saveDestination(a, str(fd, 'id') || null, { methodCode: str(fd, 'methodCode') as 'INSTAPAY', label: str(fd, 'label'), details, instructionsAr: str(fd, 'instructionsAr'), isEnabled: bool(fd, 'isEnabled'), isTest: bool(fd, 'isTest'), sortOrder: int(fd, 'sortOrder') ?? 0 }, str(fd, 'reason'));
    return done('تم الحفظ');
  }, ['/admin/payment-settings']);
}
export async function paymentMethodAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await updatePaymentMethod(a, str(fd, 'code') as 'INSTAPAY', { isEnabled: bool(fd, 'isEnabled'), instructionsAr: str(fd, 'instructionsAr'), sortOrder: int(fd, 'sortOrder') ?? 0 }, str(fd, 'reason')); return done('تم الحفظ'); }, ['/admin/payment-settings']);
}

/* Orders, returns, disputes */
export async function adminOrderAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const so = str(fd, 'sellerOrderId');
    if (op === 'cancel') await cancelSellerOrder(a, so, str(fd, 'reason'), (str(fd, 'code') || 'ADMIN_OPERATIONAL') as CancellationReasonCode);
    else if (op === 'hold') await setFinancialHold(a, so, true, str(fd, 'reason'));
    else if (op === 'release') await setFinancialHold(a, so, false, str(fd, 'reason'));
    else if (op === 'releaseFunds') await releaseSellerOrder(a, so, { expectedSellerAmount: Number(str(fd, 'expectedAmount')), reason: str(fd, 'reason') });
    else if (op === 'deliveryEvent') await recordDeliveryEvent(a, so, { reference: str(fd, 'reference') || str(fd, 'reason') });
    else if (op === 'establishDelivery') await reviewDeliveryException(a, so, 'ESTABLISH', str(fd, 'reason'));
    else if (op === 'shipmentException') await recordShipmentException(a, so, str(fd, 'code') as ShipmentExceptionCode, str(fd, 'reason'));
    else if (op === 'reship') await resolveShipmentException(a, so, 'RESHIP', str(fd, 'reason'));
    else if (op === 'returnedToSeller') await resolveShipmentException(a, so, 'RETURNED_TO_SELLER', str(fd, 'reason'));
    else if (op === 'lost') await resolveShipmentException(a, so, 'LOST', str(fd, 'reason'));
    else if (op === 'acceptCancellation') await decideCancellationRequest(a, str(fd, 'requestId'), true, str(fd, 'reason'));
    else if (op === 'rejectCancellation') await decideCancellationRequest(a, str(fd, 'requestId'), false, str(fd, 'reason'));
    return done();
  }, [str(fd, 'back')]);
}
export async function adminReturnAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const id = str(fd, 'returnId');
    if (op === 'approve') await approveReturn(a, id, str(fd, 'note'));
    else if (op === 'reject') await rejectReturn(a, id, str(fd, 'reason'));
    else if (op === 'refund') await acceptReturnRefund(a, id, { amount: str(fd, 'amount') ? money(str(fd, 'amount')) : undefined, includeShipping: bool(fd, 'includeShipping'), restock: bool(fd, 'restock'), note: str(fd, 'note') });
    return done();
  }, ['/admin/returns']);
}
export async function disputeAdminAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const id = str(fd, 'disputeId');
    if (op === 'message') await addDisputeMessage(a, id, str(fd, 'body'), bool(fd, 'internal'), await fileOf(fd, 'attachment'));
    else if (op === 'status') await setDisputeStatus(a, id, str(fd, 'status') as 'UNDER_REVIEW', str(fd, 'note'));
    else if (op === 'assign') await assignDispute(a, id, a.userId!);
    else if (op === 'resolve') await resolveDispute(a, id, { decision: str(fd, 'decision') as 'FULL_REFUND', amount: str(fd, 'amount'), reasonCode: str(fd, 'reasonCode'), note: str(fd, 'note') });
    else if (op === 'close') await closeDispute(a, id);
    return done();
  }, [`/admin/disputes/${str(fd, 'disputeId')}`]);
}
export async function reviewModerationAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await moderateReview(a, str(fd, 'type') as 'PRODUCT', str(fd, 'reviewId'), str(fd, 'status') as 'HIDDEN', str(fd, 'reason')); return done(); }, ['/admin/reviews']);
}
export async function ticketAdminAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const id = str(fd, 'ticketId');
    if (str(fd, 'op') === 'reply') await replyToTicket(a, id, str(fd, 'body'), { internal: bool(fd, 'internal'), attachment: await fileOf(fd, 'attachment') });
    else await updateTicket(a, id, { status: (str(fd, 'status') || undefined) as 'RESOLVED' | undefined, priority: (str(fd, 'priority') || undefined) as 'HIGH' | undefined, assigneeId: str(fd, 'assign') === 'me' ? a.userId : undefined });
    return done();
  }, [`/admin/support/${str(fd, 'ticketId')}`]);
}

/* Finance */
export async function commissionRuleAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    if (str(fd, 'op') === 'toggle') {
      await setRuleEnabled(a, str(fd, 'ruleId'), bool(fd, 'isEnabled'), str(fd, 'reason'));
      return done();
    }
    const tiers = str(fd, 'tiers').split('\n').map((l) => l.trim()).filter(Boolean).map((l) => {
      const [upTo, pct] = l.split(':').map((x) => x.trim());
      return { upTo: upTo === '*' || upTo === '' ? null : money(upTo), bps: parsePercentToBps(pct) };
    });
    await createRule(a, {
      categoryId: str(fd, 'categoryId') || null,
      label: str(fd, 'label'),
      percentBps: parsePercentToBps(str(fd, 'percent')),
      minFee: str(fd, 'minFee') ? money(str(fd, 'minFee')) : null,
      tiers: tiers.length ? tiers : null,
      effectiveFrom: str(fd, 'effectiveFrom') ? new Date(str(fd, 'effectiveFrom')) : new Date(),
      notes: str(fd, 'notes'),
    });
    return done('تمت إضافة نسخة جديدة من قاعدة العمولة (الطلبات السابقة لا تتأثر)');
  }, ['/admin/commissions']);
}
export async function withdrawalAdminAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const id = str(fd, 'withdrawalId');
    if (op === 'review') await reviewWithdrawal(a, id);
    else if (op === 'approve') await approveWithdrawal(a, id, str(fd, 'note'));
    else if (op === 'processing') await markWithdrawalProcessing(a, id);
    else if (op === 'paid') {
      const raw = str(fd, 'actualTransferCost');
      let actual: number | null = null;
      if (raw) {
        try {
          actual = parseEgp(raw);
        } catch {
          throw validation('رسوم التحويل الفعلية غير صحيحة');
        }
      }
      await markWithdrawalPaid(a, id, str(fd, 'reference'), await fileOf(fd, 'proof'), actual);
    }
    else if (op === 'reject') await rejectWithdrawal(a, id, str(fd, 'reason'));
    else if (op === 'uncertain') await markWithdrawalTransferUncertain(a, id, str(fd, 'reason'));
    else if (op === 'failed_before_transfer') await markWithdrawalFailedBeforeTransfer(a, id, { reason: str(fd, 'reason'), evidence: str(fd, 'evidence') });
    else if (op === 'returned') {
      let amount: number;
      try {
        amount = parseEgp(str(fd, 'amount'));
      } catch {
        throw validation('المبلغ المرتد غير صحيح');
      }
      await recordWithdrawalReturned(a, id, { amount, reference: str(fd, 'reference'), reason: str(fd, 'reason') });
    } else throw validation('إجراء غير معروف');
    return done();
  }, ['/admin/withdrawals', `/admin/withdrawals/${str(fd, 'withdrawalId')}`]);
}
export async function revealPayoutAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const rows = await revealPayoutDetails(a, str(fd, 'kind') === 'deal_payout' ? 'deal_payout' : 'withdrawal', str(fd, 'id'));
    return { data: { payout: rows } };
  });
}
export async function refundPaidAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    if (str(fd, 'kind') === 'deal') await markDealPayoutPaid(a, str(fd, 'id'), str(fd, 'reference'), await fileOf(fd, 'proof'));
    else await markRefundPaid(a, str(fd, 'id'), str(fd, 'reference'), await fileOf(fd, 'proof'));
    return done('تم تسجيل الصرف');
  }, ['/admin/refunds']);
}
export async function adjustmentAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    if (op === 'create') await createAdjustment(a, { sellerId: str(fd, 'sellerId'), amount: str(fd, 'amount'), reasonCode: str(fd, 'reasonCode'), reason: str(fd, 'reason') });
    else await decideAdjustment(a, str(fd, 'adjustmentId'), op === 'approve', str(fd, 'reason'));
    return done();
  }, ['/admin/ledger']);
}
export async function runSettlementAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    requirePermission(a, 'settlements.manage');
    requireStepUp(a);
    const r = await runScheduledSettlement(new Date());
    // The batch itself is recorded as SYSTEM; who triggered it manually is recorded here (F-14).
    await audit(db, a, { action: 'settlement.manual_run', entityType: 'settlement', entityId: new Date().toISOString().slice(0, 10), newValues: r as unknown as Record<string, unknown> });
    return done('created' in r && r.created ? `تم إنشاء ${r.created} طلب سحب ضمن التسوية` : `لم يتم إنشاء طلبات (${'skipped' in r ? r.skipped : 'لا يوجد بائعون مؤهلون'})`);
  }, ['/admin/withdrawals']);
}

/* CMS & legal */
export async function cmsBlockAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    if (str(fd, 'op') === 'disable') {
      await deleteBlock(a, str(fd, 'id'));
      return done();
    }
    let data: unknown;
    try {
      data = JSON.parse(str(fd, 'data') || '{}');
    } catch {
      throw validation('بيانات JSON غير صالحة');
    }
    await saveBlock(a, str(fd, 'id') || null, { placement: str(fd, 'placement') || 'HOME', type: str(fd, 'type') as BlockType, title: str(fd, 'title'), data, isActive: bool(fd, 'isActive'), sortOrder: int(fd, 'sortOrder') ?? 0 }, await fileOf(fd, 'image'));
    return done('تم الحفظ');
  }, ['/admin/cms', '/']);
}
export async function cmsPageAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await savePage(a, str(fd, 'id') || null, { slug: str(fd, 'slug'), title: str(fd, 'title'), body: str(fd, 'body'), isPublished: bool(fd, 'isPublished') }); return done('تم الحفظ'); }, ['/admin/cms']);
}
export async function legalAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const code = str(fd, 'code') as LegalCode;
    if (str(fd, 'op') === 'publish') await publishLegal(a, code, str(fd, 'version'), bool(fd, 'approvedByCounsel'), str(fd, 'reason'));
    else await saveLegalDraft(a, code, str(fd, 'version'), str(fd, 'title'), str(fd, 'body'));
    return done('تم الحفظ');
  }, ['/admin/legal']);
}
export async function templateAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    requirePermission(a, 'notifications.manage');
    const values = { event: str(fd, 'event'), channel: str(fd, 'channel'), subject: str(fd, 'subject') || null, body: str(fd, 'body'), isEnabled: bool(fd, 'isEnabled'), updatedBy: a.userId };
    if (values.body.length < 3) throw validation('نص القالب مطلوب');
    await db.insert(notificationTemplates).values(values).onConflictDoUpdate({ target: [notificationTemplates.event, notificationTemplates.channel], set: values });
    await audit(db, a, { action: 'notifications.template_saved', entityType: 'notification_template', entityId: `${values.event}:${values.channel}` });
    return done('تم الحفظ');
  }, ['/admin/notifications']);
}

/* Settings & roles */
export async function settingAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const key = str(fd, 'key') as SettingKey;
    if (!(key in SETTINGS_SCHEMA)) throw validation('إعداد غير معروف');
    const raw = str(fd, 'value');
    let value: unknown = raw;
    if (raw === 'true' || raw === 'false') value = raw === 'true';
    else if (/^-?\d+$/.test(raw)) value = Number(raw);
    else if (raw === 'null') value = null;
    else if (raw.startsWith('[') || raw.startsWith('{')) {
      try {
        value = JSON.parse(raw);
      } catch {
        throw validation('قيمة غير صالحة');
      }
    }
    await updateSetting(a, key, value, str(fd, 'reason'));
    return done('تم الحفظ');
  }, ['/admin/settings']);
}
export async function rolePermissionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    await setRolePermissions(a, { role: str(fd, 'role'), permissions: fd.getAll('perm').map(String), reason: str(fd, 'reason'), confirmPrivileged: bool(fd, 'confirmPrivileged') });
    return done('تم تحديث الصلاحيات');
  }, ['/admin/roles']);
}
export async function staffUserAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const privileged = { reason: str(fd, 'reason') || null, confirmPrivileged: bool(fd, 'confirmPrivileged') };
    // SEC-04 M1: a privileged grant carries the id of the request a DIFFERENT super admin approved.
    const approvalRequestId = str(fd, 'approvalRequestId') || null;
    if (op === 'create') await createStaffUser(a, { email: str(fd, 'email'), phone: str(fd, 'phone'), fullName: str(fd, 'fullName'), role: str(fd, 'role'), ...privileged });
    else if (op === 'grant' || op === 'revoke') await setStaffRole(a, op, { userId: str(fd, 'userId'), role: str(fd, 'role'), approvalRequestId, ...privileged });
    else if (op === 'request-privileged') await requestPrivilegedRole(a, { userId: str(fd, 'userId'), role: str(fd, 'role'), reason: str(fd, 'reason') });
    else if (op === 'decide-privileged') await decidePrivilegedRoleRequest(a, { requestId: str(fd, 'requestId'), approve: str(fd, 'decision') === 'approve', reason: str(fd, 'reason') || null });
    else if (op === 'disable') await setStaffStatus(a, { userId: str(fd, 'userId'), status: str(fd, 'status') === 'ACTIVE' ? 'ACTIVE' : 'DISABLED', ...privileged });
    else throw validation('إجراء غير معروف');
    return done();
  }, ['/admin/roles']);
}
export async function customerStatusAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    requirePermission(a, 'customers.manage');
    const uid = str(fd, 'userId');
    const status = str(fd, 'status') === 'ACTIVE' ? 'ACTIVE' : 'DISABLED';
    const reason = str(fd, 'reason');
    if (reason.length < 3) throw validation('اذكر السبب');
    await db.update(users).set({ status }).where(and(eq(users.id, uid), eq(users.isStaff, false)));
    await audit(db, a, { action: 'customer.status_changed', entityType: 'user', entityId: uid, newValues: { status }, reason });
    return done();
  }, [`/admin/customers/${str(fd, 'userId')}`]);
}

/** Operations hold on an external deal (deals.manage + step-up, audited). */
export async function dealHoldAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { setDealFinancialHold } = await import('@/server/modules/deals/service');
    const hold = str(fd, 'hold') === '1';
    await setDealFinancialHold(a, str(fd, 'dealId'), hold, str(fd, 'reason'));
    return done(hold ? 'تم إيقاف الصرف للصفقة لحين المراجعة' : 'تم رفع الإيقاف عن الصفقة');
  }, ['/admin/deals', `/admin/deals/${str(fd, 'dealId')}`]);
}

/* ═════════════ Production hardening: approvals, releases, refunds, controls ═════════════ */

/** Refund workflow: approve (reversal journal) / reject / record payout / failed / uncertain / resolve attempt / destination exception. */
export async function refundDecisionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const op = str(fd, 'op');
    const id = str(fd, 'refundId');
    const { approveRefund, markRefundFailed, markRefundTransferUncertain, overrideRefundDestination, reapproveRefundDestination, rejectRefund, recordRefundPayout, resolveRefundTransferNotSent, revokeRefund } = await import('@/server/modules/finance/refunds');
    if (op === 'approve') await approveRefund(a, id, { expectedAmount: Number(str(fd, 'expectedAmount')), reason: str(fd, 'reason') });
    else if (op === 'reject') await rejectRefund(a, id, str(fd, 'reason'));
    else if (op === 'pay') await recordRefundPayout(a, id, str(fd, 'reference'), await fileOf(fd, 'proof'));
    else if (op === 'failed') await markRefundFailed(a, id, str(fd, 'reason'));
    else if (op === 'uncertain') await markRefundTransferUncertain(a, id, str(fd, 'reason'));
    else if (op === 'resolve_not_sent') await resolveRefundTransferNotSent(a, id, { reason: str(fd, 'reason'), evidence: str(fd, 'evidence') });
    else if (op === 'destination') await overrideRefundDestination(a, id, { method: str(fd, 'method'), details: str(fd, 'details') }, str(fd, 'reason'));
    else if (op === 'destination_reapprove') await reapproveRefundDestination(a, id, str(fd, 'reason'));
    else if (op === 'revoke') await revokeRefund(a, id, { reason: str(fd, 'reason') });
    else throw validation('إجراء غير معروف');
    return done();
  }, ['/admin/refunds', str(fd, 'back')]);
}

export async function dealReleaseAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { releaseDeal } = await import('@/server/modules/deals/service');
    await releaseDeal(a, str(fd, 'dealId'), { expectedPayout: Number(str(fd, 'expectedPayout')), reason: str(fd, 'reason') });
    return done('تمت التسوية');
  }, ['/admin/releases', `/admin/deals/${str(fd, 'dealId')}`]);
}

export async function killSwitchAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { setKillSwitch } = await import('@/server/modules/finance/controls');
    const res = await setKillSwitch(a, str(fd, 'key') as Parameters<typeof setKillSwitch>[1], str(fd, 'paused') === 'true', str(fd, 'reason'));
    if (res === 'RELEASE_REQUESTED') return done('اتسجل طلب رفع إيقاف الطوارئ. لازم شخص تاني بصلاحية الرقابة المالية يوافق عليه.');
    return done();
  }, ['/admin/finance-control']);
}

export async function closeDayAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { closeFinancialDay } = await import('@/server/modules/finance/controls');
    const row = await closeFinancialDay(a, str(fd, 'date'));
    return done(row.balanced ? 'تم إقفال اليوم — متوازن' : `تم إقفال اليوم مع ${row.issues} مخالفة (لم يتم إصلاح أي شيء تلقائيًا)`);
  }, ['/admin/finance-control']);
}

export async function reconciliationAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const rec = await import('@/server/modules/finance/reconciliation');
    const op = str(fd, 'op');
    if (op === 'import') {
      const file = await fileOf(fd, 'file');
      const csv = file ? file.data.toString('utf8') : str(fd, 'csv');
      const r = await rec.importStatement(a, str(fd, 'channel') as 'BANK_TRANSFER', csv, file?.name);
      return done(`تم استيراد ${r.inserted} حركة (${r.suggested} بمطابقة مقترحة — تحتاج تأكيد يدوي)`);
    }
    if (op === 'match') await rec.confirmMatch(a, str(fd, 'id'), { type: str(fd, 'type') as 'payment', id: str(fd, 'targetId') }, str(fd, 'note'));
    else await rec.setReconState(a, str(fd, 'id'), op === 'ignore' ? 'IGNORED_WITH_REASON' : op === 'mismatch' ? 'MISMATCH' : 'UNMATCHED', str(fd, 'note'));
    return done();
  }, ['/admin/reconciliation']);
}

/** Step 1 (Maker): ask for the closure to be executed. A DIFFERENT staff member approves it (SEC-164). */
export async function closureRequestExecutionAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { requestClosureExecution } = await import('@/server/modules/customers/closure');
    const r = await requestClosureExecution(a, str(fd, 'requestId'));
    return done(r.requested ? 'تم طلب تنفيذ الإغلاق. لازم موظف تاني يعتمده' : 'فيه طلب تنفيذ موجود بالفعل وبانتظار موظف تاني');
  }, ['/admin/closures']);
}

/** Step 2 (Checker, a different person): complete the closure. */
export async function closureAdminAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { completeAccountClosure } = await import('@/server/modules/customers/closure');
    const r = await completeAccountClosure(a, str(fd, 'requestId'));
    return done(r.closed ? 'تم إغلاق الحساب (مع الاحتفاظ بالسجلات المالية)' : 'لا يمكن الإغلاق: توجد عمليات مفتوحة');
  }, ['/admin/closures']);
}

export async function revokeApprovalAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { revokeApproval } = await import('@/server/modules/finance/approvals');
    await revokeApproval(a, str(fd, 'approvalId'), str(fd, 'reason'));
    return done();
  }, ['/admin/finance-control']);
}

/** Batch 2: on-demand read-only ledger health snapshot (never changes a journal). */
export async function ledgerHealthAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { requirePermission } = await import('@/server/core/actor');
    requirePermission(a, 'finance.controls');
    const { runLedgerHealthCheck } = await import('@/server/modules/finance/ledger-health');
    const { audit } = await import('@/server/audit/audit');
    const { db } = await import('@/server/db/client');
    const row = await runLedgerHealthCheck('manual');
    await audit(db, a, { action: 'ledger.health_checked', entityType: 'ledger_health_check', entityId: row.id, newValues: { status: row.status } });
    return done(`نتيجة الفحص: ${row.status}`);
  }, ['/admin/ops', '/admin/finance-control']);
}

export async function requeueDeadLetterAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { requeueDeadLetter } = await import('@/server/modules/notifications/outbox');
    await requeueDeadLetter(a, str(fd, 'id'), str(fd, 'reason'));
    return done('اترجعت للطابور');
  }, ['/admin/ops', '/admin/notifications']);
}

/* Safety: reports on listings, stores and users (safety.review; every step is audited in the service) */
export async function startSafetyReviewAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await startSafetyReview(a, str(fd, 'reportId')); return done('تم أخذ البلاغ للمراجعة'); }, ['/admin/safety']);
}
export async function decideSafetyReportAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => { await decideReport(a, str(fd, 'reportId'), str(fd, 'decision') === 'REMOVED' ? 'REMOVED' : 'REJECTED', str(fd, 'note')); return done('تم تسجيل القرار'); }, ['/admin/safety', '/admin/moderation']);
}

/* ─── PKG-PROMO-01: coupons & flash deals ─── */
function couponInputFrom(fd: FormData) {
  const type = str(fd, 'type') as 'PERCENT' | 'FIXED' | 'FREE_SHIPPING';
  return {
    code: str(fd, 'code'),
    type,
    percentBps: type === 'PERCENT' ? parsePercentToBps(str(fd, 'percent')) : null,
    fixedPiastres: type === 'FIXED' ? parseEgp(str(fd, 'fixedEgp')) : null,
    maxDiscountPiastres: str(fd, 'maxDiscountEgp') ? parseEgp(str(fd, 'maxDiscountEgp')) : null,
    minOrderPiastres: str(fd, 'minOrderEgp') ? parseEgp(str(fd, 'minOrderEgp')) : 0,
    startsAt: new Date(str(fd, 'startsAt')),
    endsAt: new Date(str(fd, 'endsAt')),
    usageLimitTotal: str(fd, 'usageLimitTotal') ? Number(str(fd, 'usageLimitTotal')) : null,
    usageLimitPerCustomer: str(fd, 'usageLimitPerCustomer') ? Number(str(fd, 'usageLimitPerCustomer')) : 1,
    firstOrderOnly: bool(fd, 'firstOrderOnly'),
    scope: str(fd, 'scope') as 'PLATFORM' | 'CATEGORIES' | 'STORE' | 'PRODUCTS',
    storeId: str(fd, 'storeId') || null,
    categoryIds: fd.getAll('categoryIds').map(String).filter(Boolean),
    productIds: str(fd, 'productIds') ? str(fd, 'productIds').split(/[\s,]+/).filter(Boolean) : [],
    condition: str(fd, 'condition') as 'NEW_ONLY' | 'NEW_AND_USED',
    budgetCapPiastres: str(fd, 'budgetEgp') ? parseEgp(str(fd, 'budgetEgp')) : null,
    allowStackWithFlash: bool(fd, 'allowStackWithFlash'),
  };
}

export async function promoAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    requirePermission(a, 'promo.manage');
    const { createPlatformCoupon, approveCoupon, rejectCoupon, setCouponPaused } = await import('@/server/modules/promo/coupons');
    const { reviewFlashDeal } = await import('@/server/modules/promo/flash');
    const op = str(fd, 'op');
    if (op === 'createCoupon') {
      await createPlatformCoupon(a, couponInputFrom(fd));
      return done('الكوبون اتسجل — محتاج موظف تاني يعتمدوه');
    }
    if (op === 'approveCoupon') await approveCoupon(a, str(fd, 'couponId'));
    else if (op === 'rejectCoupon') await rejectCoupon(a, str(fd, 'couponId'), str(fd, 'note'));
    else if (op === 'pauseCoupon') await setCouponPaused(a, str(fd, 'couponId'), true);
    else if (op === 'resumeCoupon') await setCouponPaused(a, str(fd, 'couponId'), false);
    else if (op === 'approveFlash') await reviewFlashDeal(a, str(fd, 'dealId'), 'APPROVE', str(fd, 'note'));
    else if (op === 'rejectFlash') await reviewFlashDeal(a, str(fd, 'dealId'), 'REJECT', str(fd, 'note'));
    else throw validation('عملية غير معروفة');
    return done();
  }, ['/admin/promotions']);
}

/** SAFE-DEALS settings, entered in human units (% · hours · EGP) and stored as bps / hours / piastres. */
export async function safeDealsSettingsAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { updateSetting } = await import('@/server/modules/settings');
    const reason = str(fd, 'reason');
    const pct = (v: string) => Math.round(Number(v) * 100);
    const egp = (v: string) => Math.round(Number(v) * 100);
    await updateSetting(a, 'safeDeals.serviceCommissionBps', pct(str(fd, 'servicePct')), reason);
    await updateSetting(a, 'safeDeals.advanceCommissionBps', pct(str(fd, 'advancePct')), reason);
    await updateSetting(a, 'safeDeals.commissionPayer', str(fd, 'payer') as 'SELLER' | 'BUYER' | 'SPLIT', reason);
    await updateSetting(a, 'safeDeals.responseWindowHours', Number(str(fd, 'windowHours')), reason);
    await updateSetting(a, 'safeDeals.deliveryGraceHours', Number(str(fd, 'graceHours')), reason);
    await updateSetting(a, 'safeDeals.kycReleaseThreshold', egp(str(fd, 'kycThresholdEgp')), reason);
    return done('تم حفظ إعدادات SAFE-DEALS. الصفقات الشغالة مش بتتأثر — القيم بتتجمّد على كل صفقة وقت الاتفاق.');
  }, ['/admin/deals/safe-settings', '/admin/settings']);
}

/** Close or mark reviewed a deal report (a record only — freezing is a separate audited action). */
export async function dealReportAction(_p: ActionState, fd: FormData) {
  return adminRun(fd, async (a) => {
    const { reviewDealReport } = await import('@/server/modules/deals/service');
    await reviewDealReport(a, str(fd, 'reportId'), str(fd, 'action') as 'REVIEWED' | 'CLOSED', str(fd, 'note'));
    return done('تم تحديث البلاغ');
  }, ['/admin/deals/reports']);
}
