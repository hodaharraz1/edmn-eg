import 'server-only';
import { and, asc, eq, isNull } from 'drizzle-orm';
import { cookies } from 'next/headers';
import { unstable_cache } from 'next/cache';
import { cache } from 'react';
import { db } from '@/server/db/client';
import { addresses, governorates } from '@/server/db/schema';
import { liveUserKey, unreadGeneralNotifications } from '@/server/modules/messaging/live';
import { unreadForUser } from '@/server/modules/messaging/service';
import { prefsFor } from '@/server/modules/notifications/message-alerts';
import { vapidPublicKey } from '@/server/modules/notifications/push';
import { categoryTree } from '@/server/modules/catalog/taxonomy';
import { cartCount } from '@/server/modules/commerce/cart';
import { cartRef, getWebSession } from './session';
import { sql } from 'drizzle-orm';

export const GOV_COOKIE = 'edmn_gov';

/**
 * PKG-LOCATION-02 (owner answers 2026-12-01): the visitor's quick location — governorate + area + optional pin,
 * saved ON THE DEVICE (first-party cookie) with no name and no phone, completely separate from the address book.
 */
export const QUICK_COOKIE = 'edmn_quick_loc';

export interface QuickLocation {
  governorateId: number;
  area: string;
  lat?: number;
  lng?: number;
}

/** The device-saved quick location, or null. A malformed cookie is treated as absent. */
export const deliveryQuickLocation = cache(async (): Promise<QuickLocation | null> => {
  const raw = (await cookies()).get(QUICK_COOKIE)?.value;
  if (!raw) return null;
  try {
    const j = JSON.parse(raw) as { governorateId?: unknown; area?: unknown; lat?: unknown; lng?: unknown };
    const governorateId = Number(j.governorateId);
    if (!Number.isInteger(governorateId) || !(await allGovernorates()).some((g) => g.id === governorateId)) return null;
    const area = typeof j.area === 'string' ? j.area.slice(0, 100) : '';
    const lat = Number(j.lat);
    const lng = Number(j.lng);
    const pin = Number.isFinite(lat) && Number.isFinite(lng) && lat >= 22 && lat <= 31.8 && lng >= 24.6 && lng <= 37 ? { lat, lng } : null;
    return { governorateId, area, ...(pin ?? {}) };
  } catch {
    return null;
  }
});

export const allGovernorates = cache(async () => db.select().from(governorates).where(eq(governorates.isActive, true)).orderBy(asc(governorates.sortOrder)));

/** Delivery context: default address governorate for signed-in users, else the chosen cookie, else Cairo. */
export const deliveryGovernorate = cache(async () => {
  const govs = await allGovernorates();
  const s = await getWebSession();
  const cookieGov = Number((await cookies()).get(GOV_COOKIE)?.value);
  if (cookieGov && govs.some((g) => g.id === cookieGov)) return govs.find((g) => g.id === cookieGov)!;
  if (s) {
    const [a] = await db
      .select({ g: addresses.governorateId })
      .from(addresses)
      .where(and(eq(addresses.userId, s.user.id), isNull(addresses.archivedAt)))
      .orderBy(sql`${addresses.isDefault} desc`)
      .limit(1);
    if (a) return govs.find((g) => g.id === a.g) ?? govs[0];
  }
  return govs[0];
});

/** Cache tag for the shared (non-user-specific) navigation category tree; Admin category edits revalidate it. */
export const CATEGORY_NAV_TAG = 'nav-categories';

export interface NavCategory {
  id: string;
  slug: string;
  nameAr: string;
  children: { id: string; slug: string; nameAr: string }[];
}

/**
 * Active category tree for the header/menus. Identical for every visitor, so it is kept in Next's data cache
 * (shared, no user data) for at most 5 minutes and dropped immediately when an Admin changes categories —
 * instead of one database query on every page render and link prefetch.
 */
const cachedNavCategories = unstable_cache(
  async (): Promise<NavCategory[]> =>
    (await categoryTree(db, { activeOnly: true })).map((c) => ({
      id: c.id,
      slug: c.slug,
      nameAr: c.nameAr,
      children: c.children.map((ch) => ({ id: ch.id, slug: ch.slug, nameAr: ch.nameAr })),
    })),
  ['nav-categories-v1'],
  { tags: [CATEGORY_NAV_TAG], revalidate: 300 },
);
export const navCategories = cache(() => cachedNavCategories());

export const headerState = cache(async () => {
  const s = await getWebSession();
  const ref = await cartRef(false);
  const count = ref ? await cartCount(ref) : 0;
  // Bell = unread GENERAL notifications; Messages = unread messages. Two concepts, never double-counted.
  let unread = 0;
  let unreadMessages = 0;
  if (s) [unread, unreadMessages] = await Promise.all([unreadGeneralNotifications(s.user.id), unreadForUser(s.user.id)]);
  return { user: s?.user ?? null, cartCount: count, unread, unreadMessages };
});

/** Live-layer bootstrap for the signed-in user: preferences and push availability. */
export const liveBootstrap = cache(async () => {
  const s = await getWebSession();
  if (!s) return null;
  const prefs = await prefsFor(db, s.user.id);
  return { userId: s.user.id, userKey: liveUserKey(s.user.id), prefs, pushKey: vapidPublicKey() };
});
