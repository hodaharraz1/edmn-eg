import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

/** Both apps ship for iPhone only (no iPad testing yet): every build configuration targets device family 1. */
describe.each(['customer_mobile', 'admin_mobile'])('%s iOS project', (app) => {
  const pbx = readFileSync(`apps/${app}/ios/Runner.xcodeproj/project.pbxproj`, 'utf8');
  it('targets iPhone only in every configuration', () => {
    const all = [...pbx.matchAll(/TARGETED_DEVICE_FAMILY = ([^;]+);/g)].map((m) => m[1].trim());
    expect(all.length).toBeGreaterThanOrEqual(3);
    expect(new Set(all)).toEqual(new Set(['1']));
  });
});
