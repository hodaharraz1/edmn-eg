# Database Restore (isolated) + Post-Restore Financial Verification

> For **self-hosted production** the authoritative backup/restore procedure is `docs/runbooks/SELF_HOSTED_DEPLOYMENT.md` §6, `restore-drill.sh` and `restore-database.sh` (see `DISASTER_RECOVERY.md`). This page is kept for the verification checklists and audit history.

## Rule
A restore **always** targets a NEW, ISOLATED database (provider branch or a local `edmn_restore_drill_*`). Never restore over staging or production. Never run the app with real messaging/payout drivers against a restored copy.

## Scripted drill (local / non-production) — `scripts/restore-drill.ts`
```
npx tsx scripts/restore-drill.ts --source postgresql://edmn:edmn@localhost:5432/edmn_e2e
```
pg_dump → new local DB `edmn_restore_drill_<ts>` (refuses non-local sources, existing targets, names without `restore_drill`) → verification → JSON evidence in `drills/` → drop (unless `--keep`).

## Provider drill (owner, before real money)
1. Neon: create a branch from a timestamp (e.g. 1 h ago). Never reset the live branch.
2. Point a throw-away deployment (EDMN_ENVIRONMENT=staging-like, log drivers) or run verification SQL directly.
3. Run the checklist below, record timings (actual RTO) and data gap (actual RPO), sign off, delete the branch.
4. Only then a reviewed change may remove `RESTORE_DRILL` / `BACKUP_VERIFIED` from `KNOWN_PRODUCTION_BLOCKERS`.

## Post-restore verification checklist (all must match the source at the restore point)
| Check | How |
|---|---|
| Schema / migrations | `count(*) from drizzle.__drizzle_migrations` = expected |
| Row counts | users, sellers, orders, seller_orders, payments, journal_entries, journal_lines, ledger_accounts, financial_approvals, financial_movement_requests, withdrawal_requests, withdrawal_allocations, refunds, deal_payouts, external_deals, user_identity_verifications, receiving_destinations, seller_payout_methods, files, stored_objects, pricing_*, audit_logs |
| Ledger debits / credits / difference | Σ debit = Σ credit, difference 0; `ledger_hash` identical |
| Drift | stored balances = Σ lines (projection_drift 0) |
| Duplicates | duplicate business events 0 |
| Approvals | financial_approvals count identical |
| Withdrawal allocations | Σ allocations = withdrawal amount for every allocated withdrawal |
| Refund snapshots | refunds count identical; refund fee snapshots intact |
| Seller source attribution | seller-scoped ledger accounts identical (MARKETPLACE / PROTECTED_DEAL attribution) |
| Identity metadata | identity cases + document references identical (documents stay encrypted/private) |
| Document references | every `files` row has its object (`scripts/storage-verify.ts`) with matching sha256 |
| Pricing snapshots | seller_orders / external_deals pricing snapshot hashes identical (history never rewritten) |
| Then | `runLedgerHealthCheck` on the restored copy = OK/WARNING |

## Latest drill evidence (local, Batch 2)
Isolated local restore of the E2E database: **PASS**, 0 diffs; debits = credits = 17,484,642; drift 0; duplicates 0; allocation mismatch 0; dump 2.1 s + restore 2.2 s. This proves the procedure and the verification, **not** production backups.

## Latest drill evidence (local, production-sized copy — Stage 6, 29 Dec 2026)
Same steps as `deploy/scripts/restore-drill.sh`, run by hand on this box: no server bought, no new infrastructure, **cost 0**.

1. Manifest taken just before the dump (tables, migrations, row counts, ledger totals, pricing / system-settings hashes).
2. `pg_dump -Fc` of the local copy (20,014 products, 24,779 variants, 515 accounts, 43 orders), then encrypted with `age` to a fresh **offline key** generated for the drill. The plain dump was shredded right away, so only the encrypted file was left.
3. Decrypted with the offline key; the sha256 of the decrypted dump matched the plain sha256 recorded in step 2.
4. Restored into a **brand-new, separate PostgreSQL 16 instance** (its own data directory, port and random password, bound to 127.0.0.1). The source database was never connected to during the restore.
5. Verified: manifest identical (tables 164, migrations 55, every row count, ledger debits = credits = 13,186,842, both hashes). `prod-acceptance --db-only --drill`: READ_ONLY, MIGRATIONS 55 = 55, LEDGER_BALANCED, all 24 financial invariants 0, Real Money OFF — PASS.
6. Destroyed the instance, the decrypted file and the drill key.

| Measure | Result |
|---|---|
| Backup + encrypt | 0.9 s (5.2 MB encrypted) |
| Decrypt + restore into a fresh instance | 3.1 s (first run, with instance creation: 4.1 s) |
| pg_restore errors | 0 |
| Manifest | identical |
| Expected FAILs | `DB_MARKER` (UNMARKED) and `NO_DEMO_ACCOUNTS` (515): this copy is demo data. The drill script refuses to call a copy production when it isn't, which is the right answer. |

**Found by the drill and fixed:** the first run showed `RESERVATION_DRIFT = 1904`. The cause was the perf seed (`perf/seed-scale.ts`): it copied each variant's `reserved` count without its reservations. Copies now start with `reserved = 0`, and a re-check showed drift 0 with the original reservations intact. It was a test-data bug, not an application bug, and the invariant caught it as designed.

This proves the procedure on a production-sized copy. It does **not** prove production backups: the first real drill runs on the production server after go-live (`restore-drill.sh` on the encrypted nightly backup, with the offline key brought in temporarily).
