# Cost alerts

Two layers, because each catches what the other cannot.

1. **The platform's own usage watch** (in the repository, on from the first deploy). `scripts/usage-probe.mjs` counts,
   read-only, what turns into a bill: SMS and email handed to the providers in the last 24 hours, the bytes of stored
   files, and the database size. `deploy/scripts/watch.sh` runs it every few minutes; a value above its critical line is
   sent to `WATCH_ALERT_URL` with the other critical checks. It never blocks a send or changes a limit.
2. **The providers' own billing alerts** (in the owner's accounts). They see the money, including usage the platform
   cannot count (bandwidth, compute minutes, a provider's price change). They can only be switched on by the account
   owner.

## 1. The platform's usage lines

Set in `/etc/edmn/production.env` (worker and web read the same file). Defaults are sized for the pilot (5–10 sellers);
raise them as traffic grows, never remove them.

| Measure | Variable (warning / critical) | Default | What a crossing usually means |
|---|---|---|---|
| SMS sent in 24 h | `USAGE_SMS24H_WARN` / `USAGE_SMS24H_CRIT` | 300 / 1000 | an OTP loop or abuse of a code-sending form |
| Email sent in 24 h | `USAGE_EMAIL24H_WARN` / `USAGE_EMAIL24H_CRIT` | 2000 / 10000 | a notification storm or a sign-up spam wave |
| Stored files (GB) | `USAGE_STORAGEGB_WARN` / `USAGE_STORAGEGB_CRIT` | 20 / 40 | an upload flood, or growth that needs a bigger plan |
| Database size (GB) | `USAGE_DATABASEGB_WARN` / `USAGE_DATABASEGB_CRIT` | 5 / 8 | growth, or a table that is not being trimmed |

Check by hand on the server: `docker compose … exec -T worker node scripts/usage-probe.mjs --json`.
Exit codes: 0 under every warning line, 1 a warning, 3 a critical, 2 database unreachable.

## 2. Provider alerts the owner switches on

Each is a setting in the owner's own account; nothing in the repository can do it. Turn every one on before the first
real customer.

| Provider | Where | Set |
|---|---|---|
| Production server | the hosting provider's billing page | a monthly budget alert at the plan price + 20 %, and a bandwidth/traffic alert if the plan meters it |
| SMS provider (OTP) | the SMS provider's dashboard | a low-balance alert (prepaid) or a monthly spend alert, plus the provider's own daily send cap if it offers one |
| Email (SMTP) | the email provider's dashboard | a monthly volume alert at 80 % of the plan |
| Object storage (if not on the server disk) | the storage provider's billing page | a monthly budget alert; storage and egress |
| Vercel (staging) | Settings → Billing (team) → Spend Management | the Hobby plan has no paid usage: it pauses at its limits. On a paid plan, set a spend amount with "pause projects" on |
| Neon (staging database) | the project's Billing → usage alerts | an alert on compute hours and storage; the free tier suspends compute at its limits |
| Error tracking (Sentry) | Settings → Subscription → Spend allocation / quota | keep the free plan's quota; the platform already sends at most one event per error per 10 minutes |
| Apple / Google developer accounts | — | yearly fees only, no metered usage |

## 3. Who receives the alerts

- `WATCH_ALERT_URL`: a webhook (Slack, Discord or an ntfy relay) that reaches the operations person on duty.
- Provider alerts: the owner's email, and the operations email if the provider allows a second recipient.

## 4. When an alert fires

1. Read the line: which measure and by how much.
2. SMS or email storm: open the Ops page's error list and the outbound queue; look for one recipient or one form
   repeating. The send paths already have their own rate limits; if one is being worked around, raise it as a security
   incident (`INCIDENT_RESPONSE.md`) rather than changing a limit by hand.
3. Storage or database growth: compare with yesterday's backup manifest row counts (`DATABASE_BACKUP.md`).
4. A provider bill alert with no platform line crossed: the provider is counting something the platform does not
   (bandwidth, a price change). Check the provider's usage page.
