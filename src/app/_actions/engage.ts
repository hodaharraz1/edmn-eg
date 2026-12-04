'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { customerActor } from '@/server/auth/actors';
import { isDomainError } from '@/server/core/errors';
import { cancelPriceAlert, setPriceAlert } from '@/server/modules/engage/price-alerts';
import { safeNext, str } from '@/server/web/action';
import { getWebSession, requestMeta } from '@/server/web/session';

/** PKG-ENGAGE-01: «نبّهني لو السعر نزل / لما يرجع» — set or cancel. The page's own state decides which (`on`). */
export async function togglePriceAlertAction(fd: FormData) {
  const back = safeNext(str(fd, 'back'), '/');
  const s = await getWebSession();
  if (!s) redirect(`/login?next=${encodeURIComponent(back)}`);
  const productId = str(fd, 'productId');
  const kind = str(fd, 'kind');
  if (!/^[0-9a-f-]{36}$/.test(productId) || (kind !== 'PRICE_DROP' && kind !== 'BACK_IN_STOCK')) return;
  const actor = customerActor(s.user.id, await requestMeta());
  try {
    if (str(fd, 'on') === '1') await cancelPriceAlert(actor, productId, kind);
    else await setPriceAlert(actor, productId, kind);
  } catch (e) {
    if (!isDomainError(e)) throw e; // a refused alert (limit reached, already in stock) simply leaves the page as it was
  }
  revalidatePath(back);
}
