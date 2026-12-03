import sharp from 'sharp';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { setStorageDriver, storage } from '@/server/storage/storage';
import { storeUpload } from '@/server/storage/uploads';
import { makeUser } from '../helpers/factory';

/**
 * PKG-APP-ESSENTIALS-01 — the server-side second line of defense for camera uploads (the client also
 * strips before upload): stored images carry NO EXIF (GPS above all), oversized images are bounded,
 * and a non-image with an image name is refused. The pipeline already re-encodes every upload with
 * sharp; these tests pin the behavior the owner's camera spec relies on.
 */
describe('upload image protections (PKG-APP-ESSENTIALS-01)', () => {
  const prev = process.env.STORAGE_DRIVER;
  beforeAll(() => {
    process.env.STORAGE_DRIVER = 'database';
    setStorageDriver(null);
  });
  afterAll(() => {
    process.env.STORAGE_DRIVER = prev;
    setStorageDriver(null);
  });

  it('strips ALL EXIF — including the GPS block — from a stored photo', async () => {
    const user = await makeUser({});
    // A JPEG with a GPS block (25.2N 55.3E) and a camera make/model, like a phone photo.
    const withExif = await sharp({ create: { width: 800, height: 600, channels: 3, background: { r: 120, g: 80, b: 40 } } })
      .jpeg()
      .withExif({
        IFD0: { Make: 'TestPhone', Model: 'X1' },
        IFD2: {},
        IFD3: {
          GPSLatitudeRef: 'N', GPSLatitude: '25/1 12/1 0/1', GPSLongitudeRef: 'E', GPSLongitude: '55/1 18/1 0/1', GPSAltitude: '10/1',
        },
      })
      .toBuffer();
    const saved = await db.transaction((tx) => storeUpload(tx, customerActor(user.id), { purpose: 'DEAL_EVIDENCE', data: withExif, originalName: 'photo.jpg' }));
    const stored = (await storage().get('PRIVATE', saved.storageKey))!;
    const meta = await sharp(stored).metadata();
    expect(meta.exif).toBeUndefined(); // no EXIF block at all — GPS is gone with it
    expect(stored.toString('latin1')).not.toContain('TestPhone');
  });

  it('bounds the longest side of a stored image (the client targets 1600; the server caps larger)', async () => {
    const user = await makeUser({});
    const big = await sharp({ create: { width: 4000, height: 3000, channels: 3, background: { r: 10, g: 10, b: 10 } } }).jpeg().toBuffer();
    const saved = await db.transaction((tx) => storeUpload(tx, customerActor(user.id), { purpose: 'PRODUCT_IMAGE', data: big, originalName: 'big.jpg' }));
    const stored = (await storage().get('PUBLIC', saved.storageKey))!;
    const meta = await sharp(stored).metadata();
    expect(Math.max(meta.width!, meta.height!)).toBeLessThanOrEqual(2000);
  });

  it('rejects a non-image file with an image extension (content sniff, not the name)', async () => {
    const user = await makeUser({});
    const fake = Buffer.from('<html><body>not an image</body></html>');
    await expect(db.transaction((tx) => storeUpload(tx, customerActor(user.id), { purpose: 'PRODUCT_IMAGE', data: fake, originalName: 'photo.jpg' }))).rejects.toMatchObject({ code: 'VALIDATION' });
  });

  it('rejects a document where only images belong', async () => {
    const user = await makeUser({});
    const pdf = Buffer.from('%PDF-1.4 fake\n%%EOF');
    await expect(db.transaction((tx) => storeUpload(tx, customerActor(user.id), { purpose: 'PRODUCT_IMAGE', data: pdf, originalName: 'doc.pdf' }))).rejects.toMatchObject({ code: 'VALIDATION' });
  });
});
