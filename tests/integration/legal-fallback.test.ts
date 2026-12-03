import { describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { legalDocuments } from '@/server/db/schema';
import { publicLegalDocument } from '@/server/modules/mobile/app-config';

/** The privacy / deletion links must never 404 (App Review): an unpublished document falls back to the built-in text as a draft. */
describe('legal documents fallback', () => {
  it('serves the built-in privacy policy and deletion text, as drafts, when nothing is published', async () => {
    const saved = await db.select().from(legalDocuments).where(eq(legalDocuments.code, 'PRIVACY_POLICY'));
    await db.update(legalDocuments).set({ isCurrent: false }).where(eq(legalDocuments.code, 'PRIVACY_POLICY'));
    try {
      const d = await publicLegalDocument('privacy');
      expect(d).not.toBeNull();
      expect(d!.approved).toBe(false);
      expect(d!.body.length).toBeGreaterThan(200);
    } finally {
      for (const r of saved) await db.update(legalDocuments).set({ isCurrent: r.isCurrent }).where(eq(legalDocuments.id, r.id));
    }
    expect((await publicLegalDocument('data-deletion'))?.title).toContain('حذف');
    expect(await publicLegalDocument('nope')).toBeNull();
  });
});
