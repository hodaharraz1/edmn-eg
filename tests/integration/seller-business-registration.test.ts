import { eq } from 'drizzle-orm';
import { describe, expect, it } from 'vitest';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { sellers } from '@/server/db/schema';
import { saveBusiness, startApplication } from '@/server/modules/sellers/service';
import { makeUser } from '../helpers/factory';

/**
 * The mobile apps cannot read the registration numbers back, so they re-save the business step with them blank. A blank
 * number must keep the one on file; a new number still replaces it.
 */
describe('seller business step keeps the registration numbers', () => {
  it('a blank re-save keeps the commercial and tax registration; a new value replaces it', async () => {
    const u = await makeUser({ name: 'شركة اختبار' });
    const a = customerActor(u.id);
    const seller = await startApplication(a, 'BUSINESS');
    const base = { businessLegalName: 'شركة الاختبار للتجارة', businessAddress: 'شارع التسعين، التجمع الخامس', authorizedRepresentative: 'ممثل الاختبار' };

    await saveBusiness(a, { ...base, commercialRegistrationNo: 'CR-12345', taxRegistrationNo: 'TAX-999' });
    await saveBusiness(a, { ...base, businessAddress: 'شارع جديد، مدينة نصر' });
    let [row] = await db.select().from(sellers).where(eq(sellers.id, seller.id));
    expect(row.commercialRegistrationNo).toBe('CR-12345');
    expect(row.taxRegistrationNo).toBe('TAX-999');
    expect(row.businessAddress).toBe('شارع جديد، مدينة نصر');

    await saveBusiness(a, { ...base, commercialRegistrationNo: '', taxRegistrationNo: '   ' });
    [row] = await db.select().from(sellers).where(eq(sellers.id, seller.id));
    expect(row.commercialRegistrationNo).toBe('CR-12345');
    expect(row.taxRegistrationNo).toBe('TAX-999');

    await saveBusiness(a, { ...base, commercialRegistrationNo: 'CR-67890' });
    [row] = await db.select().from(sellers).where(eq(sellers.id, seller.id));
    expect(row.commercialRegistrationNo).toBe('CR-67890');
    expect(row.taxRegistrationNo).toBe('TAX-999');
  });
});
