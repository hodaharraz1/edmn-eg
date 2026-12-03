'use client';

import { useEffect, useState } from 'react';
import { Copy, Check } from 'lucide-react';

/** Copy a coupon code to the clipboard. */
export function CopyCode({ code }: { code: string }) {
  const [done, setDone] = useState(false);
  return (
    <button
      type="button"
      className="inline-flex items-center gap-1 rounded-lg border border-brand-200 bg-white px-2 py-1 text-xs font-semibold text-brand-700 hover:bg-brand-100"
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(code);
          setDone(true);
          setTimeout(() => setDone(false), 1500);
        } catch {
          /* clipboard unavailable — the code is visible on the card */
        }
      }}
    >
      {done ? <Check className="size-3.5" aria-hidden /> : <Copy className="size-3.5" aria-hidden />}
      {done ? 'اتنسخ' : 'انسخ'}
    </button>
  );
}

function parts(ms: number) {
  const s = Math.max(0, Math.floor(ms / 1000));
  return { h: Math.floor(s / 3600), m: Math.floor((s % 3600) / 60), s: s % 60 };
}

/** Ticking countdown to the deal end (client-side display only; the server enforces the window). */
export function Countdown({ endsAt }: { endsAt: string }) {
  const [left, setLeft] = useState(() => new Date(endsAt).getTime() - Date.now());
  useEffect(() => {
    const t = setInterval(() => setLeft(new Date(endsAt).getTime() - Date.now()), 1000);
    return () => clearInterval(t);
  }, [endsAt]);
  const { h, m, s } = parts(left);
  const pad = (n: number) => String(n).padStart(2, '0');
  return (
    <p className="text-xs font-semibold text-red-600" dir="ltr" aria-label="الوقت المتبقي للعرض">
      {h > 0 ? `${pad(h)}:` : ''}{pad(m)}:{pad(s)}
    </p>
  );
}
