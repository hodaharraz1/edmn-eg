#!/usr/bin/env node
/**
 * Usage probe (self-hosted deployment): READ-ONLY. The platform's own view of what costs money, so a runaway (an OTP
 * loop, a spam wave, an upload flood) is seen the same day, not on the provider's invoice.
 *
 *   node scripts/usage-probe.mjs            → exit 0 under every warning line, 1 a warning crossed, 3 a critical crossed,
 *                                              2 database unreachable
 *   node scripts/usage-probe.mjs --json     → also prints a JSON summary (counts and sizes only, no record values)
 *
 * Measures, over the last 24 hours unless said otherwise:
 *   sms24h      SMS handed to the provider (outbound_messages, channel SMS, sent in the window)
 *   email24h    emails handed to the provider (outbound_messages, channel EMAIL)
 *   storageGb   bytes of every file not deleted (files.size_bytes): the object store's bill
 *   databaseGb  pg_database_size of the current database
 *
 * Thresholds come from the environment (USAGE_<NAME>_WARN / USAGE_<NAME>_CRIT, e.g. USAGE_SMS24H_CRIT=1000); the
 * defaults below are sized for the pilot (5-10 sellers) and are meant to be raised as traffic grows. This probe only
 * reports: it never blocks a send, changes a limit or deletes anything. deploy/scripts/watch.sh turns a critical line
 * into a WATCH_ALERT_URL message. Provider-side spend alerts are still needed (docs/runbooks/COST_ALERTS.md).
 */
import pg from 'pg';

export const DEFAULTS = {
  sms24h: { warn: 300, crit: 1000 },
  email24h: { warn: 2000, crit: 10000 },
  storageGb: { warn: 20, crit: 40 },
  databaseGb: { warn: 5, crit: 8 },
};

/** The threshold pair for one measure: the environment's numbers when they are valid, else the default. */
export function thresholds(name, env = process.env) {
  const key = name.toUpperCase();
  const pick = (suffix, fallback) => {
    const raw = env[`USAGE_${key}_${suffix}`];
    const n = raw === undefined || raw === '' ? NaN : Number(raw);
    return Number.isFinite(n) && n >= 0 ? n : fallback;
  };
  return { warn: pick('WARN', DEFAULTS[name].warn), crit: pick('CRIT', DEFAULTS[name].crit) };
}

/** OK / WARN / CRIT for one value. */
export function level(value, { warn, crit }) {
  if (value >= crit) return 'CRIT';
  if (value >= warn) return 'WARN';
  return 'OK';
}

/** The probe's verdict from measured values: per-measure levels and the exit code. */
export function assess(values, env = process.env) {
  const checks = Object.fromEntries(
    Object.entries(values).map(([name, value]) => {
      const t = thresholds(name, env);
      return [name, { value, warn: t.warn, crit: t.crit, level: level(value, t) }];
    }),
  );
  const levels = Object.values(checks).map((c) => c.level);
  const exitCode = levels.includes('CRIT') ? 3 : levels.includes('WARN') ? 1 : 0;
  return { checks, exitCode };
}

async function main() {
  const json = process.argv.includes('--json');
  const client = new pg.Client({ connectionString: process.env.DATABASE_URL, connectionTimeoutMillis: 5000, statement_timeout: 10000 });
  try {
    await client.connect();
    await client.query('begin transaction read only');
    const sent = await client.query(
      `select channel, count(*)::int n from outbound_messages
        where sent_at > now() - interval '24 hours' and status in ('SENT', 'DELIVERED', 'BOUNCED') group by channel`,
    );
    const storage = await client.query(`select coalesce(sum(size_bytes), 0)::float8 b from files where deleted_at is null`);
    const db = await client.query(`select pg_database_size(current_database())::float8 b`);
    await client.query('rollback');
    await client.end();
    const by = Object.fromEntries(sent.rows.map((r) => [r.channel, r.n]));
    const gb = (b) => Math.round((b / 1024 ** 3) * 100) / 100;
    const result = assess({ sms24h: by.SMS ?? 0, email24h: by.EMAIL ?? 0, storageGb: gb(storage.rows[0].b), databaseGb: gb(db.rows[0].b) });
    if (json) console.log(JSON.stringify(result.checks));
    process.exit(result.exitCode);
  } catch {
    if (json) console.log(JSON.stringify({ error: 'database unreachable or not migrated' }));
    await client.end().catch(() => {});
    process.exit(2);
  }
}

if (import.meta.url === `file://${process.argv[1]}`) await main();
