'use server';

import { revalidatePath } from 'next/cache';
import { answerQuestion, askQuestion, moderateQa, voteHelpful } from '@/server/modules/qa/service';
import { runAction, safeNext, str, type ActionState } from '@/server/web/action';
import { requireAdmin, requireCustomer, requireSellerActor } from '@/server/web/session';

/** PKG-QA-SELLERSTATS-01: web actions for product Q&A. The service re-checks every rule. */

export async function askQuestionAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const back = safeNext(str(fd, 'back'), '/');
  const actor = await requireCustomer(back);
  return runAction(async () => {
    const r = await askQuestion(actor, str(fd, 'productId'), str(fd, 'questionText'));
    if (r.status === 'PENDING') return { message: r.heldMessage! };
    revalidatePath(back);
    return { message: 'سؤالك اتنشر. أول ما البائع يرد هيوصلك إشعار.' };
  });
}

export async function answerQuestionAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const back = safeNext(str(fd, 'back'), '/');
  const actor = await requireCustomer(back);
  return runAction(async () => {
    const r = await answerQuestion(actor, str(fd, 'questionId'), str(fd, 'answerText'));
    if (r.status === 'PENDING') return { message: r.heldMessage! };
    revalidatePath(back);
    return { message: 'ردك اتنشر' };
  });
}

export async function sellerAnswerAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const actor = await requireSellerActor('/seller/questions');
  return runAction(async () => {
    const r = await answerQuestion(actor, str(fd, 'questionId'), str(fd, 'answerText'));
    if (r.status === 'PENDING') return { message: r.heldMessage! };
    revalidatePath('/seller/questions');
    return { message: 'ردك اتنشر' };
  });
}

export async function voteHelpfulAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  const back = safeNext(str(fd, 'back'), '/');
  const actor = await requireCustomer(back);
  return runAction(async () => {
    const kind = str(fd, 'kind');
    const id = str(fd, 'id');
    await voteHelpful(actor, kind === 'answer' ? { answerId: id } : { questionId: id });
    revalidatePath(back);
    return { message: 'شكراً — صوتك اتحسب' };
  });
}

export async function moderateQaAction(_p: ActionState | null, fd: FormData): Promise<ActionState> {
  await requireAdmin();
  return runAction(async () => {
    const kind = str(fd, 'kind');
    const decision = str(fd, 'decision');
    if (decision !== 'PUBLISH' && decision !== 'REJECT' && decision !== 'HIDE') return { ok: false, error: 'قرار غير معروف' };
    await moderateQa(
      await requireAdmin(),
      kind === 'answer' ? { answerId: str(fd, 'id') } : { questionId: str(fd, 'id') },
      decision,
      str(fd, 'reason'),
    );
    revalidatePath('/admin/safety/qa');
    return { message: 'القرار اتسجل' };
  });
}
