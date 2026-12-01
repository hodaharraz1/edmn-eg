import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import {
  CarrierError,
  type CarrierStatusEvent,
  type CarrierTrackingEvent,
  type CreateShipmentInput,
  type CreateShipmentResult,
  type ShipmentRateInput,
  type ShipmentRateQuote,
  type ShipmentStatus,
  type ShippingCarrier,
} from './types';

/**
 * Mock carrier for staging and tests. Enabled ONLY with SHIPPING_MOCK_ENABLED=true —
 * never on by default, and refused when EDMN_ENVIRONMENT=production.
 *
 * Deterministic: ids and tracking numbers derive from the seller_order id so tests
 * can assert exact values. The simulated stage progression is driven by track():
 * each poll advances the shipment one stage along CREATED → SHIPPED → IN_TRANSIT →
 * DELIVERED (no time-based randomness, so tests are stable).
 */
const MOCK_STAGES: ShipmentStatus[] = ['CREATED', 'SHIPPED', 'IN_TRANSIT', 'DELIVERED'];

/** Raw status codes the mock emits — exercises the same mapping table shape as a real carrier. */
const MOCK_RAW: Record<ShipmentStatus, string> = {
  CREATED: 'MOCK_RECEIVED',
  SHIPPED: 'MOCK_PICKED_UP',
  IN_TRANSIT: 'MOCK_IN_TRANSIT',
  DELIVERED: 'MOCK_DELIVERED',
  FAILED: 'MOCK_FAILED',
  EXCEPTION: 'MOCK_EXCEPTION',
  RETURNED_TO_SELLER: 'MOCK_RETURNED',
  LOST: 'MOCK_LOST',
};

const STATUS_BY_RAW = new Map<string, ShipmentStatus>(Object.entries(MOCK_RAW).map(([s, raw]) => [raw, s as ShipmentStatus]));

export class MockCarrier implements ShippingCarrier {
  readonly code = 'mock';
  readonly displayNameAr = 'شركة شحن تجريبية';

  constructor(
    private readonly env: { SHIPPING_MOCK_ENABLED?: string; EDMN_ENVIRONMENT?: string; SHIPPING_MOCK_WEBHOOK_SECRET?: string } = process.env as { SHIPPING_MOCK_ENABLED?: string; EDMN_ENVIRONMENT?: string; SHIPPING_MOCK_WEBHOOK_SECRET?: string },
  ) {}

  isConfigured(): boolean {
    return this.env.SHIPPING_MOCK_ENABLED === 'true' && this.env.EDMN_ENVIRONMENT !== 'production';
  }

  private assertConfigured() {
    if (!this.isConfigured()) throw new CarrierError('الناقل التجريبي غير مفعّل (SHIPPING_MOCK_ENABLED)', 'CARRIER_NOT_CONFIGURED', 503);
  }

  private carrierId(sellerOrderId: string) {
    return `mock-${createHash('sha256').update(sellerOrderId).digest('hex').slice(0, 16)}`;
  }

  async quote(input: ShipmentRateInput): Promise<ShipmentRateQuote> {
    this.assertConfigured();
    // Deterministic flat quote: 4500 piastres + 5 piastres/gram over 1kg + 10% COD fee.
    const pricePiastres = 4500 + Math.max(0, input.weightGrams - 1000) * 0.005 + Math.round(input.codPiastres * 0.01);
    return { carrierCode: this.code, carrierNameAr: this.displayNameAr, pricePiastres: Math.round(pricePiastres), currency: 'EGP', estimatedDays: { min: 1, max: 3 } };
  }

  async createShipment(input: CreateShipmentInput): Promise<CreateShipmentResult> {
    this.assertConfigured();
    const carrierShipmentId = this.carrierId(input.sellerOrderId);
    return {
      carrierCode: this.code,
      carrierShipmentId,
      trackingNumber: carrierShipmentId.toUpperCase(),
      waybillPdf: null, // the server generates the waybill PDF itself (same renderer as receipts)
    };
  }

  async cancelShipment(carrierShipmentId: string) {
    this.assertConfigured();
    return carrierShipmentId.startsWith('mock-') ? { cancelled: true } : { cancelled: false, detail: 'شحنة غير معروفة' };
  }

  async track(carrierShipmentId: string): Promise<CarrierTrackingEvent[]> {
    this.assertConfigured();
    if (!carrierShipmentId.startsWith('mock-')) throw new CarrierError('شحنة غير معروفة', 'CARRIER_BAD_RESPONSE', 404);
    // Report the full happy-path progression as history; tests pick the tail.
    const now = Date.now();
    return MOCK_STAGES.map((status, i) => ({
      status,
      rawStatus: MOCK_RAW[status],
      description: `Mock stage ${status}`,
      occurredAt: new Date(now - (MOCK_STAGES.length - 1 - i) * 60_000),
    }));
  }

  verifyWebhook(rawBody: string, headers: { signature?: string | null; timestamp?: string | null }): boolean {
    this.assertConfigured();
    const secret = this.env.SHIPPING_MOCK_WEBHOOK_SECRET;
    if (!secret) return false; // fail closed
    const expected = createHmac('sha256', secret).update(`${headers.timestamp ?? ''}.${rawBody}`).digest('hex');
    const a = Buffer.from(headers.signature ?? '', 'utf8');
    const b = Buffer.from(expected, 'utf8');
    return a.length === b.length && timingSafeEqual(a, b);
  }

  parseWebhook(rawBody: string): CarrierStatusEvent | null {
    let body: Record<string, unknown>;
    try {
      body = JSON.parse(rawBody);
    } catch {
      return null;
    }
    const carrierShipmentId = typeof body.shipmentId === 'string' ? body.shipmentId : '';
    const rawStatus = typeof body.status === 'string' ? body.status : '';
    if (!carrierShipmentId || !rawStatus) return null;
    return {
      carrierShipmentId,
      trackingNumber: typeof body.trackingNumber === 'string' ? body.trackingNumber : undefined,
      rawStatus,
      status: this.mapStatus(rawStatus),
      occurredAt: typeof body.occurredAt === 'string' && !Number.isNaN(Date.parse(body.occurredAt)) ? new Date(body.occurredAt) : null,
      codCollectedPiastres: typeof body.codCollectedPiastres === 'number' ? Math.round(body.codCollectedPiastres) : null,
      eventId: typeof body.eventId === 'string' ? body.eventId : undefined,
    };
  }

  mapStatus(rawStatus: string): ShipmentStatus | null {
    return STATUS_BY_RAW.get(rawStatus) ?? null;
  }
}
