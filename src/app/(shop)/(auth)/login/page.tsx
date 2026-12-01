import type { Metadata } from 'next';
import Link from '@/ui/link';
import { redirect } from 'next/navigation';
import { loginAction } from '@/app/_actions/auth';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Field, Input } from '@/ui/form';
import { Alert } from '@/ui/feedback';
import { safeNext } from '@/server/web/action';
import { currentUser } from '@/server/web/session';
import { loadCaptchaPublic } from '@/server/auth/captcha-public';
import { LoginCaptcha } from '@/ui/captcha-widget';
import { socialProviders } from '@/server/auth/social';
import { env } from '@/server/core/env';
import { SocialButtons } from './social-buttons';

export const metadata: Metadata = { title: 'تسجيل الدخول', robots: { index: false } };

export default async function LoginPage(props: PageProps<'/login'>) {
  const sp = await props.searchParams;
  // `returnTo` is accepted as an alias of `next`; both are validated (internal relative paths only).
  const next = safeNext(typeof sp.next === 'string' ? sp.next : typeof sp.returnTo === 'string' ? sp.returnTo : null, '/');
  if (await currentUser()) redirect(next);
  const captcha = await loadCaptchaPublic();
  const providers = socialProviders();
  const googleClientId = providers.google ? env().GOOGLE_OAUTH_WEB_CLIENT_ID : undefined;
  const appleClientId = providers.apple ? env().APPLE_SIGNIN_CLIENT_IDS?.split(',')[0]?.trim() : undefined;
  return (
    <>
      <h1 className="mb-1 text-xl font-bold">تسجيل الدخول</h1>
      <p className="mb-6 text-sm text-muted">أهلاً بيك في اضمن. سجّل دخولك عشان تتابع طلباتك.</p>
      {sp.reset && <Alert tone="success" className="mb-4">كلمة المرور اتغيّرت. سجّل دخولك بالكلمة الجديدة.</Alert>}
      <ActionForm action={loginAction} className="space-y-4">
        <input type="hidden" name="next" value={next} />
        <Field label="البريد الإلكتروني أو رقم الموبايل" htmlFor="identifier" required>
          <Input id="identifier" name="identifier" autoComplete="username" required dir="ltr" className="text-start" />
        </Field>
        <Field label="كلمة المرور" htmlFor="password" required>
          <Input id="password" name="password" type="password" autoComplete="current-password" required />
        </Field>
        <LoginCaptcha config={captcha} />
        <div className="flex flex-wrap justify-between gap-2 text-sm">
          <Link href="/contact#cant-sign-in" className="text-brand-700 hover:underline" data-testid="login-help">مش قادر تدخل؟ كلّم الدعم</Link>
          <Link href="/forgot-password" className="text-brand-700 hover:underline">نسيت كلمة المرور؟</Link>
        </div>
        <SubmitButton className="w-full" size="lg" pendingText="بنسجّل دخولك…">تسجيل الدخول</SubmitButton>
      </ActionForm>
      <SocialButtons googleClientId={googleClientId} appleClientId={appleClientId} next={next} />
      <p className="mt-6 text-center text-sm">
        معندكش حساب؟{' '}
        <Link href={`/register?next=${encodeURIComponent(next)}`} className="font-semibold text-brand-700 hover:underline">
          اعمل حساب جديد
        </Link>
      </p>
    </>
  );
}
