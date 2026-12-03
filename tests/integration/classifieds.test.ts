import { and, eq } from 'drizzle-orm';
import sharp from 'sharp';
import { describe, expect, it } from 'vitest';
import { ALL_API_ROUTES } from '@/server/api/routes';
import { adminActor, customerActor } from '@/server/auth/actors';
import { isDomainError } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { classifiedListingImages, classifiedListings, contentReports, governorates, userBlocks, users } from '@/server/db/schema';
import {
  browseListings,
  decideListing,
  decidePhoneReveal,
  expireDueListings,
  getListing,
  publishListing,
  reportListing,
  requestPhoneReveal,
  saveDraft,
} from '@/server/modules/classifieds/service';
import { blockTarget } from '@/server/modules/safety/service';
import { makeUser } from '../helpers/factory';

/**
 * PKG-CLASSIFIEDS-01: classified ads are ads, not products — no cart, no checkout, no payment. The rules below are
 * the owner's: per-section spec schemas, verified phone to publish, first ad reviewed by hand, Q&A filters on the
 * description, 5 live ads, 60-day expiry, blocks, reports through the existing queue, and a phone number that only
 * appears after the advertiser approves.
 */

const VEHICLE_SPECS = {
  brand: 'toyota',
  model: 'Corolla',
  year: 2019,
  mileageKm: 85000,
  transmission: 'AUTOMATIC',
  fuel: 'PETROL',
  condition: 'USED',
};

const APARTMENT_SPECS = {
  listingKind: 'SALE',
  propertyType: 'APARTMENT',
  areaSqm: 150,
  rooms: 3,
  bathrooms: 2,
  finishing: 'SUPER_LUX',
  furnished: 'NO',
  paymentMethod: 'CASH',
};

async function jpeg(): Promise<{ data: Buffer; name: string }> {
  const data = await sharp({ create: { width: 900, height: 700, channels: 3, background: { r: 20, g: 90, b: 160 } } })
    .jpeg()
    .toBuffer();
  return { data, name: 'photo.jpg' };
}

async function governorateId(): Promise<number> {
  const [g] = await db.select({ id: governorates.id }).from(governorates).limit(1);
  return g.id;
}

async function draft(userId: string, over: Record<string, unknown> = {}, photos = 3) {
  const gov = await governorateId();
  const base = {
    section: 'vehicles' as const,
    categorySlug: 'cars-for-sale',
    title: 'تويوتا كورولا 2019 حالة ممتازة',
    description: 'عربية حالة ممتازة، صيانة دورية في التوكيل، معاينة في المكان قبل أي اتفاق. رخصة سارية.',
    pricePiasters: 950_000_00,
    negotiable: true,
    governorateId: gov,
    area: 'المعادي',
    specs: VEHICLE_SPECS,
  };
  const input = { ...base, ...over } as Parameters<typeof saveDraft>[1];
  const imgs = await Promise.all(Array.from({ length: photos }, () => jpeg()));
  return saveDraft(customerActor(userId), input, imgs);
}

