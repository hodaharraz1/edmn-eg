import { execSync } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

/** Fresh database for every E2E run: reset → migrate → reference + demo seed (real domain flows). */
export default function globalSetup() {
  // Remote runs (staging) must NEVER reset or reseed the target database.
  if (process.env.E2E_BASE_URL) return;
  // PKG-QA-FIXES-06: one session cache per run, so each demo account signs in once for the whole suite instead of
  // once per spec file (the production per-account login limit is not relaxed for tests). The directory is new on
  // every run and removed at teardown, so a session from an earlier run can never be reused; the helpers refuse a
  // non-local target regardless. An E2E_AUTH_DIR set by the caller is respected as-is.
  const authDir = process.env.E2E_AUTH_DIR ?? join(tmpdir(), `edmn-e2e-auth-${Date.now()}-${process.pid}`);
  process.env.E2E_AUTH_DIR = authDir;
  mkdirSync(authDir, { recursive: true });
  writeFileSync('.e2e-auth-run', authDir);
  const DATABASE_URL = process.env.E2E_DATABASE_URL ?? 'postgresql://edmn:edmn@localhost:5432/edmn_e2e';
  if (!/localhost|127\.0\.0\.1/.test(DATABASE_URL)) throw new Error('E2E database must be local');
  const env = { ...process.env, DATABASE_URL, STORAGE_LOCAL_ROOT: './.e2e-storage', NODE_ENV: 'development' as const };
  rmSync('.e2e-storage', { recursive: true, force: true });
  for (const cmd of ['npm run -s db:reset', 'npm run -s db:migrate', 'npm run -s db:seed:demo']) execSync(cmd, { stdio: 'inherit', env });
}
