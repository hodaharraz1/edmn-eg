import { History } from 'lucide-react';
import { myRecentlyViewed } from '@/server/modules/mobile/recently-viewed';
import { productsByIds } from '@/server/modules/catalog/search';
import { requireCustomer } from '@/server/web/session';
import { Cards } from '@/app/_components/product-bits';
import { LinkButton } from '@/ui/button';
import { ProductGrid } from '@/ui/commerce';
import { PageHeader } from '@/ui/data';
import { EmptyState } from '@/ui/feedback';

export const metadata = { title: 'شوفتها مؤخراً' };

/**
 * PKG-WEB-PARITY-01 row 17: «شوفتها مؤخراً» — the same list the app's RecentlyViewedScreen shows
 * (last 20 opened products, newest first, products hidden later drop out). Read-only like the app.
 */
export default async function RecentlyViewedPage() {
  const actor = await requireCustomer('/account/recently-viewed');
  const { productIds } = await myRecentlyViewed(actor);
  const items = await productsByIds(productIds);
  return (
    <div>
      <PageHeader title="شوفتها مؤخراً" description="آخر ٢٠ منتج فتحتهم. المنتجات غير المتاحة دلوقتي مش بتظهر هنا." />
      {items.length ? (
        <ProductGrid className="xl:grid-cols-4"><Cards items={items} back="/account/recently-viewed" /></ProductGrid>
      ) : (
        <EmptyState icon={History} title="لسه مفيش منتجات شفتها" action={<LinkButton href="/">شوف المنتجات</LinkButton>} />
      )}
    </div>
  );
}
