import { createHash } from 'node:crypto';
import { and, eq } from 'drizzle-orm';
import { sellerOrderMachine, shipmentMachine, type SellerOrderStatus } from '@/domain/machines';
import type { StateMachine } from '@/domain/state-machine';
import { audit } from '@/server/audit/audit';
import { SYSTEM_ACTOR, type Actor } from '@/server/core/actor';
import { db, type DbOrTx } from '@/server/db/client';
import { orders, providerEvents, sellerOrders, shipments, trackingEvents } from '@/server/db/schema';
import { notify } from '@/server/modules/notifications/notify';
import { transition } from '@/server/modules/_shared';
import { recordDeliveryEvent } from '@/server/modules/commerce/fulfilment';
import { carrierIfConfigured, SHIPMENT_STATUS_AR, type CarrierStatusEvent } from './carriers';

/**
 * PKG-SHIPPING-01 — carrier status webhooks (POST /api/v1/webhooks/shipping/:carrier).
 *
 * Same discipline as payment webhooks:
 *  - fail closed: an unconfigured carrier answers 503 and accepts nothing
 *  - HMAC signature + fresh timestamp verified by the carrier implementation
 *  - idempotent: (provider, eventId) is unique; a duplicate delivery is acknowledged, not re-applied
 *  - the raw body is never stored (sha256 + a minimal summary only)
 *  - unknown carrier statuses / unknown shipments / out-of-order updates are RECORDED, never applied
 *  - state changes walk the EXISTING machines hop by hop (no skips); DELIVERED goes through
 *    recordDeliveryEvent(source CARRIER_INTEGRATION), which opens the buyer window the existing way
 *  - money: carrier-reported COD collection is recorded as EVIDENCE ONLY; settlement stays staff-reviewed
 */
export type ShippingWebhookStatus =
  | 'NOT_CONNECTED'
  | 'REJECTED_SIGNATURE'
  | 'REJECTED_STALE'
  | 'BAD_REQUEST'
  | 'DUPLICATE'
  | 'UNKNOWN_SHIPMENT'
  | 'UNKNOWN_STATUS'
  | 'NO_TRANSITION'
  | 'APPLIED';

export interface ShippingWebhookResult {
  httpStatus: number;
  status: ShippingWebhookStatus;
}

const TOLERANCE_MS = 5 * 60_000;

/** Breadth-first machine walk: the hop sequence from `from` to `to`, or null when unreachable. */
export function machinePath<S extends string>(machine: StateMachine<S>, from: S, to: S, maxHops = 6): S[] | null {
  if (from === to) return [];
  const queue: { at: S; path: S[] }[] = [{ at: from, path: [] }];
  const seen = new Set<S>([from]);
  while (queue.length) {
    const { at, path } = queue.shift()!;
    if (path.length >= maxHops) continue;
    for (const nxt of machine.next(at)) {
      if (seen.has(nxt)) continue;
      const p = [...path, nxt];
      if (nxt === to) return p;
      seen.add(nxt);
      queue.push({ at: nxt, path: p });
    }
  }
  return null;
}

async function applyCarrierEvent(tx: DbOrTx, actor: Actor, carrierCode: string, ev: CarrierStatusEvent): Promise<'UNKNOWN_SHIPMENT' | 'UNKNOWN_STATUS' | 'NO_TRANSITION' | 'APPLIED'> {
  if (!ev.status) return 'UNKNOWN_STATUS';
  const [s] = await tx
    .select()
    .from(shipments)
    .where(and(eq(shipments.carrierCode, carrierCode), eq(shipments.carrierShipmentId, ev.carrierShipmentId)))
    .for('update');
  if (!s) return 'UNKNOWN_SHIPMENT';
  if (s.status === ev.status) return 'APPLIED'; // same state, nothing to do (delivery of an already-known status)
  const path = machinePath(shipmentMachine, s.status, ev.status);
  if (!path || !path.length) return 'NO_TRANSITION';

  const [so] = await tx.select().from(sellerOrders).where(eq(sellerOrders.id, s.sellerOrderId)).for('update');
  if (!so) return 'UNKNOWN_SHIPMENT';
  const [o] = await tx.select({ number: orders.number, customerId: orders.customerId }).from(orders).where(eq(orders.id, so.orderId));

  let current = s.status;
  for (const hop of path) {
    await transition(tx, actor, shipmentMachine, s.id, current, hop, `webhook ${carrierCode}:${ev.rawStatus}`);
    await tx.update(shipments).set({ status: hop }).where(eq(shipments.id, s.id));
    await tx.insert(trackingEvents).values({
      shipmentId: s.id,
      status: hop,
      description: `${SHIPMENT_STATUS_AR[hop]} (تحديث ${carrierCode}${ev.codCollectedPiastres != null && hop === 'DELIVERED' ? ` — تحصيل ${ev.codCollectedPiastres} قرش` : ''})`,
      occurredAt: ev.occurredAt ?? undefined,
    });
    current = hop;
  }

  // The carrier flow can outrun the seller UI: when the shipment ships, walk the seller order to
  // SHIPPED as well so recordDeliveryEvent (which requires SHIPPED) and the buyer see one truth.
  if (current === 'SHIPPED' || current === 'IN_TRANSIT' || current === 'DELIVERED') {
    if (so.status !== 'SHIPPED' && !sellerOrderMachine.terminal.includes(so.status)) {
      const soPath = machinePath(sellerOrderMachine, so.status, 'SHIPPED');
      if (soPath) {
        let soCurrent = so.status as SellerOrderStatus;
        for (const hop of soPath) {
          await transition(tx, actor, sellerOrderMachine, so.id, soCurrent, hop, `carrier webhook ${carrierCode}`);
          await tx.update(sellerOrders).set(hop === 'SHIPPED' ? { status: hop, shippedAt: ev.occurredAt ?? new Date() } : { status: hop }).where(eq(sellerOrders.id, so.id));
          soCurrent = hop;
        }
      }
    }
  }

  await audit(tx, actor, {
    action: 'shipment.carrier_status_applied',
    entityType: 'shipment',
    entityId: s.id,
    newValues: { carrier: carrierCode, carrierShipmentId: ev.carrierShipmentId, rawStatus: ev.rawStatus, status: ev.status, hops: path, codCollectedPiastres: ev.codCollectedPiastres ?? null },
  });

  // Customer notification on every applied change (push + in-app via the shared pipeline).
  await notify(tx, {
    event: 'ORDER_SHIPMENT_UPDATE',
    userIds: [o.customerId],
    vars: { order: `${o.number}-${so.suffix}`, status: SHIPMENT_STATUS_AR[ev.status] },
    link: `/account/orders/${so.orderId}`,
    dedupeKey: `so:${so.id}:ship:${ev.status}:${ev.eventId ?? ev.rawStatus}`,
  });

  return 'APPLIED';
}

