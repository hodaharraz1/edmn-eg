import { describe, expect, it } from 'vitest';
import { cairoLocalToDate } from '@/lib/cairo-time';

describe('cairoLocalToDate', () => {
  it('reads winter wall-clock time as UTC+2', () => {
    expect(cairoLocalToDate('2026-12-24T18:30').toISOString()).toBe('2026-12-24T16:30:00.000Z');
  });

  it('reads summer wall-clock time as UTC+3 (Egypt keeps daylight saving)', () => {
    expect(cairoLocalToDate('2026-07-15T18:30').toISOString()).toBe('2026-07-15T15:30:00.000Z');
  });

  it('accepts seconds', () => {
    expect(cairoLocalToDate('2026-12-24T18:30:15').toISOString()).toBe('2026-12-24T16:30:15.000Z');
  });

  it('keeps a value that already names its zone', () => {
    expect(cairoLocalToDate('2026-12-24T18:30:00Z').toISOString()).toBe('2026-12-24T18:30:00.000Z');
    expect(cairoLocalToDate('2026-12-24T18:30:00+02:00').toISOString()).toBe('2026-12-24T16:30:00.000Z');
  });

  it('gives an invalid date for empty or malformed input, so the schema refuses it', () => {
    expect(Number.isNaN(cairoLocalToDate('').getTime())).toBe(true);
    expect(Number.isNaN(cairoLocalToDate('tomorrow').getTime())).toBe(true);
  });
});
