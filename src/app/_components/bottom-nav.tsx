'use client';

import { Home, LayoutGrid, ShoppingBag, ShoppingCart, Wallet } from 'lucide-react';
import Link from '@/ui/link';
import { usePathname } from 'next/navigation';
import { useEffect, useRef, useState } from 'react';
import { cn } from '@/lib/cn';

/**
 * PKG-WEB-APPLOOK-01: the mobile bottom bar mirrors the Customer App's floating nav exactly —
 * same five tabs in the app's order (الرئيسية، الأقسام، المحفظة، السلة، طلباتي), the same icons,
 * the cart-count badge, the frosted floating pill, the active tab as a Cobalt circle carrying a
 * lime icon (owner decision in PKG-THEME-01: lime on frosted white is 1.09:1), and the same
 * hide-on-scroll-down / show-on-scroll-up behaviour at the app's speed (EdmnMotion.normal =
 * 250 ms, ease-out-cubic). Mobile only: from lg up the header navigation takes over.
 */
const items = [
  { href: '/', label: 'الرئيسية', icon: Home, match: (p: string) => p === '/' },
  { href: '/categories', label: 'الأقسام', icon: LayoutGrid, match: (p: string) => p.startsWith('/categories') || p.startsWith('/category/') },
  { href: '/account/wallet', label: 'المحفظة', icon: Wallet, match: (p: string) => p.startsWith('/account/wallet') },
  { href: '/cart', label: 'السلة', icon: ShoppingCart, match: (p: string) => p.startsWith('/cart'), badge: true },
  { href: '/account/orders', label: 'طلباتي', icon: ShoppingBag, match: (p: string) => p.startsWith('/account/orders') },
] as const;


export function BottomNav({ cartCount = 0 }: { signedIn?: boolean; unreadMessages?: number; cartCount?: number }) {
  const path = usePathname();
  const [hidden, setHidden] = useState(false);
  const lastY = useRef(0);

  // Hide while scrolling down, return while scrolling up — same behaviour and speed as the app.
  useEffect(() => {
    lastY.current = window.scrollY;
    let ticking = false;
    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      requestAnimationFrame(() => {
        const y = window.scrollY;
        if (y > lastY.current + 4 && y > 120) setHidden(true);
        else if (y < lastY.current - 4) setHidden(false);
        lastY.current = y;
        ticking = false;
      });
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  return (
    <nav
      className={cn(
        'fixed inset-x-3 bottom-3 z-40 lg:hidden',
        'transition-transform duration-[250ms] [transition-timing-function:cubic-bezier(0.2,0.7,0.2,1)]',
        hidden ? 'translate-y-[140%]' : 'translate-y-0',
      )}
      aria-label="التنقل السفلي"
      data-testid="bottom-nav"
    >
      {/* The frosted floating pill (app: surface at 82% + blur 18, chip radius, 64px tall). */}
      <ul className="grid h-16 grid-cols-5 rounded-full border border-white/90 bg-[#f7f8fc]/80 shadow-[var(--shadow-pop)] backdrop-blur-[18px] pb-[env(safe-area-inset-bottom)]">
        {items.map((it) => {
          const active = it.match(path);
          const Icon = it.icon;
          const badge = 'badge' in it && it.badge ? cartCount : 0;
          return (
            <li key={it.href} className="min-w-0">
              <Link
                href={it.href}
                aria-current={active ? 'page' : undefined}
                className="flex h-full min-w-0 flex-col items-center justify-center gap-0.5 text-[11px]"
              >
                <span
                  className={cn(
                    'relative grid size-11 place-items-center rounded-full transition-colors duration-[250ms]',
                    active && 'bg-brand-600 shadow-[0_4px_12px_rgb(43_63_229/0.45)]',
                  )}
                >
                  <Icon className={cn('size-[22px]', active ? 'text-lime' : 'text-brand-950')} aria-hidden />
                  {badge > 0 && (
                    <span className="absolute -end-1 -top-1 grid min-w-5 place-items-center rounded-full bg-red-600 px-1 text-[11px] font-bold text-white" data-testid="cart-badge">
                      {badge}
                    </span>
                  )}
                </span>
                <span className={cn('max-w-full truncate', active ? 'font-bold text-brand-950' : 'font-medium text-brand-950/70')}>{it.label}</span>
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
