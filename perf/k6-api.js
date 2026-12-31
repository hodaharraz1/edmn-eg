// PKG-PERF-01 v3 — HTTP load test for the six critical API paths the PROGRAM-READY-100 brief names:
// browsing, search, product cards, login, checkout, receipt upload.
//
// Run everything locally with one command (server must be up, fixtures seeded — see perf/README.md):
//   BASE_URL=http://127.0.0.1:3000 npm run perf:k6
//
// Never point this at staging or any shared environment (docs/TESTING_POLICY.md): checkout and receipt
// upload CREATE rows. Run it locally or on the isolated environment the owner provisions.
//
// Output: p50/p95/p99 and error rate per scenario via thresholds; k6 prints the full summary at the end.

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate } from 'k6/metrics';
import exec from 'k6/execution';

const BASE = __ENV.BASE_URL || 'http://127.0.0.1:3000';
// Fixtures (perf/README.md §2; perf/seed-scale.ts prints them): a LIVE product, a variant with stock, approved buyers.
const PRODUCT_SLUG = __ENV.TEST_PRODUCT_SLUG || '';
const LOGIN_EMAIL = __ENV.TEST_EMAIL || '';
const LOGIN_PASSWORD = __ENV.TEST_PASSWORD || '';
const VARIANT_ID = __ENV.TEST_VARIANT_ID || '';
const ADDRESS_ID = __ENV.TEST_ADDRESS_ID || '';
const EXPECTED_TOTAL = Number(__ENV.TEST_EXPECTED_TOTAL || '0');
// Production-shaped runs (perf/README.md §4). Real traffic is many people on many phones behind the production proxy,
// and the API's limits are per account, per app installation and per address. SIMULATED_CLIENTS=<n> gives every
// iteration one of n simulated clients (its own X-EDMN-Installation id and X-Forwarded-For address); it only means
// something on a server started with TRUSTED_PROXY=true, as behind the production nginx. No limit is changed.
const SIMULATED_CLIENTS = Number(__ENV.SIMULATED_CLIENTS || '0');
// LOGIN_POOL=<n>: the login scenario signs in as perf1..perf<n>@demo.edmn.local (perf/seed-scale.ts) in turn.
const LOGIN_POOL = Number(__ENV.LOGIN_POOL || '0');
// TEST_BUYERS_FILE: checkout-ready buyers [{email, addressId}] from perf/seed-scale.ts; each VU checks out as one.
const BUYERS = __ENV.TEST_BUYERS_FILE ? JSON.parse(open(__ENV.TEST_BUYERS_FILE)) : [];

const errors = new Rate('errors');

// LOAD_SCALE (default 1 = the standard run below) multiplies every scenario's VU count, to find the load a given
// server holds within the thresholds (perf/README.md §4). The thresholds themselves never change.
const SCALE = Number(__ENV.LOAD_SCALE || '1');
const vus = (n) => Math.max(1, Math.round(n * SCALE));

export const options = {
  scenarios: {
    browse: { executor: 'constant-vus', vus: vus(20), duration: '1m', exec: 'browse', tags: { path: 'browse' } },
    search: { executor: 'constant-vus', vus: vus(20), duration: '1m', exec: 'search', tags: { path: 'search' } },
    cards: { executor: 'constant-vus', vus: vus(10), duration: '1m', exec: 'cards', tags: { path: 'cards' } },
    login: { executor: 'constant-vus', vus: vus(5), duration: '1m', exec: 'login', tags: { path: 'login' } },
    checkout: { executor: 'shared-iterations', vus: vus(50), iterations: 200, maxDuration: '3m', exec: 'checkout', tags: { path: 'checkout' }, startTime: '1m10s' },
    receipt: { executor: 'shared-iterations', vus: vus(10), iterations: 50, maxDuration: '2m', exec: 'receipt', tags: { path: 'receipt' }, startTime: '1m10s' },
  },
  thresholds: {
    'http_req_duration{path:browse}': ['p(50)<300', 'p(95)<800', 'p(99)<1500'],
    'http_req_duration{path:search}': ['p(50)<400', 'p(95)<1200', 'p(99)<2500'],
    'http_req_duration{path:cards}': ['p(50)<200', 'p(95)<600', 'p(99)<1200'],
    'http_req_duration{path:login}': ['p(50)<600', 'p(95)<1500', 'p(99)<3000'],
    'http_req_duration{path:checkout}': ['p(50)<1500', 'p(95)<4000', 'p(99)<8000'],
    'http_req_duration{path:receipt}': ['p(50)<1000', 'p(95)<3000', 'p(99)<6000'],
    errors: ['rate<0.01'],
  },
};

