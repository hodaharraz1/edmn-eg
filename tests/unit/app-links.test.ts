import { describe, expect, it } from 'vitest';
import { APP_LINK_PATHS, androidAssetLinks, appLinksConfig, appleAppSiteAssociation, type AppLinksEnv } from '@/server/core/app-links';
import { GET as assetlinksGET, assetLinksResponse } from '@/app/.well-known/assetlinks.json/route';
import { GET as aasaGET, aasaResponse } from '@/app/.well-known/apple-app-site-association/route';

/**
 * PKG-LINKS-01 guardrails, updated by PKG-APP-ESSENTIALS-01 per the owner spec: the verification files
 * fail SAFE until real publish fingerprints / Team ID are configured — empty payloads AND a 404 from the
 * routes — and never invent a value.
 */

const base: AppLinksEnv = {
  APP_LINKS_ANDROID_PACKAGE: 'com.edmneg.edmn_customer',
  APP_LINKS_ANDROID_SHA256: '',
  APP_LINKS_IOS_TEAM_ID: '',
  APP_LINKS_IOS_BUNDLE_ID: 'com.edmneg.edmnCustomer',
};

describe('app links config', () => {
  it('parses a comma-separated fingerprint list, trimming blanks', () => {
    const c = appLinksConfig({ ...base, APP_LINKS_ANDROID_SHA256: ' AA:BB , ,CC:DD ' });
    expect(c.androidSha256).toEqual(['AA:BB', 'CC:DD']);
  });

  it('covers the shared web paths: product, order, deal invitation (current and legacy)', () => {
    for (const p of ['/product/*', '/account/orders/*', '/deal/invite/*', '/deal-invite/*']) {
      expect(APP_LINK_PATHS).toContain(p);
    }
  });
});

describe('app links follow the native apps (LINKS-NATIVE-01)', () => {
  it('covers every customer screen the server links to in a notification', () => {
    for (const p of ['/account/deals/*', '/account/returns/*', '/account/disputes/*', '/account/support/*']) {
      expect(APP_LINK_PATHS).toContain(p);
    }
  });

  it('covers the other paths the native link maps open', () => {
    for (const p of ['/category/*', '/classifieds/*', '/messages/*', '/notifications', '/store/*']) {
      expect(APP_LINK_PATHS).toContain(p);
    }
  });

  it('claims no seller, admin, checkout or cart path (those stay on the website)', () => {
    for (const p of APP_LINK_PATHS) {
      expect(p).not.toMatch(/^\/(seller|admin|checkout|cart|api)\b/);
    }
  });
});

describe('assetlinks.json (Android App Links)', () => {
  it('is an empty array while no publish fingerprint is configured (fails safe)', () => {
    expect(androidAssetLinks(appLinksConfig(base))).toEqual([]);
  });

  it('claims handle_all_urls for the customer app once real fingerprints exist', () => {
    const out = androidAssetLinks(appLinksConfig({ ...base, APP_LINKS_ANDROID_SHA256: 'AA:BB' }));
    expect(out).toEqual([
      {
        relation: ['delegate_permission/common.handle_all_urls'],
        target: { namespace: 'android_app', package_name: 'com.edmneg.edmn_customer', sha256_cert_fingerprints: ['AA:BB'] },
      },
    ]);
  });
});

describe('apple-app-site-association (Universal Links)', () => {
  it('has empty details while no Team ID is configured (fails safe)', () => {
    expect(appleAppSiteAssociation(appLinksConfig(base))).toEqual({ applinks: { apps: [], details: [] } });
  });

  it('lists the app with the shared paths once the real Team ID exists', () => {
    const out = appleAppSiteAssociation(appLinksConfig({ ...base, APP_LINKS_IOS_TEAM_ID: 'TEAM123456' }));
    expect(out.applinks.details).toEqual([{ appID: 'TEAM123456.com.edmneg.edmnCustomer', paths: [...APP_LINK_PATHS] }]);
  });
});

describe('route handlers', () => {
  const configured = appLinksConfig({ ...base, APP_LINKS_ANDROID_SHA256: 'AA:BB', APP_LINKS_IOS_TEAM_ID: 'TEAM123456' });

  it('404 while the publish values are unset (the app never claims links it cannot prove)', () => {
    const unset = appLinksConfig(base);
    expect(assetLinksResponse(unset).status).toBe(404);
    expect(aasaResponse(unset).status).toBe(404);
  });

  it('the routes themselves 404 in the default test environment (nothing configured)', async () => {
    expect((await assetlinksGET()).status).toBe(404);
    expect((await aasaGET()).status).toBe(404);
  });

  it('serve valid JSON once configured (AASA requires an unsigned application/json body)', async () => {
    for (const res of [assetLinksResponse(configured), aasaResponse(configured)]) {
      expect(res.status).toBe(200);
      expect(res.headers.get('content-type')).toContain('application/json');
      expect(res.headers.get('cache-control')).toContain('max-age=300');
      await expect(res.json()).resolves.toBeDefined();
    }
  });

  it('assetlinks carries the fingerprint and package; AASA carries TeamID.BundleID and the shared paths (incl. store)', async () => {
    const al = await assetLinksResponse(configured).json();
    expect(al[0].target.package_name).toBe('com.edmneg.edmn_customer');
    expect(al[0].target.sha256_cert_fingerprints).toEqual(['AA:BB']);
    const aasa = await aasaResponse(configured).json();
    expect(aasa.applinks.details[0].appID).toBe('TEAM123456.com.edmneg.edmnCustomer');
    expect(aasa.applinks.details[0].paths).toContain('/store/*');
    expect(aasa.applinks.details[0].paths).toContain('/product/*');
  });
});
