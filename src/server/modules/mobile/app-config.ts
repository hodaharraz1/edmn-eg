import { smsAvailable } from '@/server/core/runtime-env';
import { currentLegal, legalCodeForSlug, LEGAL_CODES } from '@/server/modules/cms/service';
import { getSetting, realMoneyEnabled } from '@/server/modules/settings';

/**
 * Public bootstrap data for the mobile apps. Every policy value comes from server-side settings (admin-editable,
 * audited); the apps hardcode none of it. Real Money is exposed READ-ONLY — nothing here can change it.
 */
export async function publicAppConfig() {
  const [customer, admin, realMoney, maintenance] = await Promise.all([
    getSetting('mobile.minVersion.customer'),
    getSetting('mobile.minVersion.admin'),
    realMoneyEnabled(),
    getSetting('marketplace.maintenanceMode'),
  ]);
  return {
    minSupportedVersion: { customer, admin },
    defaultLocale: 'ar' as const,
    locales: ['ar', 'en'] as Array<'ar' | 'en'>,
    currency: 'EGP' as const,
    realMoneyEnabled: realMoney,
    maintenanceMode: maintenance,
    // The buyer sees the delivery code in the app; SMS is the fallback channel when a provider can deliver it.
    deliveryOtp: { inApp: true, sms: smsAvailable() },
  };
}

export async function publicLegalDocument(slug: string) {
  const code = legalCodeForSlug(slug);
  if (!code) return null;
  const d = await currentLegal(code);
  if (!d) {
    // Not published in this database yet: serve the built-in text, flagged as a draft (never a 404 for the privacy link).
    const { LEGAL_TEXTS, LEGAL_VERSION } = await import('@/server/db/seed/legal-texts');
    const body = LEGAL_TEXTS[code];
    return body ? { code, slug: LEGAL_CODES[code].slug, title: LEGAL_CODES[code].title, version: LEGAL_VERSION, body, approved: false, updatedAt: new Date(0).toISOString() } : null;
  }
  return { code, slug: LEGAL_CODES[code].slug, title: d.title, version: d.version, body: d.body, approved: d.status === 'APPROVED', updatedAt: d.updatedAt.toISOString() };
}

/** A published CMS page (help / FAQ / about), plain text as authored in the admin console; null when not published. */
export async function publicContentPage(slug: string) {
  const { pageBySlug } = await import('@/server/modules/cms/service');
  const p = await pageBySlug(slug);
  return p ? { slug: p.slug, title: p.title, body: p.body, updatedAt: p.updatedAt.toISOString() } : null;
}
