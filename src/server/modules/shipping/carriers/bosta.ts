import { createHmac, timingSafeEqual } from 'node:crypto';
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
 * Bosta (بوسطة) — first real carrier. FAIL CLOSED: without BOSTA_API_KEY every
 * operation throws CARRIER_NOT_CONFIGURED and the webhook endpoint answers 503.
 *
 * API: REST v2 at BOSTA_BASE_URL (default https://app.bosta.co/api/v2), Bearer key.
 * The HTTP surface is isolated in `request()` and injectable for tests; no live
 * calls happen in the test suite.
 *
 * Webhooks: Bosta delivers delivery-status webhooks configured in their dashboard.
 * Their public webhook format is unsigned; we therefore verify an HMAC-SHA256 over
 * `${timestamp}.${rawBody}` with a secret we place in the webhook URL/headers
 * (BOSTA_WEBHOOK_SECRET) — the same pattern as payments webhooks. Absent secret →
 * nothing is accepted.
 */

/** Bosta delivery state codes → canonical statuses (spec mapping table). */
export const BOSTA_STATUS_MAP: Readonly<Record<string, ShipmentStatus>> = {
  // Created / picked up from the seller (تم الاستلام من البائع)
  ADDED: 'CREATED',
  RECEIVED_AT_HUB: 'CREATED',
  // On the way between hubs (في الطريق)
  PICKED_UP: 'IN_TRANSIT',
  IN_TRANSIT: 'IN_TRANSIT',
  RECEIVED_AT_SORTING_FACILITY: 'IN_TRANSIT',
  // Out for delivery (خرج للتوصيل) — still IN_TRANSIT canonically, with a distinct rawStatus
  OUT_FOR_DELIVERY: 'IN_TRANSIT',
  // Delivered (اتسلم)
  DELIVERED: 'DELIVERED',
  // Failed attempts (فشل التوصيل)
  DELIVERY_FAILED: 'FAILED',
  UNDELIVERABLE: 'FAILED',
  // Exceptions
  ON_HOLD: 'EXCEPTION',
  EXCEPTION: 'EXCEPTION',
  // Returned (مرتجع)
  RETURNED_TO_SENDER: 'RETURNED_TO_SELLER',
  RETURNED: 'RETURNED_TO_SELLER',
  // Lost
  LOST: 'LOST',
  CANCELLED: 'EXCEPTION',
};

const DEFAULT_BASE_URL = 'https://app.bosta.co/api/v2';
const TIMEOUT_MS = 15_000;

type FetchFn = (url: string, init: { method: string; headers: Record<string, string>; body?: string }) => Promise<{ status: number; json(): Promise<unknown> }>;

export class BostaCarrier implements ShippingCarrier {
  readonly code = 'bosta';
  readonly displayNameAr = 'بوسطة';

  constructor(
    private readonly env: {
      BOSTA_API_KEY?: string;
      BOSTA_BASE_URL?: string;
      BOSTA_WEBHOOK_SECRET?: string;
    } = process.env as { BOSTA_API_KEY?: string; BOSTA_BASE_URL?: string; BOSTA_WEBHOOK_SECRET?: string },
    private readonly http: FetchFn = async (url, init) => {
      const ctrl = new AbortController();
      const t = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
      try {
        const res = await fetch(url, { ...init, signal: ctrl.signal });
        return { status: res.status, json: () => res.json() as Promise<unknown> };
      } finally {
        clearTimeout(t);
      }
    },
  ) {}

  isConfigured(): boolean {
    return !!this.env.BOSTA_API_KEY;
  }

  private assertConfigured(): string {
    if (!this.env.BOSTA_API_KEY) throw new CarrierError('بوسطة غير مفعّلة: مفتاح API غير موجود (BOSTA_API_KEY)', 'CARRIER_NOT_CONFIGURED', 503);
    return this.env.BOSTA_API_KEY;
  }

  private baseUrl() {
    return (this.env.BOSTA_BASE_URL || DEFAULT_BASE_URL).replace(/\/+$/, '');
  }

  private async request<T>(method: string, path: string, body?: unknown): Promise<T> {
    const key = this.assertConfigured();
    let res: { status: number; json(): Promise<unknown> };
    try {
      res = await this.http(`${this.baseUrl()}${path}`, {
        method,
        headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', Accept: 'application/json' },
        body: body === undefined ? undefined : JSON.stringify(body),
      });
    } catch {
      throw new CarrierError('تعذر الوصول إلى بوسطة', 'CARRIER_UPSTREAM', 502);
    }
    if (res.status === 401 || res.status === 403) throw new CarrierError('بوسطة رفضت مفتاح API', 'CARRIER_NOT_CONFIGURED', 503);
    if (res.status < 200 || res.status >= 300) throw new CarrierError(`بوسطة ردت بخطأ ${res.status}`, 'CARRIER_UPSTREAM', 502);
    try {
      return (await res.json()) as T;
    } catch {
      throw new CarrierError('رد غير صالح من بوسطة', 'CARRIER_BAD_RESPONSE', 502);
    }
  }

  async quote(input: ShipmentRateInput): Promise<ShipmentRateQuote> {
    // Bosta prices deliveries per creation; a pricing list endpoint exists for zones.
    // We request the tariff for the destination city and fall back to a clear error.
    interface PricingResponse { list?: { price?: number; dropOffPrice?: number }[] }
    const data = await this.request<PricingResponse>('GET', `/pricing?city=${encodeURIComponent(input.toCity)}`);
    const price = data.list?.[0]?.dropOffPrice ?? data.list?.[0]?.price;
    if (typeof price !== 'number' || !Number.isFinite(price)) throw new CarrierError('لا يوجد سعر متاح من بوسطة لهذه الوجهة', 'CARRIER_BAD_RESPONSE', 502);
    const codFee = Math.round(input.codPiastres * 0.01);
    return { carrierCode: this.code, carrierNameAr: this.displayNameAr, pricePiastres: Math.round(price * 100) + codFee, currency: 'EGP', estimatedDays: { min: 1, max: 4 } };
  }

  async createShipment(input: CreateShipmentInput): Promise<CreateShipmentResult> {
    const cod = input.codPiastres > 0 ? { cod: input.codPiastres / 100 } : {};
    interface DeliveryResponse { _id?: string; trackingNumber?: string | number }
    const data = await this.request<DeliveryResponse>('POST', '/deliveries', {
      type: 10, // SEND
      specs: { size: 1, weight: Math.max(0.1, input.weightGrams / 1000) },
      notes: input.note ?? `طلب اضمن ${input.orderNumber}`,
      businessReference: input.sellerOrderId,
      receiver: {
        firstName: input.toAddress.contactName,
        phone: input.toAddress.phone,
        address: { city: input.toAddress.city, zone: input.toAddress.governorate, addressLine1: input.toAddress.addressLine },
      },
      pickupAddress: {
        city: input.fromAddress.city,
        zone: input.fromAddress.governorate,
        addressLine1: input.fromAddress.addressLine,
      },
      ...cod,
    });
    if (!data._id) throw new CarrierError('رد غير مكتمل من بوسطة (لا يوجد معرف شحنة)', 'CARRIER_BAD_RESPONSE', 502);
    return {
      carrierCode: this.code,
      carrierShipmentId: String(data._id),
      trackingNumber: data.trackingNumber != null ? String(data.trackingNumber) : String(data._id),
      waybillPdf: null,
    };
  }

  async cancelShipment(carrierShipmentId: string) {
    try {
      await this.request('DELETE', `/deliveries/${encodeURIComponent(carrierShipmentId)}`);
      return { cancelled: true };
    } catch (e) {
      if (e instanceof CarrierError && e.code === 'CARRIER_NOT_CONFIGURED') throw e;
      return { cancelled: false, detail: e instanceof Error ? e.message : 'خطأ غير معروف' };
    }
  }

  async track(carrierShipmentId: string): Promise<CarrierTrackingEvent[]> {
    interface TrackResponse { state?: { value?: string }; timeline?: { state?: string; timestamp?: string }[] }
    const data = await this.request<TrackResponse>('GET', `/deliveries/${encodeURIComponent(carrierShipmentId)}`);
    const events: CarrierTrackingEvent[] = [];
    for (const t of data.timeline ?? []) {
      const raw = typeof t.state === 'string' ? t.state : '';
      if (!raw) continue;
      events.push({ status: this.mapStatus(raw), rawStatus: raw, description: raw, occurredAt: t.timestamp && !Number.isNaN(Date.parse(t.timestamp)) ? new Date(t.timestamp) : null });
    }
    if (!events.length && data.state?.value) {
      events.push({ status: this.mapStatus(data.state.value), rawStatus: data.state.value, description: data.state.value, occurredAt: null });
    }
    return events;
  }

  verifyWebhook(rawBody: string, headers: { signature?: string | null; timestamp?: string | null }): boolean {
    if (!this.env.BOSTA_WEBHOOK_SECRET) return false; // fail closed: unsigned webhooks are not accepted
    const expected = createHmac('sha256', this.env.BOSTA_WEBHOOK_SECRET).update(`${headers.timestamp ?? ''}.${rawBody}`).digest('hex');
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
    const carrierShipmentId = typeof body._id === 'string' ? body._id : typeof body.deliveryId === 'string' ? body.deliveryId : '';
    const state = body.state;
    const rawStatus = typeof state === 'string' ? state : state && typeof state === 'object' && typeof (state as { value?: unknown }).value === 'string' ? ((state as { value: string }).value) : '';
    if (!carrierShipmentId || !rawStatus) return null;
    const cod = body.cod;
    return {
      carrierShipmentId,
      trackingNumber: typeof body.trackingNumber === 'string' || typeof body.trackingNumber === 'number' ? String(body.trackingNumber) : undefined,
      rawStatus,
      status: this.mapStatus(rawStatus),
      occurredAt: typeof body.updatedAt === 'string' && !Number.isNaN(Date.parse(body.updatedAt)) ? new Date(body.updatedAt) : null,
      codCollectedPiastres: typeof cod === 'number' ? Math.round(cod * 100) : null,
      eventId: typeof body.webhookId === 'string' ? body.webhookId : undefined,
    };
  }

  mapStatus(rawStatus: string): ShipmentStatus | null {
    return BOSTA_STATUS_MAP[rawStatus.trim().toUpperCase()] ?? null;
  }
}
