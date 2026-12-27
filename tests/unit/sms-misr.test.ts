import { afterEach, describe, expect, it, vi } from 'vitest';
import { smsAvailable, smsProviderConfigured, validateEnvironment } from '@/server/core/runtime-env';
import type { OutboundProvider } from '@/server/modules/notifications/providers';

/**
 * SMS Misr: the test environment, the refusal codes it answers with HTTP 200, and the readiness checks that decide
 * whether phone verification, seller onboarding and Protected Deals are switched on. No network: fetch is stubbed.
 */
const SAVED = { ...process.env };
const creds = { SMS_DRIVER: 'smsmisr', SMS_MISR_USERNAME: 'test-user', SMS_MISR_PASSWORD: 'test-password' };

afterEach(() => {
  vi.unstubAllGlobals();
  for (const k of Object.keys(process.env)) if (!(k in SAVED)) delete process.env[k];
  Object.assign(process.env, SAVED);
});

/** A fresh provider module, so env() is read again with this test's variables. */
async function providerWith(vars: Record<string, string>) {
  Object.assign(process.env, vars);
  vi.resetModules();
  return (await import('@/server/modules/notifications/providers')).smsMisr();
}

function stubFetch(status: number, body: unknown) {
  const calls: { url: string; form: URLSearchParams }[] = [];
  vi.stubGlobal('fetch', vi.fn(async (url: string, init: { body: string }) => {
    calls.push({ url, form: new URLSearchParams(init.body) });
    return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  }));
  return calls;
}

const message = { recipient: '+201012345678', body: 'كود التأكيد 123456', reference: 'ref-1' } as Parameters<OutboundProvider['send']>[0];

describe('SMS Misr provider', () => {
  it('sends through the live environment by default and returns the SMS id of an accepted message', async () => {
    const calls = stubFetch(200, { code: '1901', SMSID: 778899 });
    const sms = await providerWith(creds);
    await expect(sms.send(message)).resolves.toEqual({ providerMessageId: '778899' });
    expect(calls[0].url).toBe('https://smsmisr.com/api/SMS/');
    expect(calls[0].form.get('environment')).toBe('1');
    expect(calls[0].form.get('mobile')).toBe('201012345678');
    expect(calls[0].form.get('language')).toBe('2');
  });

  it('sends through SMS Misr test environment when SMS_MISR_TEST_MODE is on', async () => {
    const calls = stubFetch(200, { code: '1901', SMSID: 1 });
    const sms = await providerWith({ ...creds, SMS_MISR_TEST_MODE: 'true' });
    await sms.send(message);
    expect(calls[0].form.get('environment')).toBe('2');
    expect(sms.name).toBe('smsmisr-test'); // the outbox keeps an account code readable, as with the log driver
    expect((await providerWith({ SMS_MISR_TEST_MODE: 'false' })).name).toBe('smsmisr');
  });

  it('treats a refusal answered with HTTP 200 as a failure, never as sent', async () => {
    for (const code of ['1903', '1904', '1906', 1905]) {
      stubFetch(200, { code });
      const sms = await providerWith(creds);
      await expect(sms.send(message)).rejects.toThrow(`code ${String(code)}`);
    }
  });

  it('fails on an HTTP error', async () => {
    stubFetch(500, {});
    const sms = await providerWith(creds);
    await expect(sms.send(message)).rejects.toThrow('responded 500');
  });
});

describe('SMS readiness with SMS Misr', () => {
  const prod = { EDMN_ENVIRONMENT: 'production' };

  it('counts SMS Misr with its credentials as a real provider in production', () => {
    expect(smsProviderConfigured({ ...prod, ...creds })).toBe(true);
    expect(smsAvailable({ ...prod, ...creds })).toBe(true);
  });

  it('does not count SMS Misr without credentials, or in its test environment, in production', () => {
    expect(smsAvailable({ ...prod, SMS_DRIVER: 'smsmisr' })).toBe(false);
    expect(smsAvailable({ ...prod, ...creds, SMS_MISR_TEST_MODE: 'true' })).toBe(false);
  });

  it('allows the test environment on staging, where codes are tried without delivering or paying', () => {
    expect(smsAvailable({ EDMN_ENVIRONMENT: 'staging', ...creds, SMS_MISR_TEST_MODE: 'true' })).toBe(true);
    expect(smsProviderConfigured({ EDMN_ENVIRONMENT: 'staging', ...creds, SMS_MISR_TEST_MODE: 'true' })).toBe(false);
  });

  it('refuses to boot production with SMS Misr missing credentials or in test mode, and no longer warns when it is set up', () => {
    const base = { ...prod, MAIL_DRIVER: 'smtp', MAIL_FROM: 'اضمن <no-reply@edmneg.com>', ENFORCE_ADMIN_HOST: 'true', DATABASE_URL: 'x', SESSION_SECRET: 'a'.repeat(44), DATA_ENCRYPTION_KEY: 'b'.repeat(44) };
    expect(validateEnvironment({ ...base, SMS_DRIVER: 'smsmisr' }).errors.join()).toMatch(/SMS_MISR_USERNAME and SMS_MISR_PASSWORD/);
    expect(validateEnvironment({ ...base, ...creds, SMS_MISR_TEST_MODE: 'true' }).errors.join()).toMatch(/SMS_MISR_TEST_MODE must be off/);
    const ok = validateEnvironment({ ...base, ...creds });
    expect(ok.errors.join()).not.toMatch(/SMS/);
    expect(ok.warnings.join()).not.toMatch(/SMS not configured/);
  });
});
