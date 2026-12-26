/**
 * A `<input type="datetime-local">` sends wall-clock time with no zone ("2026-12-24T18:30"). `new Date()` reads that in
 * the server's zone, which on Vercel is UTC, so an Egyptian user's 6:30 PM became 8:30 PM (9:30 PM in summer time).
 * The deal forms mean Cairo time, so they are read here as Africa/Cairo, daylight saving included.
 */
const CAIRO = 'Africa/Cairo';

/** Minutes Cairo is ahead of UTC at the instant `at`. */
function cairoOffsetMinutes(at: Date): number {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: CAIRO,
    hourCycle: 'h23',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  }).formatToParts(at);
  const n = (t: string) => Number(parts.find((p) => p.type === t)?.value);
  const asUtc = Date.UTC(n('year'), n('month') - 1, n('day'), n('hour'), n('minute'), n('second'));
  return Math.round((asUtc - Math.floor(at.getTime() / 1000) * 1000) / 60000);
}

/**
 * Reads "YYYY-MM-DDTHH:mm" (seconds optional) as Cairo wall-clock time. A value that already carries a zone ("Z" or
 * "+02:00") is taken as is. Anything else gives an invalid Date, which the server's schema refuses.
 */
export function cairoLocalToDate(value: string): Date {
  const v = value.trim();
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?$/.exec(v);
  if (!m) return new Date(/[zZ]|[+-]\d{2}:?\d{2}$/.test(v) ? v : Number.NaN);
  const wall = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] ?? 0));
  // Two passes: the first guess uses the offset at the wall time read as UTC; the second corrects it across a DST edge.
  let guess = wall - cairoOffsetMinutes(new Date(wall)) * 60000;
  guess = wall - cairoOffsetMinutes(new Date(guess)) * 60000;
  return new Date(guess);
}
