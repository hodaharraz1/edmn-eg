import { describe, expect, it } from 'vitest';
import {
  SAFE_DEALS_SETTING_KEYS,
  SAFE_DEALS_SETTING_META,
  SETTINGS_SCHEMA,
  type SafeDealsSettingKey,
} from '@/server/modules/settings';

/**
 * The Admin App edits the SAFE-DEALS settings through a contract that publishes their bounds, so the bounds in
 * `SAFE_DEALS_SETTING_META` must be the schema's own: a screen that offered a wider range would let an operator type a
 * value the server refuses, and one that offered a narrower range would hide a legal value.
 */
describe('SAFE-DEALS settings contract', () => {
  it('lists exactly the safeDeals.* keys of the schema', () => {
    const inSchema = (Object.keys(SETTINGS_SCHEMA) as (keyof typeof SETTINGS_SCHEMA)[]).filter((k) => k.startsWith('safeDeals.'));
    expect([...SAFE_DEALS_SETTING_KEYS].sort()).toEqual([...inSchema].sort());
  });

  it('publishes a bound the schema enforces, for every integer setting', () => {
    for (const key of SAFE_DEALS_SETTING_KEYS) {
      const meta = SAFE_DEALS_SETTING_META[key as SafeDealsSettingKey];
      const schema = SETTINGS_SCHEMA[key];
      if (meta.kind === 'enum') {
        for (const option of meta.options) expect(schema.safeParse(option).success, `${key}=${option}`).toBe(true);
        expect(schema.safeParse('NOT_A_VALUE').success, `${key} rejects an unknown value`).toBe(false);
        continue;
      }
      expect(meta.min).not.toBeNull();
      expect(schema.safeParse(meta.min).success, `${key} accepts its minimum`).toBe(true);
      if (meta.min !== null && meta.min > 0) expect(schema.safeParse(meta.min - 1).success, `${key} rejects below its minimum`).toBe(false);
      if (meta.max !== null) {
        expect(schema.safeParse(meta.max).success, `${key} accepts its maximum`).toBe(true);
        expect(schema.safeParse(meta.max + 1).success, `${key} rejects above its maximum`).toBe(false);
      }
    }
  });
});
