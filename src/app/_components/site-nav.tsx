'use client';

import { usePathname } from 'next/navigation';
import type { ReactNode } from 'react';
import Link from '@/ui/link';
import { cn } from '@/lib/cn';
import { NAV_LINK, NAV_LINK_ACTIVE as ACTIVE } from './nav-styles';

/** Primary navigation of the public site. The active item follows the current route (also for nested pages). */
export function SiteNav({ productsMenu, signedIn = false }: { productsMenu: ReactNode; signedIn?: boolean }) {
  const path = usePathname();
  // `wide`: shown from xl up. At 1024px the full list ran under «التوصيل إلى» and «المساعدة» took its clicks; these two
  // links are also in the footer, so the narrow desktop keeps the rest.
  const item = (href: string, label: string, match: (p: string) => boolean, wide = false) => {
    const on = match(path);
    return (
      <Link key={href} href={href} aria-current={on ? 'page' : undefined} className={cn(NAV_LINK, on && ACTIVE, wide && 'hidden xl:inline-flex')}>
        {label}
      </Link>
    );
  };
  return (
    <nav aria-label="التنقل الرئيسي" className="hidden items-center gap-0.5 text-sm font-semibold [grid-area:nav] lg:flex lg:justify-self-center">
      {item('/', 'الرئيسية', (p) => p === '/')}
      {productsMenu}
      {item('/stores', 'المتاجر', (p) => p.startsWith('/stores') || p.startsWith('/store/'))}
      {item('/used', 'المستعمل المضمون', (p) => p.startsWith('/used') || p.startsWith('/passport'))}
      {item('/protected-deal', 'كيف يعمل الضمان؟', (p) => p.startsWith('/protected-deal'), true)}
      {item('/seller', 'مركز البائع', (p) => p.startsWith('/sell'))}
      {/* PKG-WEB-APPLOOK-01: the app's المحفظة / طلباتي tabs join the top list on desktop. */}
      {signedIn && item('/account/wallet', 'المحفظة', (p) => p.startsWith('/account/wallet'))}
      {signedIn && item('/account/orders', 'طلباتي', (p) => p.startsWith('/account/orders'))}
      {item('/contact', 'المساعدة', (p) => p.startsWith('/contact') || p.startsWith('/legal'), true)}
    </nav>
  );
}
