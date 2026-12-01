import { Bell, BellRing } from 'lucide-react';
import { togglePriceAlertAction } from '@/app/_actions/engage';
import { getWebSession } from '@/server/web/session';
import { myPriceAlerts } from '@/server/modules/engage/price-alerts';
import { customerActor } from '@/server/auth/actors';

/** PKG-ENGAGE-01: the two alert switches for a product. «لما يرجع» shows only while it is out of stock. */
export async function PriceAlertToggles({ productId, inStock, back }: { productId: string; inStock: boolean; back: string }) {
  const s = await getWebSession();
  const active = s ? new Set((await myPriceAlerts(customerActor(s.user.id), productId)).items.map((i) => i.kind)) : new Set<string>();
  const btn = (kind: 'PRICE_DROP' | 'BACK_IN_STOCK', text: string) => {
    const on = active.has(kind);
    const Icon = on ? BellRing : Bell;
    return (
      <form action={togglePriceAlertAction} key={kind}>
        <input type="hidden" name="productId" value={productId} />
        <input type="hidden" name="kind" value={kind} />
        <input type="hidden" name="on" value={on ? '1' : '0'} />
        <input type="hidden" name="back" value={back} />
        <button type="submit" data-testid={`alert-${kind}`} aria-pressed={on} className="inline-flex items-center gap-1.5 rounded-lg border border-line bg-white px-3 py-1.5 text-xs hover:bg-page">
          <Icon className="size-3.5 text-brand-600" /> {on ? `التنبيه شغّال: ${text}` : text}
        </button>
      </form>
    );
  };
  return (
    <div className="flex flex-wrap gap-2">
      {btn('PRICE_DROP', 'نبّهني لو السعر نزل')}
      {!inStock && btn('BACK_IN_STOCK', 'نبّهني لما يرجع')}
    </div>
  );
}