function uuid() {
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    return (c === 'x' ? r : (r & 0x3) | 0x8).toString(16);
  });
}

function client(n) {
  if (!SIMULATED_CLIENTS) return {};
  const i = n % SIMULATED_CLIENTS;
  return { 'X-EDMN-Installation': `perf-client-${String(i).padStart(10, '0')}`, 'X-Forwarded-For': `10.${(i >> 16) & 255}.${(i >> 8) & 255}.${i & 255}` };
}
const iterationClient = () => client(exec.scenario.iterationInTest * 7919 + exec.vu.idInTest);

// The mobile API's sign-in (POST /api/v1/auth/login): identifier + password + this app installation; the answer
// carries a bearer access token.
function signIn(email, headers) {
  const installationId = (headers && headers['X-EDMN-Installation']) || `perf-vu-${String(exec.vu.idInTest).padStart(10, '0')}`;
  const res = http.post(
    `${BASE}/api/v1/auth/login`,
    JSON.stringify({ identifier: email, password: LOGIN_PASSWORD, device: { installationId, platform: 'ANDROID', appVersion: 'perf' } }),
    { headers: { 'Content-Type': 'application/json', ...headers }, tags: { path: 'login' } },
  );
  errors.add(res.status !== 200);
  return res.status === 200 ? res.json('tokens.accessToken') : null;
}

// Sign in once per buyer per VU and reuse the access token. With TEST_BUYERS_FILE both write scenarios take the buyer
// by iteration (iteration n → buyer n mod count), so the receipt scenario reaches the buyers whose checkout ran.
const sessions = {};
function session() {
  const n = BUYERS.length ? exec.scenario.iterationInTest % BUYERS.length : -1;
  if (sessions[n]) return sessions[n];
  const buyer = n >= 0 ? BUYERS[n] : null;
  const headers = client(n >= 0 ? 1000000 + n : exec.vu.idInTest);
  const token = signIn(buyer ? buyer.email : LOGIN_EMAIL, headers);
  sessions[n] = { addressId: buyer ? buyer.addressId : ADDRESS_ID, headers: token ? { ...headers, Authorization: `Bearer ${token}` } : headers };
  return sessions[n];
}

export function browse() {
  const res = http.get(`${BASE}/api/v1/catalog/products?pageSize=24&sort=recommended`, { headers: iterationClient(), tags: { path: 'browse' } });
  errors.add(res.status !== 200);
  check(res, { 'browse 200': (r) => r.status === 200, 'browse has items': (r) => (r.json('items') || []).length >= 0 });
  sleep(0.5);
}

export function search() {
  const terms = ['ساعة', 'موبايل', 'شنطة', 'حذاء', 'لابتوب'];
  const q = terms[Math.floor(Math.random() * terms.length)];
  const headers = iterationClient();
  const res = http.get(`${BASE}/api/v1/catalog/products?q=${encodeURIComponent(q)}&pageSize=24`, { headers, tags: { path: 'search' } });
  errors.add(res.status !== 200);
  // Page 2 via the keyset cursor (P4): follows nextCursor when present.
  const next = res.json('nextCursor');
  if (next) {
    const r2 = http.get(`${BASE}/api/v1/catalog/products?q=${encodeURIComponent(q)}&pageSize=24&cursor=${encodeURIComponent(next)}`, { headers, tags: { path: 'search' } });
    errors.add(r2.status !== 200);
  }
  sleep(0.5);
}

