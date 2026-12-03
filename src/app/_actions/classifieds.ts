'use server';

import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import {
  decideListing,
  decidePhoneReveal,
  publishListing,
  renewListing,
  reportListing,
  requestPhoneReveal,
  saveDraft,
  setFavorite,
  setListingStatus,
  updateListing,
} from '@/server/modules/classifieds/service';
import { openListingConversation } from '@/server/modules/messaging/service';
import { CLASSIFIED_SECTIONS, type ClassifiedSection } from '@/domain/classifieds';
import { validation } from '@/server/core/errors';
import { bool, int, runAction, str, type ActionState } from '@/server/web/action';
import { requireAdmin, requireCustomer } from '@/server/web/session';

/**
 * Web server actions for the classifieds wizard and listing page. They call the same domain service the mobile API
 * uses, so the rules (verified phone, 5 live ads, first-ad review, filters, phone privacy) hold identically on both.
 */

const PAGES = ['/classifieds', '/classifieds/mine'];

async function photosOf(fd: FormData): Promise<{ data: Buffer; name: string }[]> {
  const out: { data: Buffer; name: string }[] = [];
  for (const v of fd.getAll('photos')) {
    if (typeof v === 'string' || v.size === 0) continue;
    out.push({ data: Buffer.from(await v.arrayBuffer()), name: v.name });
  }
  return out;
}

function sectionOf(fd: FormData): ClassifiedSection {
  const s = str(fd, 'section');
  if (!(CLASSIFIED_SECTIONS as readonly string[]).includes(s)) throw validation('اختار القسم الأول');
  return s as ClassifiedSection;
}

/** The wizard's «نشر»: save the draft, then publish it (review rules apply inside the service). */
export async function createListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/new');
  const res = await runAction(async () => {
    const section = sectionOf(fd);
    const input = {
      section,
      categorySlug: str(fd, 'category'),
      title: str(fd, 'title'),
      description: str(fd, 'description'),
      pricePiasters: (int(fd, 'price') ?? 0) * 100,
      negotiable: bool(fd, 'negotiable'),
      governorateId: int(fd, 'governorateId') ?? 0,
      area: str(fd, 'area'),
      specs: JSON.parse(str(fd, 'specs') || '{}'),
      lat: int(fd, 'lat') ?? null,
      lng: int(fd, 'lng') ?? null,
    };
    const { id } = await saveDraft(actor, input, await photosOf(fd));
    const pub = await publishListing(actor, id);
    return { message: pub.reviewRequired ? 'إعلانك اترفع للمراجعة، وهنبلغك أول ما ينزل' : 'إعلانك اتنشر', data: { id } };
  });
  if (res.ok) {
    revalidatePath('/classifieds');
    revalidatePath('/classifieds/mine');
    redirect('/classifieds/mine');
  }
  return res;
}

export async function publishListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/mine');
  const res = await runAction(async () => {
    const r = await publishListing(actor, str(fd, 'listingId'));
    return { message: r.reviewRequired ? 'إعلانك اترفع للمراجعة' : 'إعلانك اتنشر' };
  });
  if (res.ok) PAGES.forEach((p) => revalidatePath(p));
  return res;
}

export async function renewListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/mine');
  const res = await runAction(async () => {
    await renewListing(actor, str(fd, 'listingId'));
    return { message: 'اتجدد 60 يوم' };
  });
  if (res.ok) PAGES.forEach((p) => revalidatePath(p));
  return res;
}

export async function listingStatusAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/mine');
  const res = await runAction(async () => {
    const op = str(fd, 'op');
    if (op !== 'SOLD' && op !== 'RENTED' && op !== 'REMOVED') throw validation('إجراء غير معروف');
    await setListingStatus(actor, str(fd, 'listingId'), op);
    return { message: op === 'SOLD' ? 'تم تعليم الإعلان «اتباع»' : op === 'RENTED' ? 'تم تعليم الإعلان «اتأجر»' : 'اتشال الإعلان' };
  });
  if (res.ok) PAGES.forEach((p) => revalidatePath(p));
  return res;
}

export async function updateListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/mine');
  const res = await runAction(async () => {
    const section = sectionOf(fd);
    await updateListing(
      actor,
      str(fd, 'listingId'),
      {
        section,
        categorySlug: str(fd, 'category'),
        title: str(fd, 'title'),
        description: str(fd, 'description'),
        pricePiasters: (int(fd, 'price') ?? 0) * 100,
        negotiable: bool(fd, 'negotiable'),
        governorateId: int(fd, 'governorateId') ?? 0,
        area: str(fd, 'area'),
        specs: JSON.parse(str(fd, 'specs') || '{}'),
      },
      await photosOf(fd),
    );
    return { message: 'اتحفظ التعديل' };
  });
  if (res.ok) PAGES.forEach((p) => revalidatePath(p));
  return res;
}

export async function favoriteListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds');
  const res = await runAction(async () => {
    const r = await setFavorite(actor, str(fd, 'listingId'), bool(fd, 'saved'));
    return { message: r.saved ? 'اتحفظ في المفضلة' : 'اتشال من المفضلة' };
  });
  if (res.ok) revalidatePath('/classifieds');
  return res;
}

export async function messageAdvertiserAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds');
  const conversationId = await runAction(async () => ({ data: { id: (await openListingConversation(actor, str(fd, 'listingId'))).id } }));
  if (conversationId.ok && typeof conversationId.data?.id === 'string') redirect(`/account/messages/${conversationId.data.id}`);
  return conversationId;
}

export async function requestPhoneAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds');
  const res = await runAction(async () => {
    await requestPhoneReveal(actor, str(fd, 'listingId'));
    return { message: 'طلبك وصل للمعلن، وهيوافق أو يرفض من صفحة إعلاناته' };
  });
  if (res.ok) revalidatePath(`/classifieds/listing/${str(fd, 'listingId')}`);
  return res;
}

export async function decidePhoneAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds/mine');
  const res = await runAction(async () => {
    const decision = str(fd, 'decision') === 'APPROVED' ? 'APPROVED' : 'DECLINED';
    await decidePhoneReveal(actor, str(fd, 'revealId'), decision);
    return { message: decision === 'APPROVED' ? 'تمت الموافقة، ورقمك ظهر للشخص ده بس' : 'تم الرفض' };
  });
  if (res.ok) revalidatePath('/classifieds/mine');
  return res;
}

export async function reportListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireCustomer('/classifieds');
  const res = await runAction(async () => {
    await reportListing(actor, str(fd, 'listingId'), str(fd, 'reason'), str(fd, 'note') || undefined);
    return { message: 'البلاغ وصل لفريق المراجعة' };
  });
  if (res.ok) revalidatePath(`/classifieds/listing/${str(fd, 'listingId')}`);
  return res;
}

/* ───────────────────────── Admin ───────────────────────── */

export async function adminDecideListingAction(_p: ActionState, fd: FormData): Promise<ActionState> {
  const actor = await requireAdmin();
  const res = await runAction(async () => {
    const decision = str(fd, 'decision') === 'PUBLISH' ? 'PUBLISH' : 'REJECT';
    await decideListing(actor, str(fd, 'listingId'), decision, str(fd, 'reason') || undefined);
    return { message: decision === 'PUBLISH' ? 'الإعلان اتنشر' : 'الإعلان اترفض' };
  });
  if (res.ok) revalidatePath('/admin/classifieds');
  return res;
}
