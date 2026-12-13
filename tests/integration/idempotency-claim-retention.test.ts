import { randomUUID } from 'node:crypto';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { and, eq } from 'drizzle-orm';
import { z } from 'zod';

/**
 * OWASP Top 10:2025 — A10 (Mishandling exceptional conditions) / A06 (Insecure design): a failure AFTER the domain
 * handler returned must not release the idempotency claim, and must not let a later retry run the mutation again.
 *
 * Two things used to be wrong:
 *   1. the claim was DELETED whenever anything in the request failed — including a failure while recording the
 *      successful response (or while validating it against the response contract). By then the side effect existed,
 *      so the client's automatic retry ran the mutation a second time;
 *   2. even when the claim survived, it kept the 60s in-progress lease, so `beginIdempotent` let the next retry TAKE
 *      THE ROW OVER once that lease expired and run the mutation again.
 * Now: released only when the request failed before its handler ran; otherwise held for the full replay window.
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
const PATH_CONTRACT = '/api/v1/__test/idempotent-contract';
const scopeOf = (path: string) => `api:i:${INSTALLATION}:POST ${path}`;

let effects = 0;
let handlerThrows = false;

const base = {
  api: 'mobile' as const,
  method: 'POST' as const,
  tags: ['test'],
  auth: 'none' as const,
  rate: 'write' as const,
  idempotency: 'required' as const,
};

const handler = toHandler(
  defineRoute({
    ...base,
    id: 'testIdempotentClaim',
    path: PATH,
    summary: 'test-only idempotent mutation',
    body: z.object({ amount: z.number().int() }),
    response: z.object({ ok: z.literal(true), effects: z.number().int() }),
    handler: async () => {
      if (handlerThrows) throw new Error('simulated domain failure');
      effects += 1;
      return { ok: true as const, effects };
    },
  }),
);

// The handler succeeds but returns a body the response contract rejects → def.response.parse throws after the effect.
const contractHandler = toHandler(
  defineRoute({
    ...base,
    id: 'testIdempotentContract',
    path: PATH_CONTRACT,
    summary: 'test-only idempotent mutation with a rejecting response contract',
    body: z.object({}),
    response: z.object({ n: z.number().int().max(1) }),
    handler: async () => {
      effects += 1;
      return { n: 5 };
    },
  }),
);

const call = (path: string, h: (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>, key: string, body: unknown = { amount: 1 }) =>
  h(new Request(`http://localhost${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'idempotency-key': key, 'x-edmn-installation': INSTALLATION },
    body: JSON.stringify(body),
  }), { params: Promise.resolve({}) });

const claimRow = async (path: string, key: string) =>
  (await db.select().from(idempotencyKeys).where(and(eq(idempotencyKeys.scope, scopeOf(path)), eq(idempotencyKeys.key, key))))[0];

/** Hours until the held claim's lease ends (the hold is the 24h replay window, not the 60s in-progress lease). */
const hoursHeld = async (path: string, key: string) => {
  const row = await claimRow(path, key);
  return row?.expiresAt ? (row.expiresAt.getTime() - Date.now()) / 3600_000 : -1;
};

beforeEach(() => {
  completeFails.value = false;
  handlerThrows = false;
  effects = 0;
});

describe('idempotency claim survives a failure after the handler returned', () => {
  it('replays the original result for a retried key (baseline behaviour)', async () => {
    const key = `k-${randomUUID()}`;
    const first = await call(PATH, handler, key);
    expect(first.status).toBe(200);
    expect(await first.json()).toEqual({ ok: true, effects: 1 });
    const retry = await call(PATH, handler, key);
    expect(retry.status).toBe(200);
    expect(retry.headers.get('idempotent-replayed')).toBe('true');
    expect(effects).toBe(1); // the mutation ran exactly once
  });

  it('keeps the claim when recording the response fails, and a retry cannot repeat the mutation', async () => {
    const key = `k-${randomUUID()}`;
    completeFails.value = true;
    const failed = await call(PATH, handler, key);
    expect(failed.status).toBe(500);
    expect(effects).toBe(1); // the side effect happened, the response could not be recorded

    const row = await claimRow(PATH, key);
    expect(row).toBeDefined(); // the claim was NOT deleted
    expect(row?.status).toBe('IN_PROGRESS');

    completeFails.value = false;
    const retry = await call(PATH, handler, key);
    expect(retry.status).toBe(409); // idempotency_in_progress — not a second effect
    expect(effects).toBe(1);
  });

  it('the held claim gets the full replay window, not the 60s lease, so a retry a minute later cannot take it over', async () => {
    const key = `k-${randomUUID()}`;
    completeFails.value = true;
    expect((await call(PATH, handler, key)).status).toBe(500);
    expect(effects).toBe(1);
    completeFails.value = false;

    // The hold: ~24 hours out (IDEMPOTENCY_REPLAY_HOURS), not the 60 seconds an in-progress claim carries. A retry
    // one minute later is therefore still inside the lease and gets 409 instead of taking the row over.
    expect(await hoursHeld(PATH, key)).toBeGreaterThan(23);
    const later = await call(PATH, handler, key);
    expect(later.status).toBe(409);
    expect(effects).toBe(1);
    expect((await claimRow(PATH, key))?.status).toBe('IN_PROGRESS');
  });

  it('a response that violates the contract also holds the claim (the effect already happened)', async () => {
    const key = `k-${randomUUID()}`;
    const failed = await call(PATH_CONTRACT, contractHandler, key, {});
    expect(failed.status).toBe(422); // validation_failed from def.response.parse
    expect(effects).toBe(1);

    expect((await claimRow(PATH_CONTRACT, key))?.status).toBe('IN_PROGRESS');
    expect(await hoursHeld(PATH_CONTRACT, key)).toBeGreaterThan(23);
    const retry = await call(PATH_CONTRACT, contractHandler, key, {});
    expect(retry.status).toBe(409);
    expect(effects).toBe(1);
  });

  it('releases the claim when the handler itself failed, so the corrected request can retry with the same key', async () => {
    const key = `k-${randomUUID()}`;
    handlerThrows = true;
    const failed = await call(PATH, handler, key);
    expect(failed.status).toBe(500);
    expect(await claimRow(PATH, key)).toBeUndefined();

    handlerThrows = false;
    const retry = await call(PATH, handler, key);
    expect(retry.status).toBe(200);
    expect(effects).toBe(1);
  });
});
