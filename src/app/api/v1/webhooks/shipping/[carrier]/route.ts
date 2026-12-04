import { hit } from '@/server/auth/rate-limit';
import { handleShippingWebhook } from '@/server/modules/shipping/webhooks';
import { clientIp } from '@/server/web/client-ip';

/**
 * Carrier status webhook (POST /api/v1/webhooks/shipping/:carrier).
 * Unauthenticated surface: rate-limited before the body is read, 64KB cap,
 * signature + freshness enforced in the handler. Fail closed (503) until the
 * carrier is configured. Evidence-only for unknown/out-of-order updates.
 */
export async function POST(req: Request, ctx: { params: Promise<{ carrier: string }> }) {
  if (!(await hit(`webhook:shipping:${clientIp(req.headers) ?? 'unknown'}`, 300, 60))) {
    return Response.json({ status: 'RATE_LIMITED' }, { status: 429, headers: { 'cache-control': 'no-store', 'retry-after': '60' } });
  }
  const { carrier } = await ctx.params;
  const raw = await req.text();
  if (raw.length > 64 * 1024) return Response.json({ status: 'BAD_REQUEST' }, { status: 413 });
  const res = await handleShippingWebhook(carrier, { signature: req.headers.get('x-edmn-signature'), timestamp: req.headers.get('x-edmn-timestamp') }, raw);
  return Response.json({ status: res.status }, { status: res.httpStatus, headers: { 'cache-control': 'no-store' } });
}
