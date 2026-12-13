import { randomUUID } from 'node:crypto';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { and, eq } from 'drizzle-orm';
import { z } from 'zod';

/**
 * OWASP Top 10:2025 — A04 (Insecure design) / A10 (Mishandling exceptional conditions): a failure AFTER the domain
 * handler returned must not release the idempotency claim.
 *
 * The transport layer used to delete the Idempotency-Key row whenever anything in the request failed — including a
 * failure while recording the successful response (or while validating it against the response contract). By then the
 * side effect had already happened, so the client's automatic retry ran the mutation a second time. The claim is now
 * released only when the request failed BEFORE its handler completed; afterwards the row stays IN_PROGRESS for its
 * 60s lease, so an immediate retry is answered 409 idempotency_in_progress instead of repeating the effect.
 */

const completeFails = { value: false };

vi.mock('@/server/api/idempotency', async (importOriginal) => {
  const actual = await importOriginal<typeof import('@/server/api/idempotency')>();
  return {
    ...actual,
    completeIdempotent: async (...args: Parameters<typeof actual.completeIdempotent>) => {
      if (completeFails.value) throw new Error('simulated failure while recording the idempotent response');
      return actual.completeIdempotent(...args);
    },
  };
});

import { defineRoute, toHandler } from '@/server/api/http';
import { db } from '@/server/db/client';
import { idempotencyKeys } from '@/server/db/schema';

const INSTALLATION = 'test-idem-install-0123456789';
const PATH = '/api/v1/__test/idempotent-claim';
const SCOPE = `api:i:${INSTALLATION}:POST ${PATH}`;

let effects = 0;
let handlerThrows = false;

const handler = toHandler(
  defineRoute({
    id: 'testIdempotentClaim',
    api: 'mobile',
    method: 'POST',
    path: PATH,
    summary: 'test-only idempotent mutation',
    tags: ['test'],
    auth: 'none',
    rate: 'write',
    idempotency: 'required',
    body: z.object({ amount: z.number().int() }),
    response: z.object({ ok: z.literal(true), effects: z.number().int() }),
    handler: async () => {
      if (handlerThrows) throw new Error('simulated domain failure');
      effects += 1;
      return { ok: true as const, effects };
    },
  }),
);

const call = (key: string, body: unknown = { amount: 1 }) =>
  handler(new Request(`http://localhost${PATH}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'idempotency-key': key, 'x-edmn-installation': INSTALLATION },
    body: JSON.stringify(body),
  }), { params: Promise.resolve({}) });

const claimRow = async (key: string) =>
  (await db.select().from(idempotencyKeys).where(and(eq(idempotencyKeys.scope, SCOPE), eq(idempotencyKeys.key, key))))[0];

beforeEach(() => {
  completeFails.value = false;
  handlerThrows = false;
  effects = 0;
});

describe('idempotency claim survives a failure after the handler returned', () => {
  it('replays the original result for a retried key (baseline behaviour)', async () => {
    const key = `k-${randomUUID()}`;
    const first = await call(key);
    expect(first.status).toBe(200);
    expect(await first.json()).toEqual({ ok: true, effects: 1 });
    const retry = await call(key);
    expect(retry.status).toBe(200);
    expect(retry.headers.get('idempotent-replayed')).toBe('true');
    expect(effects).toBe(1); // the mutation ran exactly once
  });

  it('keeps the claim IN_PROGRESS when recording the response fails, so a retry cannot repeat the mutation', async () => {
    const key = `k-${randomUUID()}`;
    completeFails.value = true;
    const failed = await call(key);
    expect(failed.status).toBe(500);
    expect(effects).toBe(1); // the side effect happened, the response could not be recorded

    const row = await claimRow(key);
    expect(row).toBeDefined(); // the claim was NOT deleted
    expect(row?.status).toBe('IN_PROGRESS');

    completeFails.value = false;
    const retry = await call(key);
    expect(retry.status).toBe(409); // idempotency_in_progress — not a second effect
    expect(effects).toBe(1);
  });

  it('releases the claim when the handler itself failed, so the corrected request can retry with the same key', async () => {
    const key = `k-${randomUUID()}`;
    handlerThrows = true;
    const failed = await call(key);
    expect(failed.status).toBe(500);
    expect(await claimRow(key)).toBeUndefined();

    handlerThrows = false;
    const retry = await call(key);
    expect(retry.status).toBe(200);
    expect(effects).toBe(1);
  });
});