export async function handleShippingWebhook(
  carrierCode: string,
  headers: { signature?: string | null; timestamp?: string | null },
  rawBody: string,
  now = new Date(),
): Promise<ShippingWebhookResult> {
  if (!/^[a-z0-9-]{2,40}$/.test(carrierCode)) return { httpStatus: 400, status: 'BAD_REQUEST' };
  const carrier = carrierIfConfigured(carrierCode);
  if (!carrier) return { httpStatus: 503, status: 'NOT_CONNECTED' };

  const tsMs = Number(headers.timestamp ?? '') * 1000;
  if (!Number.isFinite(tsMs) || Math.abs(now.getTime() - tsMs) > TOLERANCE_MS) return { httpStatus: 400, status: 'REJECTED_STALE' };
  if (!carrier.verifyWebhook(rawBody, headers)) return { httpStatus: 401, status: 'REJECTED_SIGNATURE' };

  const ev = carrier.parseWebhook(rawBody);
  if (!ev) return { httpStatus: 400, status: 'BAD_REQUEST' };
  const eventId = (ev.eventId ?? createHash('sha256').update(rawBody).digest('hex')).slice(0, 200);
  const provider = `shipping-${carrier.code}`;

  // provider_events is append-only (no UPDATE), so the row is written ONCE, with its final outcome, in the same
  // transaction that applies the event. Idempotency: a cheap pre-check, plus the unique (provider, eventId) index as
  // the race-proof gate — a concurrent duplicate that slips past the pre-check rolls back its own application.
  const [seen] = await db.select({ id: providerEvents.id }).from(providerEvents).where(and(eq(providerEvents.provider, provider), eq(providerEvents.eventId, eventId)));
  if (seen) return { httpStatus: 200, status: 'DUPLICATE' };

  const DUP = Symbol('duplicate');
  let outcome: 'UNKNOWN_SHIPMENT' | 'UNKNOWN_STATUS' | 'NO_TRANSITION' | 'APPLIED' = 'APPLIED';
  let delivered: { sellerOrderId: string; tracking: string } | null = null;
  const record = (tx: DbOrTx, status: string) =>
    tx
      .insert(providerEvents)
      .values({
        provider,
        eventId,
        eventType: `shipment.${ev.status ?? 'unknown'}`,
        signatureValid: true,
        occurredAt: ev.occurredAt,
        bodySha256: createHash('sha256').update(rawBody).digest('hex'),
        payloadSummary: {
          carrierShipmentId: ev.carrierShipmentId.slice(0, 120),
          rawStatus: ev.rawStatus.slice(0, 80),
          status: ev.status,
          codCollectedPiastres: ev.codCollectedPiastres ?? null,
        },
        status,
      })
      .onConflictDoNothing()
      .returning({ id: providerEvents.id });
  try {
    await db.transaction(async (tx) => {
      let r: typeof outcome;
      try {
        // Savepoint: a failed application is rolled back on its own but the event is still recorded (evidence).
        r = await tx.transaction((sp) => applyCarrierEvent(sp, SYSTEM_ACTOR, carrier.code, ev));
      } catch {
        r = 'NO_TRANSITION';
      }
      if (r === 'APPLIED' && ev.status === 'DELIVERED') {
        const [s] = await tx.select({ sellerOrderId: shipments.sellerOrderId, tracking: shipments.trackingNumber }).from(shipments)
          .where(and(eq(shipments.carrierCode, carrier.code), eq(shipments.carrierShipmentId, ev.carrierShipmentId)));
        if (s) delivered = { sellerOrderId: s.sellerOrderId, tracking: s.tracking ?? ev.carrierShipmentId };
      }
      const inserted = await record(tx, r);
      if (!inserted.length) throw DUP;
      outcome = r;
    });
  } catch (e) {
    if (e === DUP) return { httpStatus: 200, status: 'DUPLICATE' };
    throw e;
  }

  // Authoritative delivery: opens the buyer window via the existing flow (own transaction, idempotent).
  if (outcome === 'APPLIED' && ev.status === 'DELIVERED' && delivered) {
    const d: { sellerOrderId: string; tracking: string } = delivered;
    try {
      await recordDeliveryEvent(SYSTEM_ACTOR, d.sellerOrderId, { reference: d.tracking, source: 'CARRIER_INTEGRATION' });
    } catch {
      // The seller order may already have a delivery event or be past SHIPPED (e.g. cancelled);
      // the shipment status is still the truth we applied above. Recorded in providerEvents already.
    }
  }

  return { httpStatus: 200, status: outcome };
}
