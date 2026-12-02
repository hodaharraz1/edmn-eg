'use server';

import { and, eq } from 'drizzle-orm';
import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import { revalidatePath } from 'next/cache';
import { logout } from '@/server/auth/service';
import { db } from '@/server/db/client';
import { wishlistItems } from '@/server/db/schema';
import { addToCart, updateCartItem } from '@/server/modules/commerce/cart';
import { runAction, int, str, type ActionState, safeNext } from '@/server/web/action';
import { allGovernorates, GOV_COOKIE, QUICK_COOKIE } from '@/server/web/context';
import { cartRef, clearCookie, getWebSession, WEB_COOKIE } from '@/server/web/session';
import { cookieSecure } from '@/server/core/env';

export type GovernorateResult = { ok: true; id: number; nameAr: string } | { ok: false; error: string };

/**
 * Header delivery context (browsing only). Accepts a governorate id, validates it against the canonical
 * governorates table and stores it in a first-party cookie. It never touches saved addresses: checkout
 * always prices shipping from the chosen checkout address on the server.
 */
export async function setGovernorateAction(fd: FormData): Promise<GovernorateResult> {
  const id = int(fd, 'governorateId');
  const gov = id ? (await allGovernorates()).find((g) => g.id === id) : undefined;
  if (!gov) return { ok: false, error: 'اختار محافظة صحيحة' };
  (await cookies()).set(GOV_COOKIE, String(gov.id), { path: '/', maxAge: 365 * 86400, sameSite: 'lax', secure: cookieSecure(), httpOnly: true });
  revalidatePath('/', 'layout');
  return { ok: true, id: gov.id, nameAr: gov.nameAr };
}

/**
 * PKG-LOCATION-02 (owner answers 2026-12-01): the quick location — governorate + area + optional map pin —
 * for a VISITOR to see shipping fees and delivery time, saved on the device only (no name, no phone).
 * The address book is never touched; phone verification at order confirmation stays exactly as it was.
 */
export async function setQuickLocationAction(fd: FormData): Promise<GovernorateResult> {
  const id = int(fd, 'governorateId');
  const gov = id ? (await allGovernorates()).find((g) => g.id === id) : undefined;
  if (!gov) return { ok: false, error: 'اختار محافظة صحيحة' };
  const area = str(fd, 'area').slice(0, 100);
  const latRaw = str(fd, 'lat');
  const lngRaw = str(fd, 'lng');
  const lat = Number(latRaw);
  const lng = Number(lngRaw);
  const pin = latRaw !== '' && lngRaw !== '' && Number.isFinite(lat) && Number.isFinite(lng) && lat >= 22 && lat <= 31.8 && lng >= 24.6 && lng <= 37 ? { lat, lng } : null;
  const jar = await cookies();
  // The governorate cookie keeps pricing every page exactly as before; the area/pin ride in the quick cookie.
  jar.set(GOV_COOKIE, String(gov.id), { path: '/', maxAge: 365 * 86400, sameSite: 'lax', secure: cookieSecure(), httpOnly: true });
  jar.set(QUICK_COOKIE, JSON.stringify({ governorateId: gov.id, area, ...(pin ?? {}) }), { path: '/', maxAge: 365 * 86400, sameSite: 'lax', secure: cookieSecure(), httpOnly: true });
  revalidatePath('/', 'layout');
  // The dedicated pin page posts natively and returns the visitor to where he was.
  // Redirect only when the caller actually asked to go back (the pin page posts a `back` field).
  // The header picker submits no `back`: safeNext's fallback is '/', so an unguarded call redirected
  // every header apply to the home page, losing the visitor's current page.
  const backRaw = str(fd, 'back');
  if (backRaw) redirect(safeNext(backRaw));
  return { ok: true, id: gov.id, nameAr: gov.nameAr };
}

export async function addToCartAction(_prev: ActionState, fd: FormData): Promise<ActionState> {
  const buyNow = str(fd, 'intent') === 'buy';
  const res = await runAction(async () => {
    const ref = await cartRef(true);
    const variantId = str(fd, 'variantId');
    const qty = int(fd, 'quantity') ?? 1;
    await addToCart(ref!, variantId, qty);
    return { message: 'المنتج اتضاف للسلة' };
  });
  if (res.ok && buyNow) redirect('/cart');
  revalidatePath('/', 'layout');
  return res;
}

export async function updateCartAction(fd: FormData) {
  const ref = await cartRef(false);
  if (!ref) return;
  await runAction(async () => updateCartItem(ref, str(fd, 'variantId'), int(fd, 'quantity') ?? 0));
  revalidatePath('/cart');
}

/** PKG-CLEARCART-01: «تفريغ السلة» — empties items + coupon after the ConfirmSubmit dialog. */
export async function clearCartAction() {
  const ref = await cartRef(false);
  if (!ref) return;
  const { clearCart } = await import('@/server/modules/commerce/cart');
  await runAction(async () => clearCart(ref));
  revalidatePath('/cart');
}

export async function toggleWishlistAction(fd: FormData) {
  const s = await getWebSession();
  const productId = str(fd, 'productId');
  if (!s) redirect(`/login?next=${encodeURIComponent(str(fd, 'back') || '/')}`);
  if (!/^[0-9a-f-]{36}$/.test(productId)) return;
  const [ex] = await db.select().from(wishlistItems).where(and(eq(wishlistItems.userId, s.user.id), eq(wishlistItems.productId, productId)));
  if (ex) await db.delete(wishlistItems).where(and(eq(wishlistItems.userId, s.user.id), eq(wishlistItems.productId, productId)));
  else await db.insert(wishlistItems).values({ userId: s.user.id, productId }).onConflictDoNothing();
  revalidatePath('/account/wishlist');
  revalidatePath(safeNext(str(fd, 'back'), '/'));
}

export async function logoutAction() {
  const s = await getWebSession();
  if (s) await logout(s.token);
  await clearCookie(WEB_COOKIE);
  redirect('/');
}

/** PKG-PROMO-01: «عندك كود خصم؟» on the cart. The server validates + computes; failures stay generic. */
export async function setCartCouponAction(_prev: ActionState, fd: FormData): Promise<ActionState> {
  const ref = await cartRef(false);
  if (!ref) return { ok: false, error: 'سجّل دخولك الأول' };
  const res = await runAction(async () => {
    const { setCartCoupon } = await import('@/server/modules/commerce/cart');
    const code = str(fd, 'code');
    await setCartCoupon(ref, code || null);
    return { message: code ? 'اتطبّق الكود' : 'اتشال الكود' };
  });
  revalidatePath('/cart');
  revalidatePath('/checkout');
  return res;
}
