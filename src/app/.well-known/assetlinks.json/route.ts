import { androidAssetLinks, appLinksConfig, type AppLinksConfig } from '@/server/core/app-links';

export const dynamic = 'force-dynamic';

/**
 * Android App Links verification file (PKG-LINKS-01; 404 behavior per PKG-APP-ESSENTIALS-01).
 * Answers 404 until the real release/upload SHA-256 fingerprints are configured at publish time
 * (APP_LINKS_ANDROID_SHA256) — the app never claims links it cannot prove ownership of.
 */
export function assetLinksResponse(config: AppLinksConfig = appLinksConfig()) {
  const body = androidAssetLinks(config);
  if (body.length === 0) return new Response('Not found', { status: 404 });
  return Response.json(body, { headers: { 'cache-control': 'public, max-age=300' } });
}

export async function GET() {
  return assetLinksResponse();
}