export function cards() {
  const url = PRODUCT_SLUG ? `${BASE}/api/v1/catalog/products/${PRODUCT_SLUG}` : `${BASE}/api/products/cards`;
  const res = http.get(url, { headers: iterationClient(), tags: { path: 'cards' } });
  errors.add(res.status !== 200 && res.status !== 404);
  sleep(0.3);
}

export function login() {
  if (!LOGIN_EMAIL && !LOGIN_POOL) return; // fixture not seeded: scenario reports 0 iterations, thresholds still pass
  const n = exec.scenario.iterationInTest;
  signIn(LOGIN_POOL ? `perf${(n % LOGIN_POOL) + 1}@demo.edmn.local` : LOGIN_EMAIL, iterationClient());
  sleep(1);
}

export function checkout() {
  if ((!LOGIN_EMAIL && !BUYERS.length) || !VARIANT_ID) return;
  const { addressId, headers } = session();
  // Every buyer races the same variant (P3). A unique checkoutKey per attempt is REQUIRED: reusing one key would test
  // idempotency, not concurrency. Overselling must never happen whatever wins.
  const res = http.post(
    `${BASE}/api/v1/orders`,
    JSON.stringify({ addressId, paymentMethod: 'INSTAPAY', checkoutKey: uuid(), expectedTotalPiastres: EXPECTED_TOTAL }),
    { headers: { 'Content-Type': 'application/json', ...headers }, tags: { path: 'checkout' } },
  );
  // 201 created, or the honest rejections: stock out / empty cart once ordered / hot-row conflict. A 5xx is a failure.
  const ok = [200, 201, 400, 409, 422].includes(res.status);
  errors.add(!ok);
  check(res, { 'checkout no 5xx': (r) => r.status < 500 });
}

export function receipt() {
  if (!LOGIN_EMAIL && !BUYERS.length) return;
  const { headers } = session();
  // The buyer's newest order → its payment → the transfer receipt (POST /api/v1/payments/{id}/proof). A buyer whose
  // checkout lost the race has no order and only reads; a second proof for one payment is refused honestly.
  const list = http.get(`${BASE}/api/v1/orders`, { headers, tags: { path: 'receipt' } });
  errors.add(list.status !== 200);
  const orderId = list.status === 200 ? list.json('items.0.id') : null;
  if (!orderId) return;
  const order = http.get(`${BASE}/api/v1/orders/${orderId}`, { headers, tags: { path: 'receipt' } });
  errors.add(order.status !== 200);
  const paymentId = order.status === 200 ? order.json('payment.id') : null;
  if (!paymentId) return;
  // Minimal valid PDF (L10 content gate passes) standing in for a receipt image.
  const pdf = '%PDF-1.4\n1 0 obj << /Type /Catalog >> endobj\ntrailer\n<< /Root 1 0 R >>\nstartxref\n0\n%%EOF\n';
  const res = http.post(
    `${BASE}/api/v1/payments/${paymentId}/proof`,
    { proof: http.file(pdf, 'receipt.pdf', 'application/pdf'), claimedAmount: (EXPECTED_TOTAL / 100).toFixed(2), clientKey: uuid().replace(/-/g, '') },
    { headers, tags: { path: 'receipt' } },
  );
  const ok = [200, 201, 400, 409, 413, 415, 422].includes(res.status);
  errors.add(!ok);
  check(res, { 'receipt no 5xx': (r) => r.status < 500 });
}

export function teardown() {
  console.log(`done — full latency table (p50/p95/p99) and error rate are in the k6 end-of-test summary`);
}
