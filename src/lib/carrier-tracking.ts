/** Public carrier tracking pages (client-safe, no secrets). Unknown/manual carriers have none. */
export function carrierTrackingUrl(carrierCode: string | null | undefined, trackingNumber: string | null | undefined): string | null {
  if (!trackingNumber) return null;
  const n = encodeURIComponent(trackingNumber.trim());
  if (carrierCode === 'bosta') return `https://bosta.co/tracking-shipment/?lang=ar&track_id=${n}`;
  return null;
}
