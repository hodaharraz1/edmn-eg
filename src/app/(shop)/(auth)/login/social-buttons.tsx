'use client';

import { useEffect, useRef, useState } from 'react';
import { socialLoginAction } from '@/app/_actions/auth-social';

type GoogleApi = {
  accounts: { id: { initialize: (o: { client_id: string; callback: (r: { credential?: string }) => void }) => void; renderButton: (el: HTMLElement, o: Record<string, unknown>) => void } };
};
type AppleApi = { auth: { init: (o: Record<string, unknown>) => void; signIn: () => Promise<{ authorization?: { id_token?: string } }> } };

function loadScript(src: string, id: string) {
  return new Promise<void>((resolve, reject) => {
    if (document.getElementById(id)) return resolve();
    const s = document.createElement('script');
    s.src = src;
    s.id = id;
    s.async = true;
    s.onload = () => resolve();
    s.onerror = () => reject(new Error('script failed'));
    document.head.appendChild(s);
  });
}

/**
 * Sign-in buttons. Each one renders ONLY when its client id is configured on the server (the page passes what it got),
 * so a provider that is off leaves no button, no script and no request. The token never reaches our server unverified.
 */
export function SocialButtons({ googleClientId, appleClientId, next }: { googleClientId?: string; appleClientId?: string; next: string }) {
  const googleEl = useRef<HTMLDivElement>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const finish = async (provider: 'GOOGLE' | 'APPLE', idToken: string) => {
    setBusy(true);
    setError(null);
    const res = await socialLoginAction(provider, idToken);
    if (res.ok) {
      window.location.assign(next);
      return;
    }
    setBusy(false);
    setError(res.error ?? 'تعذّر الدخول. جرّب تاني.');
  };

  useEffect(() => {
    if (!googleClientId || !googleEl.current) return;
    let cancelled = false;
    loadScript('https://accounts.google.com/gsi/client', 'gsi-client')
      .then(() => {
        const g = (window as unknown as { google?: GoogleApi }).google;
        if (cancelled || !g || !googleEl.current) return;
        g.accounts.id.initialize({
          client_id: googleClientId,
          callback: (r) => {
            if (r.credential) void finish('GOOGLE', r.credential);
          },
        });
        g.accounts.id.renderButton(googleEl.current, { theme: 'outline', size: 'large', locale: 'ar', width: 320 });
      })
      .catch(() => setError('مش قادرين نحمّل تسجيل الدخول بجوجل دلوقتي. جرّب بالإيميل.'));
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [googleClientId]);

  const apple = async () => {
    if (!appleClientId) return;
    try {
      await loadScript('https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/en_US/appleid.auth.js', 'appleid-auth');
      const a = (window as unknown as { AppleID?: AppleApi }).AppleID;
      if (!a) throw new Error('no apple');
      a.auth.init({ clientId: appleClientId, scope: 'name email', redirectURI: window.location.origin, usePopup: true });
      const r = await a.auth.signIn();
      const t = r.authorization?.id_token;
      if (!t) throw new Error('no token');
      await finish('APPLE', t);
    } catch {
      setError('تعذّر الدخول بآبل. جرّب تاني أو ادخل بالإيميل.');
    }
  };

  if (!googleClientId && !appleClientId) return null;
  return (
    <div className="mt-6 space-y-3">
      <div className="flex items-center gap-3 text-xs text-muted">
        <span className="h-px flex-1 bg-line" />
        أو
        <span className="h-px flex-1 bg-line" />
      </div>
      {googleClientId && <div ref={googleEl} className="flex justify-center" data-testid="social-google" />}
      {appleClientId && (
        <button type="button" onClick={apple} disabled={busy} className="w-full rounded-lg border border-line px-4 py-3 text-sm font-semibold" data-testid="social-apple">
          الدخول بحساب Apple
        </button>
      )}
      {error && <p className="text-sm text-danger">{error}</p>}
    </div>
  );
}
