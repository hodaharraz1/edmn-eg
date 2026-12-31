import { createHmac } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { BostaCarrier } from '@/server/modules/shipping/carriers/bosta';

/**
 * Bosta's own half of the carrier webhook: the signature it must carry and the body it must parse. The shared handler
 * (timestamp window, idempotency, machine walk) is covered against the mock carrier in tests/integration/shipping.test.ts
 * and against Bosta end to end in tests/integration/bosta-webhook.test.ts; nothing here makes a network call.
 */
const SECRET = 'test-bosta-webhook-secret';
const carrier = new BostaCarrier({ BOSTA_API_KEY: 'test-key', BOSTA_WEBHOOK_SECRET: SECRET });
const sign = (body: string, ts: string, secret = SECRET) => createHmac('sha256', secret).update(`${ts}.${body}`).digest('hex');

describe('Bosta webhook signature', () => {
  const body = JSON.stringify({ _id: 'b-1', state: { value: 'DELIVERED' }, webhookId: 'w-1' });
  const ts = '1798380000';

  it('accepts the HMAC-SHA256 of "timestamp.body" under the configured secret', () => {
    expect(carrier.verifyWebhook(body, { signature: sign(body, ts), timestamp: ts })).toBe(true);
  });

  it('refuses another secret, another timestamp, a changed body, and a missing signature', () => {
    expect(carrier.verifyWebhook(body, { signature: sign(body, ts, 'other-secret'), timestamp: ts })).toBe(false);
    expect(carrier.verifyWebhook(body, { signature: sign(body, ts), timestamp: '1798380001' })).toBe(false);
    expect(carrier.verifyWebhook(body.replace('DELIVERED', 'RETURNED'), { signature: sign(body, ts), timestamp: ts })).toBe(false);
    expect(carrier.verifyWebhook(body, { signature: null, timestamp: ts })).toBe(false);
    expect(carrier.verifyWebhook(body, { signature: sign(body, ts).slice(0, 40), timestamp: ts })).toBe(false);
  });

  it('accepts nothing when no secret is configured, even a body signed with an empty secret', () => {
    const unsigned = new BostaCarrier({ BOSTA_API_KEY: 'test-key' });
    expect(unsigned.verifyWebhook(body, { signature: sign(body, ts, ''), timestamp: ts })).toBe(false);
  });

  it('is not configured without an API key, so the endpoint answers 503 before any signature is read', () => {
    expect(new BostaCarrier({ BOSTA_WEBHOOK_SECRET: SECRET }).isConfigured()).toBe(false);
    expect(carrier.isConfigured()).toBe(true);
  });
});

describe('Bosta webhook body', () => {
  it('reads the id, the state object, the tracking number, the event id and the collected COD in piastres', () => {
    const ev = carrier.parseWebhook(JSON.stringify({
      _id: 'b-42',
      trackingNumber: 7712345,
      state: { value: 'DELIVERED' },
      updatedAt: '2026-12-27T10:00:00.000Z',
      cod: 1250.5,
      webhookId: 'w-42',
    }));
    expect(ev).toEqual({
      carrierShipmentId: 'b-42',
      trackingNumber: '7712345',
      rawStatus: 'DELIVERED',
      status: 'DELIVERED',
      occurredAt: new Date('2026-12-27T10:00:00.000Z'),
      codCollectedPiastres: 125050,
      eventId: 'w-42',
    });
  });

  it('takes deliveryId when _id is absent and a plain string state', () => {
    const ev = carrier.parseWebhook(JSON.stringify({ deliveryId: 'd-7', state: 'OUT_FOR_DELIVERY' }));
    expect(ev?.carrierShipmentId).toBe('d-7');
    expect(ev?.status).toBe('IN_TRANSIT');
    expect(ev?.eventId).toBeUndefined(); // the handler then keys idempotency on the body's hash
    expect(ev?.occurredAt).toBeNull();
    expect(ev?.codCollectedPiastres).toBeNull();
  });

  it('keeps an unknown state as raw text with no canonical status, so it is recorded and never applied', () => {
    const ev = carrier.parseWebhook(JSON.stringify({ _id: 'b-1', state: { value: 'SOMETHING_NEW' } }));
    expect(ev?.rawStatus).toBe('SOMETHING_NEW');
    expect(ev?.status).toBeNull();
  });

  it('returns nothing for a body that is not JSON, has no shipment id, or has no state', () => {
    expect(carrier.parseWebhook('{not json')).toBeNull();
    expect(carrier.parseWebhook(JSON.stringify({ state: { value: 'DELIVERED' } }))).toBeNull();
    expect(carrier.parseWebhook(JSON.stringify({ _id: 'b-1' }))).toBeNull();
    expect(carrier.parseWebhook(JSON.stringify({ _id: 'b-1', state: { value: 42 } }))).toBeNull();
  });

  it('ignores an updatedAt that is not a date', () => {
    expect(carrier.parseWebhook(JSON.stringify({ _id: 'b-1', state: 'DELIVERED', updatedAt: 'yesterday' }))?.occurredAt).toBeNull();
  });

  it('maps states case-insensitively and ignores surrounding spaces', () => {
    expect(carrier.mapStatus(' delivered ')).toBe('DELIVERED');
    expect(carrier.mapStatus('returned_to_sender')).toBe('RETURNED_TO_SELLER');
    expect(carrier.mapStatus('')).toBeNull();
  });
});
