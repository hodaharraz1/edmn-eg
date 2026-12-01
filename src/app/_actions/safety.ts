'use server';

import { revalidatePath } from 'next/cache';
import { blockTarget, fileReport, unblockTarget } from '@/server/modules/safety/service';
import { runAction, safeNext, str, type ActionState } from '@/server/web/action';
import { requireCustomer } from '@/server/web/session';

/**
 * Customer safety actions (App Store 1.2): report a listing, a store or a user, and block / unblock a store or a user.
 * The service re-checks everything; the form only names the target.
 */
const TARGETS = ['PRODUCT', 'SELLER', 'USER', 'QUESTION', 'ANSWER'] as const;

export async function reportContentAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const back = safeNext(str(fd, 'back'), '/account');
  const actor = await requireCustomer(back);
  const type = str(fd, 'targetType');
  return runAction(async () => {
    if (!(TARGETS as readonly string[]).includes(type)) return { ok: false, error: 'اختار حاجة تبلّغ عنها' };
    await fileReport(actor, { type: type as (typeof TARGETS)[number], id: str(fd, 'targetId') }, { reason: str(fd, 'reason'), note: str(fd, 'note') });
    return { message: 'البلاغ وصلنا، وفريق اضمن هيراجعه' };
  });
}

export async function blockAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const back = safeNext(str(fd, 'back'), '/account/blocked');
  const actor = await requireCustomer(back);
  const type = str(fd, 'targetType') === 'USER' ? 'USER' : 'SELLER';
  const unblock = str(fd, 'op') === 'unblock';
  const res = await runAction(async () => {
    if (unblock) await unblockTarget(actor, { type, id: str(fd, 'targetId') });
    else await blockTarget(actor, { type, id: str(fd, 'targetId') });
    return { message: unblock ? 'اتفك الحظر' : 'اتحظر. مش هتشوفه تاني ومش هيقدر يراسلك.' };
  });
  revalidatePath('/account/blocked');
  revalidatePath(back);
  return res;
}