describe('PKG-CLASSIFIEDS-01 · classified ads', () => {
  it('rejects a vehicle ad whose specification is incomplete or wrong', async () => {
    const gov = await governorateId();
    const actor = customerActor((await makeUser()).id);
    const bad = { ...VEHICLE_SPECS, brand: undefined };
    await expect(
      saveDraft(actor, {
        section: 'vehicles',
        categorySlug: 'cars-for-sale',
        title: 'عربية للبيع',
        description: 'وصف طويل بما يكفي لاجتياز حد الثلاثين حرفاً في الوصف المطلوب.',
        pricePiasters: 100_00,
        negotiable: false,
        governorateId: gov,
        area: 'مدينة نصر',
        specs: bad,
      }, []),
    ).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'VALIDATION');
  });

  it('requires rooms and bathrooms for residential property, and a deposit with installments', async () => {
    const gov = await governorateId();
    const actor = customerActor((await makeUser()).id);
    const make = (specs: Record<string, unknown>) =>
      saveDraft(actor, {
        section: 'real-estate',
        categorySlug: 'apartments-sale',
        title: 'شقة 150 متر في المعادي',
        description: 'شقة واسعة، تشطيب سوبر لوكس، قريبة من المترو، ومعاينة قبل أي اتفاق نهائي.',
        pricePiasters: 3_000_000_00,
        negotiable: true,
        governorateId: gov,
        area: 'المعادي',
        specs,
      }, []);
    await expect(make({ ...APARTMENT_SPECS, rooms: undefined })).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'VALIDATION');
    await expect(make({ ...APARTMENT_SPECS, paymentMethod: 'INSTALLMENT' })).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'VALIDATION');
    await expect(make({ ...APARTMENT_SPECS, listingKind: 'RENT' })).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'VALIDATION');
  });

  it('publishes free for a phone-verified user, sends the first ad to manual review, then publishes the next one live', async () => {
    const u = await makeUser();
    const actor = customerActor(u.id);
    const first = await draft(u.id);
    const p1 = await publishListing(actor, first.id);
    expect(p1).toEqual({ status: 'PENDING', reviewRequired: true });

    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, first.id, 'PUBLISH');

    const second = await draft(u.id, { title: 'تويوتا كورولا 2020 بحالة الزيرو', specs: { ...VEHICLE_SPECS, year: 2020 } });
    const p2 = await publishListing(actor, second.id);
    expect(p2).toEqual({ status: 'ACTIVE', reviewRequired: false });
    const [row] = await db.select().from(classifiedListings).where(eq(classifiedListings.id, second.id));
    expect(row.expiresAt!.getTime() - row.publishedAt!.getTime()).toBe(60 * 86_400_000);
  });

  it('needs 3 photos and a verified phone before publishing', async () => {
    const u = await makeUser();
    const actor = customerActor(u.id);
    const twoPhotos = await draft(u.id, {}, 2);
    await expect(publishListing(actor, twoPhotos.id)).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'VALIDATION');

    const unverified = await makeUser();
    await db.update(users).set({ phoneVerifiedAt: null }).where(eq(users.id, unverified.id));
    const d = await draft(unverified.id);
    await expect(publishListing(customerActor(unverified.id), d.id)).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'INVALID_STATE');
    expect(actor).toBeTruthy();
  });

  it('holds an ad for review when the description carries a phone number or a link (the Q&A filters)', async () => {
    const u = await makeUser();
    const actor = customerActor(u.id);
    const first = await draft(u.id);
    await publishListing(actor, first.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, first.id, 'PUBLISH');

    const held = await draft(u.id, { description: 'كلمني على 01012345678 قبل ما تيجي، والعربية تحت البيت.' });
    const res = await publishListing(actor, held.id);
    expect(res).toEqual({ status: 'PENDING', reviewRequired: true });

    const link = await draft(u.id, { description: 'تفاصيل أكتر على https://example.com/listing ولو عايز تشوف الصور.' });
    expect((await publishListing(actor, link.id)).status).toBe('PENDING');
  });

  it('caps live ads at 5 across both sections', async () => {
    const u = await makeUser();
    const actor = customerActor(u.id);
    const first = await draft(u.id);
    await publishListing(actor, first.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, first.id, 'PUBLISH');
    for (let i = 0; i < 4; i++) {
      const d = await draft(u.id, { title: `عربية رقم ${i} للبيع في القاهرة` });
      await publishListing(actor, d.id);
    }
    const sixth = await draft(u.id, { title: 'العربية السادسة للبيع في الجيزة' });
    await expect(publishListing(actor, sixth.id)).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'CONFLICT');
  });

  it('expires an ad after 60 days and stops serving it in browse', async () => {
    const u = await makeUser();
    const actor = customerActor(u.id);
    const d = await draft(u.id);
    await publishListing(actor, d.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, d.id, 'PUBLISH');
    await db.update(classifiedListings).set({ expiresAt: new Date(Date.now() - 86_400_000) }).where(eq(classifiedListings.id, d.id));
    expect(await expireDueListings()).toBeGreaterThan(0);
    const [row] = await db.select().from(classifiedListings).where(eq(classifiedListings.id, d.id));
    expect(row.status).toBe('EXPIRED');
    const res = await browseListings({ userId: null }, { section: 'vehicles', page: 1 });
    expect(res.items.some((i) => i.id === d.id)).toBe(false);
  });

  it('hides the listings of a blocked advertiser from the blocker', async () => {
    const seller = await makeUser();
    const buyer = await makeUser();
    const d = await draft(seller.id, { title: 'سيارة مميزة للبيع في الإسكندرية' });
    await publishListing(customerActor(seller.id), d.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, d.id, 'PUBLISH');

    const before = await browseListings({ userId: buyer.id }, { section: 'vehicles', page: 1 });
    expect(before.items.some((i) => i.id === d.id)).toBe(true);
    await blockTarget(customerActor(buyer.id), { type: 'USER', id: seller.id });
    const after = await browseListings({ userId: buyer.id }, { section: 'vehicles', page: 1 });
    expect(after.items.some((i) => i.id === d.id)).toBe(false);
    const blocks = await db.select().from(userBlocks).where(and(eq(userBlocks.blockerUserId, buyer.id), eq(userBlocks.blockedUserId, seller.id)));
    expect(blocks).toHaveLength(1);
  });

  it('files a LISTING report into the existing safety queue, once per reporter', async () => {
    const seller = await makeUser();
    const buyer = await makeUser();
    const d = await draft(seller.id, { title: 'إعلان مشبوه للبيع' });
    await publishListing(customerActor(seller.id), d.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, d.id, 'PUBLISH');
    const r = await reportListing(customerActor(buyer.id), d.id, 'SCAM', 'بيطلب عربون قبل المعاينة');
    const [row] = await db.select().from(contentReports).where(eq(contentReports.id, r.id));
    expect(row.targetType).toBe('LISTING');
    expect(row.listingId).toBe(d.id);
    await expect(reportListing(customerActor(buyer.id), d.id, 'SCAM')).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'CONFLICT');
  });

  it('never shows the phone number until the advertiser approves that one request', async () => {
    const seller = await makeUser();
    const buyer = await makeUser();
    const other = await makeUser();
    const d = await draft(seller.id, { title: 'عربية للتواصل المباشر' });
    await publishListing(customerActor(seller.id), d.id);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    await decideListing(staff, d.id, 'PUBLISH');

    const asBuyer = await getListing(customerActor(buyer.id), d.id);
    expect(asBuyer.phone).toBeNull();
    const req = await requestPhoneReveal(customerActor(buyer.id), d.id);
    expect(req.status).toBe('PENDING');
    expect((await getListing(customerActor(buyer.id), d.id)).phone).toBeNull();

    // Only the advertiser may decide.
    await expect(decidePhoneReveal(customerActor(buyer.id), req.id, 'APPROVED')).rejects.toSatisfy((e) => isDomainError(e) && e.code === 'FORBIDDEN');
    await decidePhoneReveal(customerActor(seller.id), req.id, 'APPROVED');
    expect((await getListing(customerActor(buyer.id), d.id)).phone).toBe(seller.phone);
    expect((await getListing(customerActor(other.id), d.id)).phone).toBeNull();
  });

  it('has no route that puts a classified ad into a cart or a checkout', () => {
    const paths = ALL_API_ROUTES.map((r) => r.path);
    const classified = paths.filter((p) => p.includes('/classifieds'));
    expect(classified.length).toBeGreaterThan(10);
    expect(classified.some((p) => /cart|checkout|payment|orders|deals/i.test(p))).toBe(false);
  });

  it('stores the images it was given, in order', async () => {
    const u = await makeUser();
    const d = await draft(u.id, {}, 4);
    const rows = await db.select().from(classifiedListingImages).where(eq(classifiedListingImages.listingId, d.id));
    expect(rows.map((r) => r.sortOrder)).toEqual([0, 1, 2, 3]);
  });
});
