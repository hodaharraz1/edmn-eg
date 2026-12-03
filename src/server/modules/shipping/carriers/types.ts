import type { SHIPMENT_STATUSES } from '@/domain/machines';

/**
 * PKG-SHIPPING-01 — carrier integration contract.
 *
 * One interface, three implementations planned by the spec: a mock (staging/tests,
 * SHIPPING_MOCK_ENABLED=true only), bosta (first real carrier, env-key gated, fail
 * closed), and future carriers (aramex, mobilers, J&T) that plug in with the same
 * shape. Manual shipping (seller types a carrier name + tracking number) does NOT
 * go through this interface — it stays in fulfilment.saveShipment as before.
 *
 * Fail-closed contract: a carrier that is not configured (missing env keys) throws
 * CARRIER_NOT_CONFIGURED at resolve time and its webhook endpoint answers 503.
 * Nothing here moves money: carrier-reported COD collection is recorded as
 * EVIDENCE for the existing staff-reviewed settlement, never as a settlement.
 */

export type ShipmentStatus = (typeof SHIPMENT_STATUSES)[number];

/** Arabic status labels shown to customers (tracking timeline) — spec mapping table. */
export const SHIPMENT_STATUS_AR: Record<ShipmentStatus, string> = {
  CREATED: 'تم الاستلام',
  SHIPPED: 'اتشحن',
  IN_TRANSIT: 'في الطريق',
  DELIVERED: 'اتسلم',
  FAILED: 'فشل التوصيل',
  EXCEPTION: 'مشكلة في الشحن',
  RETURNED_TO_SELLER: 'مرتجع',
  LOST: 'فقدت الشحنة',
};

/** Canonical webhook event: a carrier tells us a shipment moved. */
export interface CarrierStatusEvent {
  /** Carrier's own shipment id (matches CreateShipmentResult.carrierShipmentId). */
  carrierShipmentId: string;
  /** Carrier's tracking number (may equal our trackingNumber). */
  trackingNumber?: string;
  /** Raw carrier status code/name as received — stored for audit. */
  rawStatus: string;
  /** Mapped canonical status; null when the carrier status is unknown to us. */
  status: ShipmentStatus | null;
  /** When the event happened at the carrier; null when not provided. */
  occurredAt: Date | null;
  /** Carrier-reported COD collection (piastres). EVIDENCE ONLY — staff review settles. */
  codCollectedPiastres?: number | null;
  /** Carrier event id for idempotency; falls back to a hash of the payload when absent. */
  eventId?: string;
}

export interface ShipmentRateInput {
  /** Drop-off governorate/city (seller's). */
  fromGovernorate: string;
  fromCity: string;
  toGovernorate: string;
  toCity: string;
  /** Total weight in grams (best estimate from the order). */
  weightGrams: number;
  /** Cash to collect from the customer on delivery, piastres; 0 when prepaid. */
  codPiastres: number;
}

export interface ShipmentRateQuote {
  carrierCode: string;
  carrierNameAr: string;
  pricePiastres: number;
  currency: 'EGP';
  estimatedDays: { min: number; max: number } | null;
}

export interface CreateShipmentInput {
  /** Our seller_order id — sent to the carrier as the reference. */
  sellerOrderId: string;
  orderNumber: string;
  fromAddress: { governorate: string; city: string; addressLine: string; contactName: string; phone: string };
  toAddress: { governorate: string; city: string; addressLine: string; contactName: string; phone: string };
  weightGrams: number;
  codPiastres: number;
  note?: string;
}

export interface CreateShipmentResult {
  carrierCode: string;
  carrierShipmentId: string;
  trackingNumber: string;
  /** Waybill PDF bytes when the carrier returns a label; null when unsupported. */
  waybillPdf?: Buffer | null;
}

export interface CarrierTrackingEvent {
  status: ShipmentStatus | null;
  rawStatus: string;
  description: string;
  occurredAt: Date | null;
}

export interface ShippingCarrier {
  /** Short code stored on shipments.carrierCode ('mock', 'bosta'). */
  readonly code: string;
  /** Arabic display name (شركة الشحن) stored on shipments.carrierName. */
  readonly displayNameAr: string;
  /** True when the carrier is configured (keys present) and usable. */
  isConfigured(): boolean;
  quote(input: ShipmentRateInput): Promise<ShipmentRateQuote>;
  createShipment(input: CreateShipmentInput): Promise<CreateShipmentResult>;
  cancelShipment(carrierShipmentId: string): Promise<{ cancelled: boolean; detail?: string }>;
  track(carrierShipmentId: string): Promise<CarrierTrackingEvent[]>;
  /**
   * Verify a webhook delivery's authenticity. Receives the raw body and the
   * headers that matter. Returns false to reject (401).
   */
  verifyWebhook(rawBody: string, headers: { signature?: string | null; timestamp?: string | null }): boolean;
  /** Map a verified webhook payload to a canonical event; null when not actionable. */
  parseWebhook(rawBody: string): CarrierStatusEvent | null;
  /** Map a carrier status string to our canonical status; null when unknown. */
  mapStatus(rawStatus: string): ShipmentStatus | null;
}

export class CarrierError extends Error {
  constructor(
    message: string,
    readonly code: 'CARRIER_NOT_CONFIGURED' | 'CARRIER_UPSTREAM' | 'CARRIER_BAD_RESPONSE',
    readonly httpStatus = 502,
  ) {
    super(message);
  }
}
