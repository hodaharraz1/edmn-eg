'use client';

import 'leaflet/dist/leaflet.css';

import { Crosshair, MapPin, PenLine, Search, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';

/**
 * PKG-LOCATION-01 (owner request 2026-11-30, iMessage): «📍 حدد موقعي على الخريطة» on the web.
 *
 * Same flow as the Customer App picker: a fixed centre pin over a draggable map (locked to Egypt),
 * a top search box with Arabic results, a «موقعي الحالي» button that asks for the browser
 * permission ONLY when tapped (one reading, no watch), and a bottom bar with the predicted address
 * that refreshes 600 ms after the map stops moving. A pin outside Egypt shows «التوصيل داخل مصر بس»
 * and disables «تأكيد الموقع». On confirm the recognized fields land in the surrounding form
 * (uncontrolled inputs, filled by DOM id) and the pin rides in hidden fields — the form is NEVER
 * auto-submitted, and building/floor/apartment always stay manual.
 *
 * Leaflet + the same OpenFreeMap raster tiles as the app (no API key, no secret in the bundle).
 * Reverse/search go through our own /api/v1/geo endpoints (same origin, session cookie).
 */

type Coords = { lat: number; lng: number };
type ReverseResult = {
  governorateId: number | null;
  city: string | null;
  district: string | null;
  street: string | null;
  landmark: string | null;
  formatted: string | null;
  precision: string;
};
type SearchItem = { label: string; lat: number; lng: number };

/** Delivery area (the server enforces the same rule). */
function insideEgypt(p: Coords) {
  return p.lat >= 22.0 && p.lat <= 31.8 && p.lng >= 24.6 && p.lng <= 37.0;
}

const TILES = 'https://tiles.openfreemap.org/styles/liberty/{z}/{x}/{y}.png';
const ATTRIBUTION = 'OpenFreeMap © OpenMapTiles © OpenStreetMap contributors';
const CAIRO: Coords = { lat: 30.0444, lng: 31.2357 };

/** Writes a value into an uncontrolled form control (input/select) and fires the events React listens to. */
function fillField(id: string, value: string) {
  const el = document.getElementById(id) as HTMLInputElement | HTMLSelectElement | null;
  if (!el) return;
  const proto = el instanceof HTMLSelectElement ? HTMLSelectElement.prototype : HTMLInputElement.prototype;
  Object.getOwnPropertyDescriptor(proto, 'value')!.set!.call(el, value);
  el.dispatchEvent(new Event('input', { bubbles: true }));
  el.dispatchEvent(new Event('change', { bubbles: true }));
}

export function MapAddressPicker({ fieldPrefix = '', coordsNamePrefix = '', initialPin }: { fieldPrefix?: string; coordsNamePrefix?: string; initialPin?: Coords }) {
  const [open, setOpen] = useState(false);
  // PKG-LOCATION-02: the quick-location pin pre-seeds the picker when the customer turns his quick
  // location into a delivery address; the pin rides in the same hidden fields.
  const [center, setCenter] = useState<Coords>(initialPin ?? CAIRO);
  const [address, setAddress] = useState<ReverseResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const [results, setResults] = useState<SearchItem[]>([]);
  const [picked, setPicked] = useState<(Coords & { accuracy: number }) | null>(initialPin ? { ...initialPin, accuracy: 0 } : null);
  const mapEl = useRef<HTMLDivElement>(null);
  const mapRef = useRef<import('leaflet').Map | null>(null);
  const debounce = useRef<ReturnType<typeof setTimeout> | null>(null);

  const inEgypt = insideEgypt(center);
  const addressLine = !address
    ? null
    : [address.street, address.district, address.city].filter((s) => s && s.length > 0).join('، ') || address.formatted;

  async function reverse(p: Coords) {
    if (!insideEgypt(p)) {
      setAddress(null);
      return;
    }
    setBusy(true);
    try {
      const res = await fetch('/api/v1/geo/reverse', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ lat: p.lat, lng: p.lng }),
      });
      const j = (await res.json()) as ReverseResult;
      setAddress(res.ok ? j : null);
    } catch {
      // precision:none / offline: the bar stays empty and the written address keeps working.
      setAddress(null);
    } finally {
      setBusy(false);
    }
  }

  async function runSearch(q: string) {
    if (q.trim().length < 2) return;
    try {
      const res = await fetch(`/api/v1/geo/search?q=${encodeURIComponent(q.trim())}`);
      if (!res.ok) return;
      const j = (await res.json()) as { items: SearchItem[] };
      setResults(j.items);
    } catch {
      /* search is a convenience; the pin keeps working */
    }
  }

  function locateMe() {
    if (typeof navigator === 'undefined' || !('geolocation' in navigator)) {
      setNotice('المتصفح ده مش بيدعم تحديد الموقع. حرّك الخريطة بنفسك أو اكتب العنوان يدوي.');
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setNotice(null);
        const p = { lat: pos.coords.latitude, lng: pos.coords.longitude };
        if (!insideEgypt(p)) {
          setNotice('موقعك الحالي بره مصر — التوصيل داخل مصر بس. حرّك الخريطة بنفسك.');
          return;
        }
        mapRef.current?.setView([p.lat, p.lng], 16);
      },
      (err) => {
        setNotice(
          err.code === err.PERMISSION_DENIED
            ? 'ما سمحتش بالوصول لموقعك. مفيش مشكلة — حرّك الخريطة بنفسك أو اكتب العنوان يدوي.'
            : 'مقدرناش نحدد موقعك دلوقتي. حرّك الخريطة بنفسك أو اكتب العنوان يدوي.',
        );
      },
      { enableHighAccuracy: true, timeout: 15_000, maximumAge: 0 },
    );
  }

  // The map lives only while the dialog is open; tiles never load in the background.
  useEffect(() => {
    if (!open || !mapEl.current) return;
    let disposed = false;
    let map: import('leaflet').Map | null = null;
    void (async () => {
      const L = await import('leaflet');
      if (disposed || !mapEl.current) return;
      map = L.map(mapEl.current, {
        center: [center.lat, center.lng],
        zoom: center === CAIRO ? 13 : 16,
        minZoom: 6,
        maxZoom: 18,
        maxBounds: [
          [21.0, 23.5],
          [32.6, 38.0],
        ],
        maxBoundsViscosity: 1.0,
        attributionControl: false,
      });
      L.control.attribution({ prefix: false }).addAttribution(ATTRIBUTION).addTo(map);
      L.tileLayer(TILES, { maxZoom: 19 }).addTo(map);
      map.on('move', () => {
        const c = map!.getCenter();
        setCenter({ lat: c.lat, lng: c.lng });
        if (debounce.current) clearTimeout(debounce.current);
        debounce.current = setTimeout(() => void reverse({ lat: c.lat, lng: c.lng }), 600);
      });
      mapRef.current = map;
      void reverse({ lat: map.getCenter().lat, lng: map.getCenter().lng });
    })();
    return () => {
      disposed = true;
      if (debounce.current) clearTimeout(debounce.current);
      map?.remove();
      mapRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open]);

  function confirm() {
    // Fill the written fields from the pin (the customer can edit anything afterwards).
    if (address?.governorateId != null) {
      const sel = document.getElementById(`${fieldPrefix}governorateId`) as HTMLSelectElement | null;
      if (sel && [...sel.options].some((o) => o.value === String(address.governorateId))) fillField(`${fieldPrefix}governorateId`, String(address.governorateId));
    }
    if (address?.city) fillField(`${fieldPrefix}city`, address.city);
    if (address?.district) fillField(`${fieldPrefix}district`, address.district);
    if (address?.street) fillField(`${fieldPrefix}street`, address.street);
    if (address?.landmark) fillField(`${fieldPrefix}landmark`, address.landmark);
    setPicked({ ...center, accuracy: 0 });
    setOpen(false);
  }

  return (
    <div data-testid="map-address-picker">
      <div className="flex flex-wrap items-center gap-2">
        <button
          type="button"
          onClick={() => {
            setNotice(null);
            setResults([]);
            setOpen(true);
          }}
          className="inline-flex h-10 items-center gap-2 rounded-xl border border-brand-300 bg-brand-50 px-3 text-sm font-semibold text-brand-800 hover:bg-brand-100"
        >
          <MapPin className="size-4" aria-hidden /> 📍 حدد موقعي على الخريطة
        </button>
        <span className="inline-flex items-center gap-1 text-xs text-muted">
          <PenLine className="size-3.5" aria-hidden /> أو اكتب العنوان بنفسك تحت
        </span>
      </div>
      <p className="mt-1 text-xs text-muted">بنطلب الموقع مرة واحدة بس لما تدوس «موقعي الحالي» وبعد موافقة المتصفح، ومش بنتتبعك. مكان العنوان بيتحفظ مشفّر علشان التوصيل.</p>
      {picked && (
        <p className="mt-1 text-xs text-muted" data-testid="map-fill-note">
          اتملت من الخريطة — كمّل رقم العمارة والدور والشقة
        </p>
      )}
      <input type="hidden" name={`${coordsNamePrefix}lat`} value={picked ? String(picked.lat) : ''} />
      <input type="hidden" name={`${coordsNamePrefix}lng`} value={picked ? String(picked.lng) : ''} />
      <input type="hidden" name={`${coordsNamePrefix}accuracy`} value={picked ? String(picked.accuracy) : ''} />
      {open && (
        <div className="fixed inset-0 z-[1000] flex items-stretch justify-center bg-ink/50 md:items-center md:p-6" role="dialog" aria-modal="true" aria-label="حدد العنوان على الخريطة" data-testid="map-dialog">
          <div className="relative flex h-full w-full flex-col bg-snow md:h-[80vh] md:max-w-3xl md:rounded-2xl md:shadow-xl">
            <div className="flex items-center justify-between border-b border-line p-3">
              <p className="text-sm font-bold">حدد العنوان على الخريطة</p>
              <button type="button" onClick={() => setOpen(false)} aria-label="قفل الخريطة" className="grid size-9 place-items-center rounded-full hover:bg-soft">
                <X className="size-5" aria-hidden />
              </button>
            </div>
            <div className="relative min-h-0 flex-1">
              <div ref={mapEl} className="absolute inset-0" data-testid="map-canvas" />
              {/* Fixed centre pin (the map moves under it, like the app). */}
              <div className="pointer-events-none absolute left-1/2 top-1/2 z-[500] -translate-x-1/2 -translate-y-full" data-testid="map-pin">
                <MapPin className={`size-10 ${inEgypt ? 'text-brand-700' : 'text-red-600'}`} fill="currentColor" aria-hidden />
              </div>
              <form
                className="absolute inset-x-3 top-3 z-[600]"
                onSubmit={(e) => {
                  e.preventDefault();
                  void runSearch(new FormData(e.currentTarget).get('q') as string);
                }}
              >
                <div className="flex items-center gap-2 rounded-xl border border-line bg-snow p-2 shadow-sm">
                  <Search className="size-4 shrink-0 text-muted" aria-hidden />
                  <input name="q" type="search" placeholder="دوّر على منطقة أو شارع" aria-label="دوّر على منطقة أو شارع" className="min-w-0 flex-1 bg-transparent text-sm outline-none" data-testid="map-search" />
                </div>
                {results.length > 0 && (
                  <ul className="mt-1 max-h-48 overflow-auto rounded-xl border border-line bg-snow text-sm shadow-sm" data-testid="map-search-results">
                    {results.map((r) => (
                      <li key={`${r.lat},${r.lng}`}>
                        <button
                          type="button"
                          className="block w-full px-3 py-2 text-start hover:bg-soft"
                          onClick={() => {
                            setResults([]);
                            mapRef.current?.setView([r.lat, r.lng], 16);
                          }}
                        >
                          {r.label}
                        </button>
                      </li>
                    ))}
                  </ul>
                )}
              </form>
              <button
                type="button"
                onClick={locateMe}
                data-testid="map-my-location"
                className="absolute bottom-32 end-3 z-[600] inline-flex h-10 items-center gap-2 rounded-xl border border-line bg-snow px-3 text-xs font-semibold shadow-sm hover:bg-soft"
              >
                <Crosshair className="size-4" aria-hidden /> موقعي الحالي
              </button>
            </div>
            <div className="space-y-2 border-t border-line bg-snow p-3">
              {notice && (
                <p className="rounded-xl bg-amber-50 p-2 text-xs text-amber-900" role="status" data-testid="map-notice">
                  {notice}
                </p>
              )}
              {!inEgypt ? (
                <p className="text-sm font-semibold text-red-700" data-testid="map-outside-egypt">
                  التوصيل داخل مصر بس
                </p>
              ) : (
                <p className="min-h-5 text-sm font-semibold" data-testid="map-address-line">
                  {busy ? 'بنحدد العنوان…' : (addressLine ?? 'حرّك الخريطة لحد ما العنوان يظهر')}
                </p>
              )}
              <button
                type="button"
                onClick={confirm}
                disabled={!inEgypt}
                data-testid="map-confirm"
                className="inline-flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-brand-700 text-sm font-bold text-white hover:bg-brand-800 disabled:opacity-50"
              >
                تأكيد الموقع
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
