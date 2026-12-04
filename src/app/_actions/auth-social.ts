'use server';

import { socialWebSignIn } from '@/server/auth/social';
import { env } from '@/server/core/env';
import { runAction, type ActionState } from '@/server/web/action';
import { requestMeta, setSessionCookie, WEB_COOKIE } from '@/server/web/session';

/**
 * PKG-ENGAGE-01 — «الدخول بـ Google / Apple» على الموقع. المتصفح بيبعت التوكن الموقّع من جوجل/آبل، والسيرفر بيتحقّق منه
 * بنفسه. الحساب لازم يكون مربوط قبل كده؛ مفيش ربط تلقائي بالإيميل.
 */
export async function socialLoginAction(provider: 'GOOGLE' | 'APPLE', idToken: string): Promise<ActionState> {
  return runAction(async () => {
    const { token } = await socialWebSignIn(provider, idToken, await requestMeta());
    await setSessionCookie(WEB_COOKIE, token, env().SESSION_TTL_HOURS);
  });
}
