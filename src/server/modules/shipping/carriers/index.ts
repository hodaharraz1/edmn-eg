import { BostaCarrier } from './bosta';
import { MockCarrier } from './mock';
import { CarrierError, type ShippingCarrier } from './types';

/**
 * Carrier registry. `manual` is NOT a carrier: it marks the pre-existing flow where
 * the seller types a carrier name + tracking number (no integration). Resolving a
 * carrier that is not configured fails closed with CARRIER_NOT_CONFIGURED (503).
 * New carriers (aramex, mobilers, J&T) register here with the same interface.
 */
const REGISTRY: Record<string, () => ShippingCarrier> = {
  mock: () => new MockCarrier(),
  bosta: () => new BostaCarrier(),
};

export const CARRIER_CODES = Object.keys(REGISTRY) as readonly string[];

export function resolveCarrier(code: string): ShippingCarrier {
  const make = REGISTRY[code];
  if (!make) throw new CarrierError(`شركة شحن غير معروفة: ${code}`, 'CARRIER_NOT_CONFIGURED', 400);
  const carrier = make();
  if (!carrier.isConfigured()) throw new CarrierError(`شركة الشحن ${carrier.displayNameAr} غير مفعّلة`, 'CARRIER_NOT_CONFIGURED', 503);
  return carrier;
}

/** Like resolveCarrier but returns null instead of throwing — for listing what's usable. */
export function carrierIfConfigured(code: string): ShippingCarrier | null {
  const make = REGISTRY[code];
  if (!make) return null;
  const carrier = make();
  return carrier.isConfigured() ? carrier : null;
}

export function listConfiguredCarriers(): ShippingCarrier[] {
  return CARRIER_CODES.map((c) => carrierIfConfigured(c)).filter((c): c is ShippingCarrier => !!c);
}

export { CarrierError } from './types';
export type {
  CarrierStatusEvent,
  CarrierTrackingEvent,
  CreateShipmentInput,
  CreateShipmentResult,
  ShipmentRateInput,
  ShipmentRateQuote,
  ShipmentStatus,
  ShippingCarrier,
} from './types';
export { SHIPMENT_STATUS_AR } from './types';
