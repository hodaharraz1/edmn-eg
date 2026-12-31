# Rate limits: current table and proposals

> **Proposal only.** Nothing in this file changes a limit. Every number below that differs from the code is a
> suggestion for the owner to accept or refuse; the code keeps its current values until he says so.

Read from the code on 2026-12-27 (`src/server/api/rate-limit.ts`, `src/server/auth/service.ts`, the module
services). "Window" is a fixed window in seconds.

## 1. Where the counters live

`hit()` (`src/server/auth/rate-limit.ts`) counts in **Redis when `REDIS_URL` is set, and in each server process's
memory otherwise**. Without Redis, every instance has its own counters, so with N instances a client gets up to N
times each limit. A server without Redis says so in its log (`rate_limit.memory_store`) on its first limited
request.

The header comment in `src/server/api/rate-limit.ts` still says "All counters live in PostgreSQL". That was true
before PKG-PERF-01 and no longer is. Fixing the comment is a documentation change only.

## 2. API tiers (every route declares one)

| Tier | Routes | Signed-in user | Anonymous installation | Per IP (anonymous) | Device + IP |
|---|---:|---|---|---|---|
| read | 112 | 300 / 60 | 120 / 60 | 1200 / 60 | 360 / 60 |
| write | 96 | 60 / 60 | 20 / 60 | 300 / 60 | 60 / 60 |
| auth | 7 | 20 / 300 | 20 / 300 | 300 / 300 | 60 / 300 |
| sensitive | 23 | 10 / 900 | 5 / 900 | 100 / 900 | 15 / 900 |
| geo | 2 | 30 / 60 | 15 / 60 | 120 / 60 | 45 / 60 |

- **auth**: login, register, refreshToken, socialSignIn, socialLink, adminLogin, adminRefreshToken.
- **sensitive**: password change, forgot and reset; OTP send and confirm; identity submission (buyer and seller);
  payout accounts and payout requests; returns, escalations and disputes; deal delivery codes and invitations;
  account deletion; admin MFA, step-up and session revocation.

## 3. Limits inside the services (on top of the tier)

| Key | Limit / window | Where |
|---|---|---|
| `register:<ip>` | 10 / 3600 | auth/service.ts |
| `login-ip:<ip>` | 30 / 900 on the web; **300 / 900 from the apps** | auth/service.ts, auth/mobile.ts |
| `login-id:<phone or email>` | 10 / 900, plus the delay and lockout in login-throttle.ts | auth/service.ts |
| `pwreset:<ip>` | 5 / 900 | auth/service.ts |
| `pwchange:<user>` | 5 / 900 | auth/service.ts |
| `totp:<user>` | 8 / 300 | auth/service.ts |
| `verify-send:<user>:<channel>` | 5 / 3600 | auth/service.ts |
| `verify-check:<user>` | 10 / 900 | auth/service.ts |
| `proof:<user>` (payment receipts) | 10 / 3600 | payments/service.ts |
| `topup:<user>` | 10 / 3600 | finance/wallet-topups.ts |
| `deal-create:<user>` | 20 / 86400 | deals/service.ts |
| `deal-otp-verify:<deal>` / `-user:<user>` | 10 / 900, 20 / 900 | deals/service.ts |
| `ticket-open:<user>` | 10 / 3600 | support/service.ts |
| messaging, Q&A, classifieds, safety | per-module `LIMITS` | the module's service.ts |

## 4. Proposals

| # | Proposal | Why | Cost / risk | Owner decision |
|---|---|---|---|---|
| P1 | Production runs with `REDIS_URL` set (shared counters). | Without it every limit above is multiplied by the number of instances. | A paid Redis (or one on the production server). Touches money. | Needed |
| P2 | Apps' **register** limit by IP goes from 10/hour to the same CGNAT-aware shape as app login (e.g. 100/hour per IP, with the installation and device+IP buckets kept). | Egyptian carriers put many subscribers behind one address (the reason app login is already 300 per IP). At launch, an advert that brings many sign-ups from one carrier could refuse real buyers after the tenth in an hour. | Looser per-IP ceiling. The per-installation and device+IP buckets still stop one device from making accounts in bulk. | Needed |
| P3 | Same reasoning for **`pwreset:<ip>`** (5 per 15 min per IP) from the apps: e.g. 50 per 15 min per IP plus a per-phone limit of 3 per hour. | Five people behind one carrier address resetting in the same quarter hour lock out the sixth. A per-phone key is what stops SMS cost, not the IP. | One new key per phone. | Needed |
| P4 | When the client IP is unknown, the IP buckets in §3 fall back to the literal `unknown`, one bucket shared by everyone (e.g. `register:unknown` = 10/hour for the whole platform). The API tiers already skip the IP bucket when it is unknown. Use the same rule here: skip the IP key and rely on the installation and phone keys. | Behind a proxy that drops the client IP, the whole platform could be held to 10 sign-ups an hour. | None. It matches the tier rule already in place. | Needed |
| P5 | Keep `verify-send` at 5/hour per user and channel, and add a daily cap of 10 per phone number. | Each code is an SMS Misr message that costs money. 5/hour per user still allows 120 a day for one account. | One new key. | Recommended |
| P6 | Fix the header comment in `src/server/api/rate-limit.ts` (Postgres to Redis/memory). | It misleads whoever sizes production. | Docs only. | No limit changes |

None of P1–P5 is applied. P6 is a comment, and it waits with the rest so that one approval covers the whole table.
