import { readdirSync, readFileSync, statSync } from 'node:fs';
import path from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * HELP-01: every «؟» in the native apps explains something. A screen names its help by key: `.azmnScreen("x")` and
 * `AzmnHelpButton(key: "x")` on iOS, `R.string.x_help` on Android. Each must have an `xHelp` explanation in both ARBs,
 * or the button would open the raw key.
 */
const ROOT = path.resolve(import.meta.dirname, '../..');
function walk(dir: string, exts: RegExp, out: string[] = []): string[] {
  for (const e of readdirSync(dir)) {
    const p = path.join(dir, e);
    if (statSync(p).isDirectory()) walk(p, exts, out);
    else if (exts.test(e)) out.push(p);
  }
  return out;
}
const camel = (snake: string) => snake.replace(/_([a-z0-9])/g, (_, c: string) => c.toUpperCase());
const arb = (locale: string) =>
  JSON.parse(readFileSync(path.join(ROOT, `packages/edmn_design/lib/l10n/app_${locale}.arb`), 'utf8')) as Record<string, unknown>;

const iosSources = walk(path.join(ROOT, 'native/ios/Apps/AzmnCustomer/Sources'), /\.swift$/).map((p) => readFileSync(p, 'utf8'));
const androidSources = walk(path.join(ROOT, 'native/android/app/customer/src/main/kotlin'), /\.kt$/).map((p) =>
  readFileSync(p, 'utf8'),
);

const iosKeys = new Set<string>();
for (const s of iosSources) {
  for (const m of s.matchAll(/\.azmnScreen\("([A-Za-z0-9]+)"\)/g)) iosKeys.add(m[1]);
  for (const m of s.matchAll(/AzmnHelpButton\(key: "([A-Za-z0-9]+)"\)/g)) iosKeys.add(m[1]);
  // A computed title returns its keys from a `titleKey` switch; each `return "x"` there is a screen title too.
  for (const block of s.matchAll(/var titleKey: String \{([\s\S]*?)\n {4}\}/g)) {
    for (const m of block[1].matchAll(/return "([A-Za-z0-9]+)"/g)) iosKeys.add(m[1]);
  }
}
const androidKeys = new Set<string>();
for (const s of androidSources) for (const m of s.matchAll(/R\.string\.([a-z0-9_]+)_help\b/g)) androidKeys.add(camel(m[1]));

describe('native «؟» help', () => {
  it('finds the help on both platforms', () => {
    expect(iosKeys.size).toBeGreaterThan(50);
    expect(androidKeys.size).toBeGreaterThan(50);
  });
  for (const locale of ['ar', 'en']) {
    it(`every help key has an explanation in app_${locale}.arb`, () => {
      const strings = arb(locale);
      const missing = [...new Set([...iosKeys, ...androidKeys])].filter((k) => typeof strings[`${k}Help`] !== 'string');
      expect(missing).toEqual([]);
    });
  }
  it('every iOS screen with a «؟» has a title in the ARB', () => {
    const strings = arb('ar');
    const screens = iosSources.flatMap((s) => [...s.matchAll(/\.azmnScreen\("([A-Za-z0-9]+)"\)/g)].map((m) => m[1]));
    expect(screens.filter((k) => typeof strings[k] !== 'string')).toEqual([]);
  });
});
