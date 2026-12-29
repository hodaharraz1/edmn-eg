# Production sheet (launch plan, stage 5)

Everything needed to put EDMN on its own production server, prepared and checked, **waiting for the owner's word**.
Nothing here has been deployed, and no production database, server or account has been created.

## 1. Production is separate from staging

| | Staging | Production |
|---|---|---|
| Web | Vercel project (Hobby), its own `*.vercel.app` address | the owner's server, `edmneg.com` behind the proxy in `deploy/proxy` |
| Database | its own Neon project, marked STAGING | a NEW database (self-hosted or a NEW provider project), marked PRODUCTION by its first migration — `PRODUCTION_DATABASE_PLAN.md` |
| Secrets | Vercel environment variables | `/etc/edmn/production.env` on the server only, generated fresh; never copied from staging |
| Money | `realMoneyEnabled=false` | still off at first deploy; switched on only through `REAL_MONEY_ACTIVATION_GATE.md` |

What keeps them apart is enforced in code, not left to care:

- The first migration marks the database PRODUCTION permanently; a staging-marked database can never become production,
  and a production runtime refuses a staging, test or unmarked database.
- `scripts/check-production-env.ts` refuses staging fingerprints, staging/test database names, placeholders, demo or
  example values, http URLs, and secrets that repeat each other or staging's.
- Staging has no credentials for production, and the production server has none for staging.

**Checked on Dec 29, 2026** (`npx tsx scripts/check-production-env.ts --file <file>`):

| Input | Result |
|---|---|
| `.env.production.example` as committed (every secret still a placeholder) | refused: exit 1, 27 errors (placeholders, short secrets, secrets reused across purposes) |
| the same file filled with freshly generated values and an external database with TLS | accepted: exit 0, 0 errors, 2 warnings — no shared rate-limit store (fine on one web instance) and SMS not configured (an owner item) |
| that filled file with its database pointed at a staging database | refused: exit 1 — "names a test/staging database" |

The filled file was generated for the check and deleted; it held no real secret.

## 2. Error tracking (Sentry): the owner's steps

The platform already records every error internally (Ops page) and, when `ERROR_TRACKING_DSN` is set, forwards a
redacted copy to Sentry: no request bodies, headers, cookies, users, IPs, phone or ID numbers ever leave the server, and
at most one event per error every 10 minutes.

1. Create a free Sentry account (Developer plan) and an organization named after EDMN.
2. Create a project: platform **Node.js**, name `edmn-production`. (Optionally a second, `edmn-staging`.)
3. Project Settings → Client Keys (DSN) → copy the DSN. It starts with `https://`.
4. Send the DSN to the operator through a private channel (not chat, not email in clear, not the repository).
5. The operator adds to `/etc/edmn/production.env`:
   `ERROR_TRACKING_DSN=<the DSN>` and `ERROR_TRACKING_PROVIDER=sentry`, then recreates web and worker so they read it:
   `docker compose -f deploy/compose/docker-compose.prod.yml --env-file /etc/edmn/compose.env up -d web worker`.
   For staging, the same two variables in the Vercel project's environment variables, then a redeploy.
6. Check: `/admin/ops` no longer reports error tracking as "internal only, provider not configured", and the first
   error captured after that appears in Sentry (the Ops page's provider-health line shows the forward succeeding).
7. In Sentry: Alerts → create an alert "a new issue is created" → email the owner and operations.

## 3. Background work runs as its own service

- The production compose file runs `web` and `worker` as two containers from the same image
  (`deploy/compose/docker-compose.prod.yml`); `WORKER_DEDICATED=true` and `INLINE_WORKER=false` keep jobs out of web
  requests.
- The worker container has its own health check (`scripts/worker-health.mjs`): the every-minute outbound flush must
  have succeeded within 180 s.
- `deploy/scripts/watch.sh` (a systemd timer, `edmn-watch.timer`) reports the worker's heartbeat, failing schedules,
  dead letters and the ledger health; a stale heartbeat or an unreachable database is CRITICAL and is posted to
  `WATCH_ALERT_URL`. A healthy run pings `WATCH_HEARTBEAT_URL`, so a dead watcher is noticed too (dead-man's switch).

## 4. Cost alerts

Added in this stage: `docs/runbooks/COST_ALERTS.md`.

- The platform's own usage watch (`scripts/usage-probe.mjs`, run by `watch.sh`): SMS and email sent in 24 h, stored
  files and database size against warning/critical lines; a critical line is alerted through `WATCH_ALERT_URL`.
- The provider alerts the owner switches on in his accounts: server, SMS, email, storage, Vercel, Neon, Sentry.

## 5. Rollback drill on staging

Run on Dec 29, 2026 through Vercel's instant rollback, the same mechanism a bad production web build would use before
the self-hosted server exists (on the server, `deploy/scripts/rollback.sh` re-tags the previous image).

| Step | From → to | Time until the public address served it | Readiness after |
|---|---|---|---|
| Roll back | current build (eb4309c) → previous build (6be9107) | about 5 s after the request was accepted | `/api/ready`: database, migrations, environment, configuration, storage all ok |
| Return | previous → current build | 4.8 s | same, all ok; home and admin sign-in 200 |

How "served" was measured: a fingerprint of the home page's static asset names, polled every second; it changed from
the current build's to the previous one's and back. Both builds share the database schema (migrations are expand-only),
so no data step was needed. Automatic deploys were restored by promoting the current build.

## 6. Ready to deploy, not deployed

The full order is `PRODUCTION_GO_LIVE.md` and `PRODUCTION_DEPLOYMENT.md`. Before the owner's word, the open items are
his: the server purchase, the domain's DNS, SMTP and SMS accounts, the Sentry DSN, push keys (Firebase/APNs), the
settlement account numbers and real staff for the two-person approvals (`OWNER_ONLY_CHECKLIST.md`).
