'use client';

import { ShoppingCart, Zap, ShieldCheck } from 'lucide-react';
import { addToCartAction } from '@/app/_actions/shop';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { QuantityInput } from '@/ui/client';

export function AddToCartForm({ variantId, max, disabled, protectedBuy }: { variantId: string; max: number; disabled?: boolean; protectedBuy?: boolean }) {
  return (
    <ActionForm action={addToCartAction} className="space-y-3">
      <input type="hidden" name="variantId" value={variantId} />
      <div className="flex items-center gap-3">
        <span className="text-sm text-muted">الكمية</span>
        <QuantityInput max={Math.max(1, Math.min(max, 99))} />
      </div>
      <div className="grid gap-2 sm:grid-cols-2">
        {/* PKG-WEB-APPLOOK-01: same shape and order as the app — «ضيف للسلة» secondary (right),
            «اشتري دلوقتي» the lime primary with the flash icon (left). */}
        <SubmitButton size="lg" variant="secondary" className="w-full" name="intent" value="add" pendingText="جارٍ الإضافة…">
          <ShoppingCart className="size-5" /> ضيف للسلة
        </SubmitButton>
        <SubmitButton size="lg" className="w-full bg-lime font-extrabold text-on-lime shadow-[0_4px_12px_rgb(214_255_61/0.4)] hover:bg-lime/90" name="intent" value="buy">
          {protectedBuy ? <ShieldCheck className="size-5" /> : <Zap className="size-5" />} {protectedBuy ? 'اشتري بحماية اضمن' : 'اشتري دلوقتي'}
        </SubmitButton>
      </div>
      {disabled && <p className="text-xs text-muted">المنتج ده مش متاح للطلب دلوقتي.</p>}
    </ActionForm>
  );
}
