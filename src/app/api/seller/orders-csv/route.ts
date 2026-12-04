import { NextResponse } from 'next/server';
import { isDomainError } from '@/server/core/errors';
import { resolvePeriod, sellerOrdersCsv } from '@/server/modules/sellers/dashboard';
import { requireSellerActor } from '@/server/web/session';

/**
 * PKG-QA-SELLERSTATS-01: seller orders CSV for the period (web download). No buyer personal data
 * in the file; the service re-checks that the actor belongs to the store.
 */
export async function GET(req: Request) {
  const actor = await requireSellerActor('/seller');
  const url = new URL(req.url);
  try {
    const period = resolvePeriod(url.searchParams.get('range') ?? '30d', url.searchParams.get('from'), url.searchParams.get('to'));
    const csv = await sellerOrdersCsv(actor, null, period);
    return new NextResponse(csv, {
      headers: { 'content-type': 'text/csv; charset=utf-8', 'content-disposition': `attachment; filename="edmn-orders-${period.key}.csv"`, 'cache-control': 'no-store' },
    });
  } catch (e) {
    if (isDomainError(e)) return NextResponse.json({ error: e.message }, { status: 403 });
    throw e;
  }
}
