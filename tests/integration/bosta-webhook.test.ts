import { createHash, createHmac } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { and, eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { providerEvents, sellerOrders, shipments, trackingEvents } from '@/server/db/schema';
import { handleShippingWebhook } from '@/server/modules/shipping/webhooks';
import { requestCarrierPickup } from '@/server/modules/shipping/pickup';
import { confirmSellerOrder } from '@/server/modules/commerce/fulfilment';
import { checkout, makeAdmin, makeCustomer, makeProduct, makeSeller, sellerOrdersOf, submitAndConfirm } from '../helpers/factory';
import type { Actor } from '@/server/core/actor';

/**
 * A Bosta delivery-status webhook through the whole handler, in Bosta's own body format: signature and timestamp,
 * idempotency on Bosta's webhookId (and on the body's hash when Bosta sends none), and duplicate deliveries that
 * arrive at the same moment. The shipment is opened with the mock carrier (no live Bosta call exists in the suite)
 * and then handed to Bosta, which is what a pickup booked with Bosta leaves behind.
 */
const SECRET = 'test-bosta-webhook-secret';
const saved = {
  key: process.env.BOSTA_API_KEY,
  sec: process.env.BOSTA_WEBHOOK_SECRET,
  mock: process.env.SHIPPING_MOCK_ENABLED,
  mockSec: process.env.SHIPPING_MOCK_WEBHOOK_SECRET,
};
let admin: Actor;

const restore = (name: keyof NodeJS.ProcessEnv, value: string | undefined) => {
  if (value === undefined) delete process.env[name];
  else process.env[name] = value;
};

beforeAll(async () => {
  process.env.BOSTA_API_KEY = 'test-key';
  process.env.BOSTA_WEBHOOK_SECRET = SECRET;
  process.env.SHIPPING_MOCK_ENABLED = 'true';
  process.env.SHIPPING_MOCK_WEBHOOK_SECRET = 'test-mock-secret';
  admin = await makeAdmin();
});
afterAll(() => {
  restore('BOSTA_API_KEY', saved.key);
  restore('BOSTA_WEBHOOK_SECRET', saved.sec);
  restore('SHIPPING_MOCK_ENABLED', saved.mock);
  restore('SHIPPING_MOCK_WEBHOOK_SECRET', saved.mockSec);
});

/** A paid, confirmed seller order whose shipment Bosta now carries under `bostaId`. */
async function bostaShipment(bostaId: string) {
  const s = await makeSeller(admin);
  const p = await makeProduct(s.actor, admin, { stock: 5 });
  const c = await makeCustomer();
  const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
  await submitAndConfirm(c, order.id, admin);
  const [so] = await sellerOrdersOf(order.id);
  await confirmSellerOrder(s.actor, so.id);
  const pk = await requestCarrierPickup(s.actor, so.id, { carrierCode: 'mock' });
  await db.update(shipments).set({ carrierCode: 'bosta', carrierShipmentId: bostaId }).where(eq(shipments.id, pk.shipmentId));
  return { shipmentId: pk.shipmentId, sellerOrderId: so.id };
}

const nowTs = () => String(Math.floor(Date.now() / 1000));
function deliver(body: object, opts: { ts?: string; secret?: string } = {}) {
  const raw = JSON.stringify(body);
  const ts = opts.ts ?? nowTs();
  const signature = createHmac('sha256', opts.secret ?? SECRET).update(`${ts}.${raw}`).digest('hex');
  return handleShippingWebhook('bosta', { signature, timestamp: ts }, raw);
}
const eventsFor = (eventId: string) =>
  db.select().from(providerEvents).where(and(eq(providerEvents.provider, 'shipping-bosta'), eq(providerEvents.eventId, eventId)));

describe('Bosta webhook end to end', () => {
  it('refuses a wrong secret and a stale timestamp, and applies a signed, fresh state', async () => {
    const id = `bosta-${crypto.randomUUID()}`;
    const { shipmentId } = await bostaShipment(id);

    expect((await deliver({ _id: id, state: { value: 'PICKED_UP' }, webhookId: `w-${id}-a` }, { secret: 'other' })).httpStatus).toBe(401);
    const stale = String(Math.floor(Date.now() / 1000) - 3600);
    expect((await deliver({ _id: id, state: { value: 'PICKED_UP' }, webhookId: `w-${id}-a` }, { ts: stale })).status).toBe('REJECTED_STALE');
    expect(await eventsFor(`w-${id}-a`)).toHaveLength(0); // a refused delivery leaves no trace that would block the real one

    const r = await deliver({ _id: id, state: { value: 'PICKED_UP' }, webhookId: `w-${id}-a` });
    expect(r).toEqual({ httpStatus: 200, status: 'APPLIED' });
    const [sh] = await db.select().from(shipments).where(eq(shipments.id, shipmentId));
    expect(sh.status).toBe('IN_TRANSIT');
  });

  it('applies a webhookId once: a replay, even with a changed body, is acknowledged and not re-applied', async () => {
    const id = `bosta-${crypto.randomUUID()}`;
    const { shipmentId } = await bostaShipment(id);
    const wid = `w-${id}-b`;

    expect((await deliver({ _id: id, state: { value: 'IN_TRANSIT' }, webhookId: wid })).status).toBe('APPLIED');
    const before = await db.select().from(trackingEvents).where(eq(trackingEvents.shipmentId, shipmentId));

    expect(await deliver({ _id: id, state: { value: 'IN_TRANSIT' }, webhookId: wid })).toEqual({ httpStatus: 200, status: 'DUPLICATE' });
    expect((await deliver({ _id: id, state: { value: 'DELIVERED' }, webhookId: wid })).status).toBe('DUPLICATE');

    const after = await db.select().from(trackingEvents).where(eq(trackingEvents.shipmentId, shipmentId));
    expect(after).toHaveLength(before.length);
    const [sh] = await db.select().from(shipments).where(eq(shipments.id, shipmentId));
    expect(sh.status).toBe('IN_TRANSIT');
    expect(await eventsFor(wid)).toHaveLength(1);
  });

  it('keys a delivery without a webhookId on its body, so the same body twice is applied once', async () => {
    const id = `bosta-${crypto.randomUUID()}`;
    const { shipmentId } = await bostaShipment(id);
    const body = { _id: id, state: 'OUT_FOR_DELIVERY', updatedAt: new Date().toISOString() };

    expect((await deliver(body)).status).toBe('APPLIED');
    expect((await deliver(body)).status).toBe('DUPLICATE');
    const rows = await db.select().from(providerEvents)
      .where(and(eq(providerEvents.provider, 'shipping-bosta'), eq(providerEvents.bodySha256, createHash('sha256').update(JSON.stringify(body)).digest('hex'))));
    expect(rows).toHaveLength(1);
    const [sh] = await db.select().from(shipments).where(eq(shipments.id, shipmentId));
    expect(sh.status).toBe('IN_TRANSIT');
  });

  it('applies one of five identical deliveries that arrive together, and records it once', async () => {
    const id = `bosta-${crypto.randomUUID()}`;
    const { shipmentId, sellerOrderId } = await bostaShipment(id);
    const wid = `w-${id}-race`;
    const body = { _id: id, state: { value: 'IN_TRANSIT' }, webhookId: wid };

    const results = await Promise.all(Array.from({ length: 5 }, () => deliver(body)));
    expect(results.every((r) => r.httpStatus === 200)).toBe(true);
    expect(results.filter((r) => r.status === 'APPLIED')).toHaveLength(1);
    expect(results.filter((r) => r.status === 'DUPLICATE')).toHaveLength(4);

    expect(await eventsFor(wid)).toHaveLength(1);
    const transit = await db.select().from(trackingEvents)
      .where(and(eq(trackingEvents.shipmentId, shipmentId), eq(trackingEvents.status, 'IN_TRANSIT')));
    expect(transit).toHaveLength(1);
    const [so] = await db.select().from(sellerOrders).where(eq(sellerOrders.id, sellerOrderId));
    expect(so.status).toBe('SHIPPED');
  });
});
