import { z } from 'zod';
import { setMyPhone, socialLink, socialLinkInput, socialProviders, socialSignIn, socialSignInInput } from '@/server/auth/social';
import { requireUser } from '@/server/core/actor';
import { defineRoute } from '../http';
import { deviceInfo, sessionResult } from '../schemas';

/**
 * PKG-ENGAGE-01 — «الدخول بـ Google / Apple». The server verifies the provider's signed ID token; the app never tells us
 * who the user is. A known identity signs in; an unknown identity whose email already has an account must confirm that
 * account's PASSWORD before it is linked (never linked by email alone). Credentials are returned, so nothing here is
 * idempotency-cached.
 */

const socialOutcome = z
  .object({
    status: z.enum(['SIGNED_IN', 'LINK_REQUIRED']).meta({ description: 'SIGNED_IN carries a session. LINK_REQUIRED means this email already has an account: confirm its password via /auth/social/link.' }),
    session: sessionResult.nullable(),
    phoneRequired: z.boolean().meta({ description: 'True when the account has no phone yet; the app asks for it once, right after signing in.' }),
    created: z.boolean().meta({ description: 'True when this call created the account.' }),
    linkToken: z.string().nullable().meta({ description: 'Only with LINK_REQUIRED. Short-lived proof to send to /auth/social/link together with the account password.' }),
    email: z.string().nullable(),
  })
  .meta({ id: 'SocialSignInResult' });

const flat = (r: Awaited<ReturnType<typeof socialSignIn>>) =>
  r.status === 'SIGNED_IN'
    ? { status: r.status, session: r.session, phoneRequired: r.phoneRequired, created: r.created, linkToken: null, email: null }
    : { status: r.status, session: null, phoneRequired: false, created: false, linkToken: r.linkToken, email: r.email };

export const socialSignInRoute = defineRoute({
  id: 'socialSignIn',
  api: 'mobile',
  method: 'POST',
  path: '/api/v1/auth/social',
  summary: 'Sign in (or create an account) with a Google or Apple ID token',
  description: 'The ID token is verified server-side: RS256 signature against the provider keys, issuer, audience = our client ids, expiry, and the nonce when one is sent. A provider with no client id configured is refused.',
  tags: ['Auth'],
  auth: 'none',
  rate: 'auth',
  errors: ['unauthenticated', 'rate_limited'],
  body: socialSignInInput.extend({ device: deviceInfo }),
  response: socialOutcome,
  handler: async ({ body, meta }) => {
    const { device, ...input } = body;
    return flat(await socialSignIn(input, device, meta));
  },
});

export const socialLinkRoute = defineRoute({
  id: 'socialLink',
  api: 'mobile',
  method: 'POST',
  path: '/api/v1/auth/social/link',
  summary: 'Link a Google or Apple identity to an existing account, confirmed by its password',
  description: 'The account password is checked on the normal login path (lockout, throttling and enumeration safety all apply). Nothing is linked on the strength of an email address alone.',
  tags: ['Auth'],
  auth: 'none',
  rate: 'auth',
  errors: ['unauthenticated', 'rate_limited'],
  body: socialLinkInput.extend({ device: deviceInfo }),
  response: socialOutcome,
  handler: async ({ body, meta }) => {
    const { device, ...input } = body;
    return flat(await socialLink(input, device, meta));
  },
});

export const authProviders = defineRoute({
  id: 'authProviders',
  api: 'mobile',
  method: 'GET',
  path: '/api/v1/auth/providers',
  summary: 'Which sign-in providers are configured (drives which buttons the apps show)',
  tags: ['Auth'],
  auth: 'none',
  rate: 'read',
  response: z.object({ google: z.boolean(), apple: z.boolean() }).meta({ id: 'AuthProviders' }),
  handler: async () => socialProviders(),
});

export const setMyPhoneRoute = defineRoute({
  id: 'setMyPhone',
  api: 'mobile',
  method: 'POST',
  path: '/api/v1/auth/phone',
  summary: 'Add a mobile number to my account (asked once after a first social sign-in)',
  description: 'Stored unverified. Verification uses the normal verification-code flow; the number is unique across accounts.',
  tags: ['Auth'],
  auth: 'customer',
  rate: 'write',
  errors: ['validation_failed', 'conflict'],
  body: z.object({ phone: z.string().trim().min(6).max(20) }),
  response: z.object({ phone: z.string() }),
  handler: async ({ body, actor }) => setMyPhone(requireUser(actor!), body.phone),
});

export const authSocialRoutes = [socialSignInRoute, socialLinkRoute, authProviders, setMyPhoneRoute];
