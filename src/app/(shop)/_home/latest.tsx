import type { CardProduct } from '@/ui/commerce';
import { Cards } from '@/app/_components/product-bits';
import { SectionHeading } from './hero';

/** «أحدث المنتجات»: the app's latest-products grid — same cards, see-all to the newest-first search. */
export function LatestProducts({ products }: { products: CardProduct[] }) {
  if (!products.length) return null;
  return (
    <section aria-labelledby="home-latest" className="space-y-4">
      <SectionHeading id="home-latest" title="أحدث المنتجات" href="/search?sort=newest" hrefLabel="عرض المزيد" />
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 sm:gap-4 lg:grid-cols-5">
        <Cards items={products} back="/" />
      </div>
    </section>
  );
}
