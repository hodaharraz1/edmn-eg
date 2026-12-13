import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { GET as metricsRoute } from '@/app/api/metrics/route';

/**
 * OWASP Top 10:2025 — A07 (Authentication failures) / A02 (Misconfiguration): the Prometheus scrape endpoint.
 *
 * The bearer token used to be compared with `!==`, which is not constant time: the comparison stops at the first
 * different byte, so response timing leaks how many leading bytes of a guess were right. The route now compares with
 * the same constant-time helper the cron endpoint uses (src/server/core/crypto.ts `safeEqual`). These tests pin the
 * behaviour that must survive any refactor: no token configured → the endpoint does not exist (404), a wrong or
 * missing token → 401, the right token → 200 with a Prometheus body.
 */

const TOKEN = 'test-metrics-token-0123456789abcdef';
const previous = process.env.METRICS_TOKEN;

const scrape = (authorization?: string) =>
  metricsRoute(new Request('http://localhost/api/metrics', { headers: authorization ? { authorization } : {} }));

beforeEach(() => {
  process.env.METRICS_TOKEN = TOKEN;
});

afterEach(() => {
  if (previous === undefined) delete process.env.METRICS_TOKEN;
  else process.env.METRICS_TOKEN = previous;
});

describe('GET /api/metrics — bearer token gate', () => {
  it('does not exist (404) when METRICS_TOKEN is not configured, even with a header', async () => {
    delete process.env.METRICS_TOKEN;
    expect((await scrape(`Bearer ${TOKEN}`)).status).toBe(404);
    expect((await scrape()).status).toBe(404);
  });

  it('rejects a missing Authorization header (401)', async () => {
    const res = await scrape();
    expect(res.status).toBe(401);
    expect(await res.text()).toBe('Unauthorized');
  });

  it('rejects a wrong token of the same length (401)', async () => {
    // Same length as the real token, one byte different: this is the case a non-constant-time compare answers first.
    const wrong = `Bearer ${TOKEN.slice(0, -1)}X`;
    expect(wrong.length).toBe(`Bearer ${TOKEN}`.length);
    expect((await scrape(wrong)).status).toBe(401);
  });

  it('rejects a token of a different length and a bare token without the Bearer prefix (401)', async () => {
    expect((await scrape(`Bearer ${TOKEN}x`)).status).toBe(401);
    expect((await scrape(TOKEN)).status).toBe(401);
    expect((await scrape(`bearer ${TOKEN}`)).status).toBe(401);
  });

  it('serves the scrape (200, Prometheus text) for the exact token', async () => {
    const res = await scrape(`Bearer ${TOKEN}`);
    expect(res.status).toBe(200);
    expect(res.headers.get('content-type')).toBe('text/plain; version=0.0.4');
    expect(res.headers.get('cache-control')).toBe('no-store');
    const body = await res.text();
    expect(body).toContain('edmn_ready ');
    expect(body).toContain('edmn_process_resident_bytes ');
  });
});
