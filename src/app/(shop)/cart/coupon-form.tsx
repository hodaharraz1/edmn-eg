'use client';

import { useActionState } from 'react';
import { setCartCouponAction } from '@/app/_actions/shop';
import { Button } from '@/ui/button';
import { Input } from '@/ui/form';

/** PKG-PROMO-01: «عندك كود خصم؟» — the server validates and computes; the page re-renders with the result. */
export function CouponForm({ activeCode, errorAr }: { activeCode: string | null; errorAr: string | null }) {
  const [state, action, pending] = useActionState(setCartCouponAction, { ok: false as const });
  if (activeCode) {
    return (
      <form action={action} className="flex items-center justify-between gap-2 rounded-xl border border-emerald-200 bg-emerald-50 px-3 py-2">
        <span className="text-sm font-semibold text-emerald-800">الكود {activeCode} مطبّق</span>
        <input type="hidden" name="code" value="" />
        <button type="submit" disabled={pending} className="text-sm font-semibold text-red-600 hover:underline">إزالة</button>
      </form>
    );
  }
  return (
    <form action={action} className="space-y-2">
      <div className="flex gap-2">
        <Input name="code" placeholder="عندك كود خصم؟" className="flex-1" maxLength={40} dir="ltr" />
        <Button type="submit" variant="secondary" disabled={pending}>تطبيق</Button>
      </div>
      {(errorAr || (!state.ok && state.error)) && <p className="text-sm text-red-600">{errorAr ?? (!state.ok ? state.error : '')}</p>}
    </form>
  );
}
