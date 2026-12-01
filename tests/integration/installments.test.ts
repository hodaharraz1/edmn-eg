import { afterAll, describe, expect, it } from 'vitest';
import { db } from '@/server/db/client';
import { systemSettings } from '@/server/db/schema';
import { activeInstallmentProvider, installmentQuote } from '@/server/modules/payments/installments';
import { MockInstallmentProvider, MOCK_MAX_AMOUNT, MOCK_MIN_AMOUNT } from '@/server/modules/payments/installments/mock';
import { resetSettings } from '../helpers/settings';

/**
 * PKG-ENGAGE-01 — installments are UI + mock only. The flag is OFF by default, no real provider exists, the mock never
 * runs in production, its webhook check fails closed without a secret, and nothing here touches the ledger.
 */

const setFlag = async (on: boolean) => {
  await db.insert(systemSettings).values({ key: 'payments.installmentsEnabled', value: on }).onConflictDoUpdate({ target: systemSettings.key, set: { value: on } });
};
afterAll(() => resetSettings('payments.installmentsEnabled'));

describe('PKG-ENGAGE-01 — installments (mock only, flag OFF by default)', () => {
  it('is off by default: no provider, and the quote says disabled with no plans', async () => {
    await resetSettings('payments.installmentsEnabled');
    expect(await activeInstallmentProvider()).toBeNull();
    expect(await installmentQuote(500_000)).toEqual({ enabled: false, providerNameAr: null, plans: [] });
  });

  it('when the owner turns it on, the mock returns plans that add up to the total (no fee, no rounding loss)', async () => {
    await setFlag(true);
    const q = await installmentQuote(500_000);
    expect(q.enabled).toBe(true);
    expect(q.providerNameAr).toBe('تقسيط تجريبي');
    expect(q.plans.map((p) => p.months)).toEqual([3, 6, 12]);
    for (const p of q.plans) {
      expect(p.totalPiastres).toBe(500_000);
      expect(p.feePiastres).toBe(0);
      expect(p.monthlyPiastres).toBe(Math.ceil(500_000 / p.months));
    }
    // Outside the mock's bounds there is nothing to show.
    expect((await installmentQuote(MOCK_MIN_AMOUNT - 1)).plans).toHaveLength(0);
    expect((await installmentQuote(MOCK_MAX_AMOUNT + 1)).plans).toHaveLength(0);
    expect((await installmentQuote(500_000.5)).plans).toHaveLength(0);
  });

  it('the mock refuses to exist in production, whatever the flag says', async () => {
    const prod = new MockInstallmentProvider({ EDMN_ENVIRONMENT: 'production', INSTALLMENTS_MOCK_WEBHOOK_SECRET: 's' });
    expect(prod.isConfigured()).toBe(false);
    expect(prod.quote(500_000)).toHaveLength(0);
    expect(() => prod.startSession({ orderRef: 'o-1', amountPiastres: 500_000, months: 3 })).toThrow();
    expect(prod.verifyWebhook('{}', { signature: 'x', timestamp: '1' })).toBe(false);
  });

  it('the webhook check fails closed without a secret and accepts only a correct HMAC', async () => {
    const noSecret = new MockInstallmentProvider({ EDMN_ENVIRONMENT: 'staging' });
    expect(noSecret.verifyWebhook('{"a":1}', { signature: 'x', timestamp: '1' })).toBe(false);
    const p = new MockInstallmentProvider({ EDMN_ENVIRONMENT: 'staging', INSTALLMENTS_MOCK_WEBHOOK_SECRET: 'shh' });
    expect(p.verifyWebhook('{"a":1}', { signature: null, timestamp: '1' })).toBe(false);
    // Computed the same way the provider does: hmac(secret, `${timestamp}.${rawBody}`).
    const { createHmac } = await import('node:crypto');
    const good = createHmac('sha256', 'shh').update('1.{"a":1}').digest('hex');
    expect(p.verifyWebhook('{"a":1}', { signature: good, timestamp: '1' })).toBe(true);
    expect(p.verifyWebhook('{"a":2}', { signature: good, timestamp: '1' })).toBe(false);
  });

  it('a plan session is deterministic per order and month count (no money, no ledger)', async () => {
    const p = new MockInstallmentProvider({ EDMN_ENVIRONMENT: 'staging' });
    const a = p.startSession({ orderRef: 'o-9', amountPiastres: 500_000, months: 6 });
    const b = p.startSession({ orderRef: 'o-9', amountPiastres: 500_000, months: 6 });
    expect(a.sessionId).toBe(b.sessionId);
    expect(() => p.startSession({ orderRef: 'o-9', amountPiastres: 500_000, months: 5 })).toThrow();
  });
});
