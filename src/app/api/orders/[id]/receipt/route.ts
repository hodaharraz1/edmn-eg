import { customerActor } from '@/server/auth/actors';
import { hit } from '@/server/auth/rate-limit';
import { clientIp } from '@/server/web/client-ip';
import { ensureOrderReceipt } from '@/server/modules/shipping/receipts';
import { readPrivateFile } from '@/server/storage/access';
import { getWebSession, requestMeta } from '@/server/web/session';

/** PKG-SHIPPING-01: web «تحميل الإيصال» — order owner only here; uniform 404 otherwise. */
export async function GET(req: Request, ctx: RouteContext<'/api/orders/[id]/receipt'>) {
  const ok = await hit(`receipt:ip:${clientIp(req.headers) ?? 'unknown'}`, 30, 60);
  if (!ok) return new Response('Too many requests', { status: 429, headers: { 'cache-control': 'no-store', 'retry-after': '60' } });
  const { id } = await ctx.params;
  const web = await getWebSession();
  if (!web) return new Response('Not found', { status: 404, headers: { 'cache-control': 'no-store' } });
  const actor = customerActor(web.user.id, await requestMeta());
  try {
    const { fileId } = await ensureOrderReceipt(actor, id);
    const res = await readPrivateFile(actor, fileId);
    if (!res) throw new Error('missing');
    return new Response(new Uint8Array(res.data), {
      headers: {
        'content-type': 'application/pdf',
        'content-disposition': `attachment; filename="receipt-${id}.pdf"`,
        'cache-control': 'private, no-store',
        'x-content-type-options': 'nosniff',
      },
    });
  } catch {
    return new Response('Not found', { status: 404, headers: { 'cache-control': 'no-store' } });
  }
}
