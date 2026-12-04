'use client';

import { MapPin } from 'lucide-react';
import { usePathname } from 'next/navigation';
import { useEffect, useId, useRef, useState, useTransition, type FormEvent } from 'react';
import { setQuickLocationAction } from '@/app/_actions/shop';
import { cn } from '@/lib/cn';

type Gov = { id: number; nameAr: string };

/**
 * Header delivery-location selector (browsing context only; checkout prices from the checkout address).
 *
 * - Works before hydration: the trigger uses the native popover API and the form posts the server action
 *   natively, so an early tap never needs a second click.
 * - After hydration the submit is intercepted (no React form action), so React's automatic form reset no
 *   longer snaps the select back to the server-rendered default — that reset used to re-apply the old
 *   governorate on the next "apply". The select stays uncontrolled (a choice made before hydration is
 *   kept) and is re-keyed on the stored governorate. The popover closes only once the server has stored
 *   the choice and the refreshed header has rendered, so the header always shows server state.
 */
export function DeliveryLocationPicker({ governorates, current, quick, className, tone = 'light' }: { governorates: Gov[]; current: Gov; quick?: { area: string; hasPin: boolean } | null; className?: string; tone?: 'light' | 'dark' }) {
  const uid = useId().replace(/[^a-zA-Z0-9_-]/g, '');
  const popId = `delivery-location-${uid}`;
  const popRef = useRef<HTMLDivElement>(null);
  const selectRef = useRef<HTMLSelectElement>(null);
  const [error, setError] = useState<string | null>(null);
  const [pending, startTransition] = useTransition();
  const pathname = usePathname();
  const displayName = quick?.area ? `${quick.area}، ${current.nameAr}` : current.nameAr;
  // Set when the server stored the choice. The popover is closed only once the transition has committed
  // (pending → false), i.e. after the refreshed header with the new governorate is on screen. Closing
  // right after the action resolved left a window where the header (and a re-opened selector) still
  // showed the previous governorate.
  const saved = useRef(false);
  useEffect(() => {
    if (!pending && saved.current) {
      saved.current = false;
      popRef.current?.hidePopover();
    }
  }, [pending]);

  // Re-opening always starts from the stored governorate, never from an abandoned choice. This runs on
  // `beforetoggle`, which fires synchronously BEFORE the popover is shown: resetting on the (asynchronous)
  // `toggle` event raced a quick choice on busy pages — the reset landed after the user had already picked,
  // and the old governorate was submitted.
  useEffect(() => {
    const pop = popRef.current;
    if (!pop) return;
    const onBeforeToggle = (e: Event) => {
      if ((e as ToggleEvent).newState !== 'open') return;
      if (selectRef.current) selectRef.current.value = String(current.id);
      setError(null);
    };
    pop.addEventListener('beforetoggle', onBeforeToggle);
    return () => pop.removeEventListener('beforetoggle', onBeforeToggle);
  }, [current.id]);

  function onSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const fd = new FormData(e.currentTarget);
    setError(null);
    startTransition(async () => {
      const res = await setQuickLocationAction(fd);
      if (!res.ok) {
        setError(res.error);
        return;
      }
      saved.current = true;
    });
  }

  return (
    <>
      <button
        type="button"
        popoverTarget={popId}
        className={cn('flex min-w-0 shrink items-center gap-1 rounded-xl px-1.5 py-1 text-start text-xs', tone === 'dark' ? 'text-white hover:bg-white/10' : 'hover:bg-page', className)}
        data-testid="delivery-location"
        aria-label={`التوصيل إلى ${displayName} – غيّر موقع التوصيل`}
      >
        <MapPin className={cn('size-4 shrink-0', tone === 'dark' ? 'text-brand-300' : 'text-brand-700')} aria-hidden />
        <span className="min-w-0 leading-tight">
          <span className={cn('block text-[10px]', tone === 'dark' ? 'text-brand-100' : 'text-muted')}>التوصيل إلى</span>
          <span className="block truncate font-semibold" data-testid="delivery-location-name">{displayName}</span>
        </span>
      </button>
      <div
        ref={popRef}
        id={popId}
        popover="auto"
        role="dialog"
        aria-labelledby={`${popId}-title`}
        className="fixed inset-0 m-auto h-fit w-[min(92vw,360px)] rounded-2xl bg-white p-4 text-ink shadow-[var(--shadow-pop)] backdrop:bg-black/40"
        data-testid="delivery-location-dialog"
      >
        <form action={setQuickLocationAction as unknown as (fd: FormData) => void} onSubmit={onSubmit} className="space-y-3">
          <h2 id={`${popId}-title`} className="flex items-center gap-1.5 font-bold">
            <MapPin className="size-5 text-brand-700" aria-hidden /> موقع التوصيل
          </h2>
          {/* PKG-LOCATION-02 (owner answers 2026-12-01): governorate + area + optional pin, device-saved,
              no name and no phone. Phone verification at order confirmation is untouched. */}
          <p className="text-xs text-muted">اختار المحافظة والمنطقة وشوف مصاريف الشحن ومدة التوصيل، من غير اسم أو رقم موبايل. مصاريف الشحن النهائية بتتحسب على عنوان التوصيل لما تكمّل الشراء.</p>
          <label htmlFor={`${popId}-select`} className="sr-only">
            المحافظة
          </label>
          <select
            key={current.id}
            ref={selectRef}
            id="quick-governorateId"
            name="governorateId"
            defaultValue={String(current.id)}
            aria-disabled={pending}
            className="h-11 w-full rounded-xl border border-line bg-white px-2 text-sm"
            data-testid="delivery-location-select"
          >
            {governorates.map((g) => (
              <option key={g.id} value={g.id}>
                {g.nameAr}
              </option>
            ))}
          </select>
          <label htmlFor="quick-city" className="sr-only">
            المدينة / المنطقة
          </label>
          <input
            key={`area-${quick?.area ?? ''}`}
            id="quick-city"
            name="area"
            type="text"
            maxLength={100}
            defaultValue={quick?.area ?? ''}
            placeholder="المدينة / المنطقة"
            aria-disabled={pending}
            className="h-11 w-full rounded-xl border border-line bg-white px-2 text-sm"
            data-testid="delivery-location-area"
          />
          {/* The pin is optional and reuses the PKG-LOCATION-01 map on its own page, so the tile origin
              stays scoped to map pages in the CSP and the header never ships Leaflet. */}
          <a href={`/location/pick?back=${encodeURIComponent(pathname)}`} className="flex min-h-11 items-center gap-1.5 rounded-xl border border-line px-3 text-sm font-semibold text-brand-700" data-testid="delivery-location-pin">
            <MapPin className="size-4" aria-hidden /> الدبوس على الخريطة (اختياري)
          </a>
          {quick?.hasPin && <p className="text-xs text-brand-700">الدبوس اتحط ✓</p>}
          {error && (
            <p role="alert" className="text-xs font-semibold text-red-700">
              {error}
            </p>
          )}
          <div className="flex gap-2">
            {/* Default (submit) button without an explicit type attribute, like the header search button. */}
            <button
              disabled={pending}
              className="h-11 flex-1 rounded-xl bg-brand-700 text-sm font-semibold text-white hover:bg-brand-800 disabled:opacity-60"
              data-testid="delivery-location-apply"
            >
              {pending ? 'جارٍ الحفظ…' : 'احفظ'}
            </button>
            <button type="button" popoverTarget={popId} popoverTargetAction="hide" className="h-11 rounded-xl border border-line px-4 text-sm">
              إلغاء
            </button>
          </div>
        </form>
      </div>
    </>
  );
}
