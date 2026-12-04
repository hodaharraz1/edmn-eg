import { getSetting } from '@/server/modules/settings';
import { MockInstallmentProvider } from './mock';
import type { InstallmentPlan, InstallmentProvider } from './types';

/**
 * Installments are UI + mock only. Everything is behind `payments.installmentsEnabled` (OFF by default in every
 * environment). Real providers register here once contracts exist; until then only `mock` exists, and never in production.
 */
const REGISTRY: Record<string, () => InstallmentProvider> = { mock: () => new MockInstallmentProvider() };

export async function activeInstallmentProvider(): Promise<InstallmentProvider | null> {
  if (!(await getSetting('payments.installmentsEnabled'))) return null;
  const p = REGISTRY.mock();
  return p.isConfigured() ? p : null;
}

export interface InstallmentQuote {
  enabled: boolean;
  providerNameAr: string | null;
  plans: InstallmentPlan[];
}

/** The plans to show for an amount. Disabled (the default) = `{ enabled: false, plans: [] }`; nothing leaks about providers. */
export async function installmentQuote(amountPiastres: number): Promise<InstallmentQuote> {
  const p = await activeInstallmentProvider();
  if (!p) return { enabled: false, providerNameAr: null, plans: [] };
  return { enabled: true, providerNameAr: p.displayNameAr, plans: p.quote(amountPiastres) };
}

export type { InstallmentPlan, InstallmentProvider } from './types';
