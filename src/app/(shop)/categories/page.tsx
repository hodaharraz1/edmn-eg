import type { Metadata } from 'next';
import Link from '@/ui/link';
import * as Icons from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { db } from '@/server/db/client';
import { categoryTree } from '@/server/modules/catalog/taxonomy';
import { categoryImageSrc } from '@/lib/category-images';
import { Breadcrumbs, PageHeader } from '@/ui/data';

export const metadata: Metadata = { title: 'كل التصنيفات', description: 'تصفّح كل تصنيفات المنتجات على اضمن.', alternates: { canonical: '/categories' } };

export default async function CategoriesPage() {
  const tree = await categoryTree(db, { activeOnly: true });
  return (
    <div className="container-page py-6">
      <PageHeader breadcrumbs={<Breadcrumbs items={[{ label: 'الرئيسية', href: '/' }, { label: 'التصنيفات' }]} />} title="كل التصنيفات" />
      {/* PKG-WEB-APPLOOK-01: the app's categories screen — image cards (bundled photo or the icon
          tile, exactly like EdmnCategoryItem), the description under the name, and subcategories as
          image cards too, not text chips. Same links as before. */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 sm:gap-4 lg:grid-cols-4">
        {tree.filter((c) => !c.isProhibited).map((c) => {
          const Icon = ((c.icon && (Icons as unknown as Record<string, LucideIcon>)[c.icon]) || Icons.Tag) as LucideIcon;
          const photo = categoryImageSrc(c.slug);
          return (
            <section key={c.id} className="card overflow-hidden p-0">
              <Link href={`/category/${c.slug}`} className="group block">
                {photo ? (
                  <img src={photo} alt="" loading="lazy" className="aspect-[4/3] w-full object-cover" />
                ) : (
                  <span className="grid aspect-[4/3] w-full place-items-center bg-brand-50 text-brand-700">
                    <Icon className="size-10" aria-hidden />
                  </span>
                )}
                <span className="block px-3 pt-2 font-bold group-hover:text-brand-700">{c.nameAr}</span>
                {c.descriptionAr && <span className="mt-0.5 line-clamp-2 block px-3 text-xs text-muted">{c.descriptionAr}</span>}
              </Link>
              {c.children.length > 0 && (
                <ul className="grid grid-cols-3 gap-2 p-3">
                  {c.children.map((ch) => {
                    const chPhoto = categoryImageSrc(ch.slug);
                    const ChIcon = ((ch.icon && (Icons as unknown as Record<string, LucideIcon>)[ch.icon]) || Icons.Tag) as LucideIcon;
                    return (
                      <li key={ch.id}>
                        <Link href={`/category/${ch.slug}`} className="group block text-center">
                          {chPhoto ? (
                            <img src={chPhoto} alt="" loading="lazy" className="aspect-square w-full rounded-xl object-cover" />
                          ) : (
                            <span className="grid aspect-square w-full place-items-center rounded-xl bg-brand-50 text-brand-700 group-hover:bg-brand-100">
                              <ChIcon className="size-6" aria-hidden />
                            </span>
                          )}
                          <span className="mt-1 line-clamp-1 block text-xs font-semibold group-hover:text-brand-700">{ch.nameAr}</span>
                        </Link>
                      </li>
                    );
                  })}
                </ul>
              )}
            </section>
          );
        })}
      </div>
    </div>
  );
}
