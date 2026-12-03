import { createHmac } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { orders, sellerOrders, shipments, trackingEvents } from '@/server/db/schema';
import { handleShippingWebhook } from '@/server/modules/shipping/webhooks';
import { requestCarrierPickup } from '@/server/modules/shipping/pickup';
import { ensureOrderReceipt } from '@/server/modules/shipping/receipts';
import { carrierTrackingUrl } from '@/lib/carrier-tracking';
import { readPrivateFile } from '@/server/storage/access';
import { sellerActor } from '@/server/auth/actors';
import { confirmSellerOrder } from '@/server/modules/commerce/fulfilment';
import { checkout, makeAdmin, makeCustomer, makeProduct, makeSeller, sellerOrdersOf, submitAndConfirm } from '../helpers/factory';
import type { Actor } from '@/server/core/actor';

const SECRET = 'test-mock-secret';
const saved = { en: process.env.SHIPPING_MOCK_ENABLED, sec: process.env.SHIPPING_MOCK_WEBHOOK_SECRET };
let admin: Actor;

beforeAll(async () => {
  process.env.SHIPPING_MOCK_ENABLED = 'true';
  process.env.SHIPPING_MOCK_WEBHOOK_SECRET = SECRET;
  admin = await makeAdmin();
});
afterAll(() => {
  if (saved.en === undefined) delete process.env.SHIPPING_MOCK_ENABLED; else process.env.SHIPPING_MOCK_ENABLED = saved.en;
  if (saved.sec === undefined) delete process.env.SHIPPING_MOCK_WEBHOOK_SECRET; else process.env.SHIPPING_MOCK_WEBHOOK_SECRET = saved.sec;
});

async function paidOrder() {
  const s = await makeSeller(admin);
  const p = await makeProduct(s.actor, admin, { stock: 5 });
  const c = await makeCustomer();
  const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
  await submitAndConfirm(c, order.id, admin);
  const [so] = await sellerOrdersOf(order.id);
  return { s, c, order, so };
}

function sign(body: string, ts: string, secret = SECRET) {
  return createHmac('sha256', secret).update(`${ts}.${body}`).digest('hex');
}
const nowTs = () => String(Math.floor(Date.now() / 1000));
async function hook(body: object, opts: { ts?: string; secret?: string; sig?: string } = {}) {
  const raw = JSON.stringify(body);
  const ts = opts.ts ?? nowTs();
  return handleShippingWebhook('mock', { signature: opts.sig ?? sign(raw, ts, opts.secret), timestamp: ts }, raw);
}

