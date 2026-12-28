import { describe, expect, it } from 'vitest';
import { uuid } from '@/server/api/schemas';

// iOS sends `UUID.uuidString`, which is upper case. The API compares some ids as text (a quote's pricing version on
// placeOrder, an address in the buyer's list), so an upper-case id was refused as "fees changed" or "address not found".
describe('API uuid schema', () => {
  it('folds an upper-case UUID to the lower case Postgres returns', () => {
    expect(uuid.parse('F71E13A1-4717-4ADB-95AC-431F7FF39DEC')).toBe('f71e13a1-4717-4adb-95ac-431f7ff39dec');
  });

  it('keeps a lower-case UUID as it is and still refuses a non-UUID', () => {
    expect(uuid.parse('f71e13a1-4717-4adb-95ac-431f7ff39dec')).toBe('f71e13a1-4717-4adb-95ac-431f7ff39dec');
    expect(uuid.safeParse('not-a-uuid').success).toBe(false);
  });
});
