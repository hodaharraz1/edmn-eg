import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import type { InstallmentPlan, InstallmentProvider, InstallmentSession, InstallmentWebhookEvent } from './types';

/**
 * Staging-only mock. Fixed illustrative plans (3/6/12 months, no fee), no network, no ledger, no money.
 * Works only when EDMN_ENVIRONMENT is not production. The numbers are NOT a provider's real terms.
 */
const MONTHS = [3, 6, 12] as const;
export const MOCK_MIN_AMOUNT = 100_000; // 1,000 EGP
export const MOCK_MAX_AMOUNT = 10_000_000; // 100,000 EGP

type Env = { EDMN_ENVIRONMENT?: string; INSTALLMENTS_MOCK_WEBHOOK_SECRET?: string };

export class MockInstallmentProvider implements InstallmentProvider {
  readonly code = 'mock';
  readonly displayNameAr = 'تقسيط تجريبي';
  constructor(private readonly env: Env = process.env as Env) {}

  isConfigured() {
    return this.env.EDMN_ENVIRONMENT !== 'production';
  }

  quote(amountPiastres: number): InstallmentPlan[] {
    if (!this.isConfigured() || !Number.isInteger(amountPiastres) || amountPiastres < MOCK_MIN_AMOUNT || amountPiastres > MOCK_MAX_AMOUNT) return [];
    return MONTHS.map((months) => ({ months, monthlyPiastres: Math.ceil(amountPiastres / months), totalPiastres: amountPiastres, feePiastres: 0 }));
  }

  startSession(input: { orderRef: string; amountPiastres: number; months: number }): InstallmentSession {
    if (!this.isConfigured()) throw new Error('mock installments are disabled in production');
    if (!this.quote(input.amountPiastres).some((p) => p.months === input.months)) throw new Error('no such plan');
    const sessionId = `mock-${createHash('sha256').update(`${input.orderRef}:${input.months}`).digest('hex').slice(0, 16)}`;
    return { providerCode: this.code, sessionId, months: input.months, amountPiastres: input.amountPiastres };
  }

  verifyWebhook(rawBody: string, headers: { signature?: string | null; timestamp?: string | null }): boolean {
    const secret = this.env.INSTALLMENTS_MOCK_WEBHOOK_SECRET;
    if (!this.isConfigured() || !secret) return false; // fail closed
    const expected = createHmac('sha256', secret).update(`${headers.timestamp ?? ''}.${rawBody}`).digest('hex');
    const a = Buffer.from(headers.signature ?? '', 'utf8');
    const b = Buffer.from(expected, 'utf8');
    return a.length === b.length && timingSafeEqual(a, b);
  }

  parseWebhook(rawBody: string): InstallmentWebhookEvent | null {
    try {
      const b = JSON.parse(rawBody) as Record<string, unknown>;
      const status = b.status;
      if (typeof b.sessionId !== 'string' || (status !== 'APPROVED' && status !== 'DECLINED' && status !== 'CANCELLED')) return null;
      return { sessionId: b.sessionId, status };
    } catch {
      return null;
    }
  }
}
