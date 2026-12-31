import { describe, expect, it } from 'vitest';
// @ts-expect-error -- a plain .mjs ops script without type declarations
import { assess, DEFAULTS, level, thresholds } from '../../scripts/usage-probe.mjs';

describe('usage probe (cost watch)', () => {
  it('reads thresholds from the environment and falls back on missing or invalid numbers', () => {
    expect(thresholds('sms24h', {})).toEqual(DEFAULTS.sms24h);
    expect(thresholds('sms24h', { USAGE_SMS24H_WARN: '50', USAGE_SMS24H_CRIT: '200' })).toEqual({ warn: 50, crit: 200 });
    expect(thresholds('storageGb', { USAGE_STORAGEGB_WARN: 'lots', USAGE_STORAGEGB_CRIT: '-1' })).toEqual(DEFAULTS.storageGb);
    expect(thresholds('email24h', { USAGE_EMAIL24H_WARN: '' })).toEqual(DEFAULTS.email24h);
  });

  it('grades a value against its lines, the critical line included', () => {
    const t = { warn: 10, crit: 20 };
    expect(level(9, t)).toBe('OK');
    expect(level(10, t)).toBe('WARN');
    expect(level(20, t)).toBe('CRIT');
  });

  it('exits 0 when everything is under its warning line, 1 for a warning and 3 for a critical', () => {
    const calm = { sms24h: 0, email24h: 0, storageGb: 0, databaseGb: 0.02 };
    expect(assess(calm, {}).exitCode).toBe(0);
    expect(assess({ ...calm, storageGb: 25 }, {}).exitCode).toBe(1);
    const storm = assess({ ...calm, sms24h: 1500, storageGb: 25 }, {});
    expect(storm.exitCode).toBe(3);
    expect(storm.checks.sms24h).toMatchObject({ value: 1500, level: 'CRIT' });
    expect(storm.checks.storageGb.level).toBe('WARN');
  });
});