describe('PKG-SHIPPING-01 — pickup, webhook, receipt', () => {
  it('pickup is refused for another seller and is idempotent for the owner', async () => {
    const { s, so } = await paidOrder();
    await confirmSellerOrder(s.actor, so.id);
    const other = await makeSeller(admin);
    await expect(requestCarrierPickup(other.actor, so.id, { carrierCode: 'mock' })).rejects.toThrow();
    const a = await requestCarrierPickup(s.actor, so.id, { carrierCode: 'mock' });
    const b = await requestCarrierPickup(s.actor, so.id, { carrierCode: 'mock' });
    expect(b.shipmentId).toBe(a.shipmentId);
    const rows = await db.select().from(shipments).where(eq(shipments.sellerOrderId, so.id));
    expect(rows).toHaveLength(1);
    expect(rows[0].carrierCode).toBe('mock');
    expect(rows[0].carrierShipmentId).toMatch(/^mock-/);
  });

  it('unconfigured carrier fails closed', async () => {
    const { s, so } = await paidOrder();
    await confirmSellerOrder(s.actor, so.id);
    await expect(requestCarrierPickup(s.actor, so.id, { carrierCode: 'bosta' })).rejects.toThrow();
    await expect(requestCarrierPickup(s.actor, so.id, { carrierCode: 'nope' })).rejects.toThrow();
  });

  it('webhook: signature, stale timestamp, unknown shipment, idempotency, no state skips, delivery', async () => {
    const { s, so } = await paidOrder();
    await confirmSellerOrder(s.actor, so.id);
    const pk = await requestCarrierPickup(s.actor, so.id, { carrierCode: 'mock' });
    const [sh] = await db.select().from(shipments).where(eq(shipments.id, pk.shipmentId));
    const cid = sh.carrierShipmentId!;

    expect((await hook({ shipmentId: cid, status: 'MOCK_PICKED_UP', eventId: 'e0' }, { sig: 'bad' })).status).toBe('REJECTED_SIGNATURE');
    expect((await hook({ shipmentId: cid, status: 'MOCK_PICKED_UP', eventId: 'e0' }, { secret: 'wrong' })).httpStatus).toBe(401);
    const stale = String(Math.floor(Date.now() / 1000) - 3600);
    expect((await hook({ shipmentId: cid, status: 'MOCK_PICKED_UP', eventId: 'e0' }, { ts: stale })).status).toBe('REJECTED_STALE');
    expect((await hook({ shipmentId: 'mock-unknown', status: 'MOCK_PICKED_UP', eventId: 'eu' })).status).toBe('UNKNOWN_SHIPMENT');
    expect((await hook({ shipmentId: cid, status: 'WHAT', eventId: 'ex' })).status).toBe('UNKNOWN_STATUS');
    expect((await handleShippingWebhook('mock', { signature: 'x', timestamp: nowTs() }, '{not json')).httpStatus).toBeGreaterThanOrEqual(400);

    const r1 = await hook({ shipmentId: cid, status: 'MOCK_IN_TRANSIT', eventId: 'e1' });
    expect(r1.status).toBe('APPLIED');
    const dup = await hook({ shipmentId: cid, status: 'MOCK_IN_TRANSIT', eventId: 'e1' });
    expect(dup.status).toBe('DUPLICATE');
    // walked CREATED → SHIPPED → IN_TRANSIT hop by hop (no skip)
    const evs = await db.select().from(trackingEvents).where(eq(trackingEvents.shipmentId, sh.id));
    expect(evs.map((e) => e.status)).toEqual(expect.arrayContaining(['SHIPPED', 'IN_TRANSIT']));
    // a backwards update is recorded, never applied
    expect((await hook({ shipmentId: cid, status: 'MOCK_RECEIVED', eventId: 'e2' })).status).not.toBe('APPLIED');
    const [mid] = await db.select().from(shipments).where(eq(shipments.id, sh.id));
    expect(mid.status).toBe('IN_TRANSIT');

    const r3 = await hook({ shipmentId: cid, status: 'MOCK_DELIVERED', eventId: 'e3', codCollectedPiastres: 12345 });
    expect(r3.status).toBe('APPLIED');
    const [done] = await db.select().from(shipments).where(eq(shipments.id, sh.id));
    expect(done.status).toBe('DELIVERED');
    const [so2] = await db.select().from(sellerOrders).where(eq(sellerOrders.id, so.id));
    expect(so2.status).toBe('SHIPPED'); // delivery opens the buyer window; it never auto-completes or releases money
  });

  it('webhook without a configured secret is refused (fail closed)', async () => {
    const prev = process.env.SHIPPING_MOCK_WEBHOOK_SECRET;
    delete process.env.SHIPPING_MOCK_WEBHOOK_SECRET;
    try {
      const raw = JSON.stringify({ shipmentId: 'mock-x', status: 'MOCK_DELIVERED' });
      const ts = nowTs();
      const r = await handleShippingWebhook('mock', { signature: sign(raw, ts, ''), timestamp: ts }, raw);
      expect(r.httpStatus).toBe(401);
    } finally {
      process.env.SHIPPING_MOCK_WEBHOOK_SECRET = prev;
    }
  });

  it('receipt: generated once as a PDF, cached, readable by owner/seller/staff, not by others', async () => {
    const { s, c, order } = await paidOrder();
    const first = await ensureOrderReceipt(c.actor, order.id);
    expect(first.generated).toBe(true);
    const again = await ensureOrderReceipt(c.actor, order.id);
    expect(again).toEqual({ fileId: first.fileId, generated: false });
    const [o] = await db.select().from(orders).where(eq(orders.id, order.id));
    expect(o.receiptFileId).toBe(first.fileId);

    const owner = await readPrivateFile(c.actor, first.fileId);
    expect(owner?.data.subarray(0, 5).toString()).toBe('%PDF-');
    expect(owner!.data.length).toBeGreaterThan(1500);
    const sellerAct = (await sellerActor(s.user.id))!;
    expect(await readPrivateFile(sellerAct, first.fileId)).toBeTruthy();
    expect(await readPrivateFile(admin, first.fileId)).toBeTruthy();

    const stranger = await makeCustomer();
    expect(await readPrivateFile(stranger.actor, first.fileId)).toBeFalsy();
    await expect(ensureOrderReceipt(stranger.actor, order.id)).rejects.toThrow();
    const otherSeller = await makeSeller(admin);
    expect(await readPrivateFile((await sellerActor(otherSeller.user.id))!, first.fileId)).toBeFalsy();
  });
});

describe('PKG-SHIPPING-01 — tracking link helper', () => {
  it('only known carriers produce a link, and the number is encoded', () => {
    expect(carrierTrackingUrl('bosta', '123 456')).toBe('https://bosta.co/tracking-shipment/?lang=ar&track_id=123%20456');
    expect(carrierTrackingUrl('manual', 'T1')).toBeNull();
    expect(carrierTrackingUrl('bosta', null)).toBeNull();
  });
});
