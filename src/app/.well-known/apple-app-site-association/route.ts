import { appleAppSiteAssociation, appLinksConfig, type AppLinksConfig } from '@/server/core/app-links';

export const dynamic = 'force-dynamic';

/**
 * iOS Universal Links verification file (PKG-LINKS-01; 404 behavior per PKG-APP-ESSENTIALS-01).
 * Apple fetches it with no extension and requires an unsigned application/json body. Answers 404 until
 * the real Team ID is configured at publish time (APP_LINKS_IOS_TEAM_ID) — the app never claims links
 * it cannot prove ownership of.
 */
export function aasaResponse(config: AppLinksConfig = appLinksConfig()) {
  const body = appleAppSiteAssociation(config);
  if (body.applinks.details.length === 0) return new Response('Not found', { status: 404 });
  return Response.json(body, { headers: { 'cache-control': 'public, max-age=300' } });
}

export async function GET() {
  return aasaResponse();
}
