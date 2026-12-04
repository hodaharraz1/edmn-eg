import { and, desc, eq, inArray } from 'drizzle-orm';
import { RotateCcw } from 'lucide-react';
import { reorderAction } from '@/app/_actions/account';
import { db } from '@/server/db/client';
import { orderItems, orders, sellerOrders } from '@/server/db/schema';
import { requireUser } from '@/server/web/session';
import { formatDate } from '@/lib/format';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { EmptyState } from '@/ui/feedback';
import { LinkButton } from '@/ui/button';

export const metadata = { title: 'إعادة الطلب' };

/**
 * PKG-WEB-PARITY-01 row 20: إعادة الطلب — mirrors the app's ReorderScreen (/reorder): delivered
 * orders with an «اطلب تاني» button that re-adds every item to the cart. Items that became
 * unavailable are reported, never silently swapped (same rule as the app).
 */
export default async function ReorderPage() {
  const user = await requireUser('/account/reorder');
  const done = await db
    .select({ id: orders.id, number: orders.number, placedAt: orders.placedAt })
    .from(orders)
    .innerJoin(sellerOrders, eq(sellerOrders.orderId, orders.id))
    .where(and(eq(orders.customerId, user.id), inArray(sellerOrders.status, ['DELIVERED', 'COMPLETED'])))
    .groupBy(orders.id, orders.number, orders.placedAt)
    .orderBy(desc(orders.placedAt))
    .limit(50);
  const orderIds = done.map((o) => o.id);
  const items = orderIds.length
    ? await db
        .select({ orderId: sellerOrders.orderId, title: orderItems.titleSnapshot })
        .from(orderItems)
        .innerJoin(sellerOrders, eq(sellerOrders.id, orderItems.sellerOrderId))
        .where(inArray(sellerOrders.orderId, orderIds))
    : [];
  return (
    <div className="space-y-4">
      <PageHeader title="إعادة الطلب" description="اطلب نفس المنتجات تاني بضغطة واحدة. اللي مش متاح دلوقتي هنقولك عليه." />
      {done.length === 0 ? (
        <EmptyState icon={RotateCcw} title="مفيش طلبات اتسلّمت لسه" description="أول ما يتسلّم طلب هتقدر تطلبه تاني من هنا." action={<LinkButton href="/">شوف المنتجات</LinkButton>} />
      ) : (
        <ul className="space-y-2">
          {done.map((o) => {
            const titles = items.filter((i) => i.orderId === o.id).map((i) => i.title);
            return (
              <li key={o.id} className="card space-y-2 p-4">
                <div className="flex items-center justify-between gap-2 text-sm">
                  <span className="font-bold text-brand-950" dir="ltr">#{o.number}</span>
                  <span className="text-xs text-muted">{formatDate(o.placedAt)}</span>
                </div>
                <p className="text-xs text-muted">{titles.slice(0, 3).join('، ')}{titles.length > 3 ? ` و${titles.length - 3} منتجات تانية` : ''}</p>
                <ActionForm action={reorderAction}>
                  <input type="hidden" name="orderId" value={o.id} />
                  <SubmitButton variant="secondary" size="sm" pendingText="بنضيف للسلة…">اطلب تاني</SubmitButton>
                </ActionForm>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
