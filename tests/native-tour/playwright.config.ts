import { defineConfig, devices } from '@playwright/test';

/**
 * The staff side of the native purchase tour (scripts/native/tour-server.sh): a real browser on the web admin and
 * the seller dashboard, beside the customer app on the emulator, against the tour's own local server. It never
 * starts a server and never reaches a shared one: the base URL must be local (checked in staff.spec.ts).
 *
 *   TOUR_BASE_URL=http://localhost:3000 E2E_DATABASE_URL=<tour db> npx playwright test -c tests/native-tour/playwright.config.ts
 */
const executablePath = process.env.PLAYWRIGHT_CHROMIUM_PATH ?? (process.env.PLAYWRIGHT_BROWSERS_PATH === '/opt/pw-browsers' ? '/opt/pw-browsers/chromium' : undefined);

export default defineConfig({
  testDir: '.',
  testMatch: 'staff.spec.ts',
  // The staff wait on the buyer in the app, step by step: the whole purchase, end to end.
  timeout: Number(process.env.TOUR_STAFF_MINUTES ?? 45) * 60_000,
  expect: { timeout: 30_000 },
  workers: 1,
  retries: 0,
  reporter: [['list']],
  use: {
    baseURL: process.env.TOUR_BASE_URL ?? 'http://localhost:3000',
    locale: 'ar-EG',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    launchOptions: executablePath ? { executablePath } : {},
  },
  outputDir: process.env.TOUR_STAFF_OUT ?? 'test-results/native-tour',
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'], locale: 'ar-EG' } }],
});
