import { describe, expect, it } from 'vitest';
import {
  buyerDisputeWindowOpen,
  canEscalateNotReceived,
  dealResponseDueAt,
  deliveryDeclarationProblem,
  deliveryEscalationAt,
  feeSplitBalances,
  kycReleaseRequired,
  releaseBasisMatches,
  requiredDeliveryBasis,
  splitCommission,
  usesHandoverOtp,
} from '@/domain/safe-deals';

const at = (iso: string) => new Date(iso);
const H = 3_600_000;

describe('SAFE-DEALS · delivery basis', () => {
  it('keeps the OTP for PRODUCT and the declaration for SERVICE/ADVANCE', () => {
    expect(usesHandoverOtp('PRODUCT')).toBe(true);
    expect(usesHandoverOtp('SERVICE')).toBe(false);
    expect(usesHandoverOtp('ADVANCE')).toBe(false);
    expect(requiredDeliveryBasis('PRODUCT')).toBe('OTP_VERIFIED');
    expect(requiredDeliveryBasis('SERVICE')).toBe('SELLER_DECLARED');
    expect(requiredDeliveryBasis('ADVANCE')).toBe('SELLER_DECLARED');
  });

  it('never accepts the other type\'s evidence at release', () => {
    expect(releaseBasisMatches('PRODUCT', 'OTP_VERIFIED')).toBe(true);
    expect(releaseBasisMatches('PRODUCT', 'SELLER_DECLARED')).toBe(false);
    expect(releaseBasisMatches('SERVICE', 'SELLER_DECLARED')).toBe(true);
    expect(releaseBasisMatches('SERVICE', 'OTP_VERIFIED')).toBe(false);
    expect(releaseBasisMatches('SERVICE', null)).toBe(false);
  });
});

describe('SAFE-DEALS · buyer response window', () => {
  it('PRODUCT is unchanged: max(24h, inspectionDays) after the verified handover', () => {
    const verified = at('2026-12-01T10:00:00Z');
    expect(dealResponseDueAt({ dealType: 'PRODUCT', handoverVerifiedAt: verified, deliveredAt: null, handoverAt: null, inspectionDays: 0, responseWindowHours: 48 })).toEqual(new Date(verified.getTime() + 24 * H));
    expect(dealResponseDueAt({ dealType: 'PRODUCT', handoverVerifiedAt: verified, deliveredAt: null, handoverAt: null, inspectionDays: 3, responseWindowHours: 48 })).toEqual(new Date(verified.getTime() + 72 * H));
    // The configurable window never shortens PRODUCT.
    expect(dealResponseDueAt({ dealType: 'PRODUCT', handoverVerifiedAt: verified, deliveredAt: null, handoverAt: null, inspectionDays: 0, responseWindowHours: 6 })).toEqual(new Date(verified.getTime() + 24 * H));
  });

  it('PRODUCT has no window before a verified handover', () => {
    expect(dealResponseDueAt({ dealType: 'PRODUCT', handoverVerifiedAt: null, deliveredAt: at('2026-12-01T10:00:00Z'), handoverAt: null, inspectionDays: 2, responseWindowHours: 48 })).toBeNull();
  });

  it('SERVICE runs from the declaration', () => {
    const delivered = at('2026-12-01T10:00:00Z');
    expect(dealResponseDueAt({ dealType: 'SERVICE', handoverVerifiedAt: null, deliveredAt: delivered, handoverAt: null, inspectionDays: 2, responseWindowHours: 48 })).toEqual(new Date(delivered.getTime() + 48 * H));
  });

  it('ADVANCE runs from the later of declaration and agreed handover', () => {
    const delivered = at('2026-12-01T10:00:00Z');
    const later = at('2026-12-03T10:00:00Z');
    const earlier = at('2026-11-30T10:00:00Z');
    expect(dealResponseDueAt({ dealType: 'ADVANCE', handoverVerifiedAt: null, deliveredAt: delivered, handoverAt: later, inspectionDays: 2, responseWindowHours: 48 })).toEqual(new Date(later.getTime() + 48 * H));
    expect(dealResponseDueAt({ dealType: 'ADVANCE', handoverVerifiedAt: null, deliveredAt: delivered, handoverAt: earlier, inspectionDays: 2, responseWindowHours: 48 })).toEqual(new Date(delivered.getTime() + 48 * H));
  });

  it('has no window before the seller declared delivery', () => {
    expect(dealResponseDueAt({ dealType: 'SERVICE', handoverVerifiedAt: null, deliveredAt: null, handoverAt: null, inspectionDays: 2, responseWindowHours: 48 })).toBeNull();
    expect(dealResponseDueAt({ dealType: 'ADVANCE', handoverVerifiedAt: null, deliveredAt: null, handoverAt: at('2026-12-03T10:00:00Z'), inspectionDays: 2, responseWindowHours: 48 })).toBeNull();
  });
});

describe('SAFE-DEALS · non-delivery escalation', () => {
  const deadline = at('2026-12-05T10:00:00Z');

  it('PRODUCT never escalates from ACTIVE', () => {
    expect(deliveryEscalationAt({ dealType: 'PRODUCT', deliveryDeadline: deadline, handoverAt: null, graceHours: 24 })).toBeNull();
    expect(canEscalateNotReceived({ dealType: 'PRODUCT', status: 'ACTIVE', deliveredAt: null, escalationAt: new Date(deadline.getTime() + 24 * H), now: new Date(deadline.getTime() + 999 * H) })).toBe(false);
  });

  it('SERVICE opens after deliverBy + grace, ADVANCE after handoverAt + grace', () => {
    expect(deliveryEscalationAt({ dealType: 'SERVICE', deliveryDeadline: deadline, handoverAt: null, graceHours: 24 })).toEqual(new Date(deadline.getTime() + 24 * H));
    const handover = at('2026-12-06T10:00:00Z');
    expect(deliveryEscalationAt({ dealType: 'ADVANCE', deliveryDeadline: deadline, handoverAt: handover, graceHours: 24 })).toEqual(new Date(handover.getTime() + 24 * H));
  });

  it('is closed before the deadline, closed once delivered, and open only from ACTIVE', () => {
    const escalationAt = new Date(deadline.getTime() + 24 * H);
    expect(canEscalateNotReceived({ dealType: 'SERVICE', status: 'ACTIVE', deliveredAt: null, escalationAt, now: new Date(deadline.getTime() + 1 * H) })).toBe(false);
    expect(canEscalateNotReceived({ dealType: 'SERVICE', status: 'ACTIVE', deliveredAt: at('2026-12-04T10:00:00Z'), escalationAt, now: new Date(deadline.getTime() + 999 * H) })).toBe(false);
    expect(canEscalateNotReceived({ dealType: 'SERVICE', status: 'DELIVERED', deliveredAt: null, escalationAt, now: new Date(deadline.getTime() + 999 * H) })).toBe(false);
    expect(canEscalateNotReceived({ dealType: 'SERVICE', status: 'ACTIVE', deliveredAt: null, escalationAt, now: new Date(deadline.getTime() + 25 * H) })).toBe(true);
  });
});

describe('SAFE-DEALS · dispute window', () => {
  const due = at('2026-12-10T10:00:00Z');

  it('PRODUCT is never cut off', () => {
    expect(buyerDisputeWindowOpen({ dealType: 'PRODUCT', buyerResponseDueAt: due, now: new Date(due.getTime() + 999 * H) })).toBe(true);
  });

  it('SERVICE/ADVANCE close after the response deadline', () => {
    expect(buyerDisputeWindowOpen({ dealType: 'SERVICE', buyerResponseDueAt: due, now: new Date(due.getTime() - 1 * H) })).toBe(true);
    expect(buyerDisputeWindowOpen({ dealType: 'ADVANCE', buyerResponseDueAt: due, now: new Date(due.getTime() + 1 * H) })).toBe(false);
  });

  it('stays open while no deadline was ever computed', () => {
    expect(buyerDisputeWindowOpen({ dealType: 'SERVICE', buyerResponseDueAt: null, now: new Date() })).toBe(true);
  });
});

describe('SAFE-DEALS · declaration evidence', () => {
  it('requires a note and one proof for SERVICE/ADVANCE only', () => {
    expect(deliveryDeclarationProblem('SERVICE', 'تم', 1)).toBeTruthy();
    expect(deliveryDeclarationProblem('SERVICE', 'تم التسليم', 0)).toBeTruthy();
    expect(deliveryDeclarationProblem('SERVICE', 'تم التسليم', 1)).toBeNull();
    expect(deliveryDeclarationProblem('PRODUCT', '', 0)).toBeNull();
  });
});

describe('SAFE-DEALS · money rules', () => {
  it('the fee split must add up to the piastre (odd piastre stays on the seller)', () => {
    expect(feeSplitBalances(0, 4_500, 4_500)).toBe(true);
    expect(feeSplitBalances(2_250, 2_250, 4_500)).toBe(true);
    expect(feeSplitBalances(2_251, 2_249, 4_500)).toBe(true);
    expect(feeSplitBalances(2_250, 2_249, 4_500)).toBe(false);
  });

  it('requires an approved identity only above the release threshold', () => {
    expect(kycReleaseRequired(2_000_001, 2_000_000, false)).toBe(true);
    expect(kycReleaseRequired(2_000_000, 2_000_000, false)).toBe(false);
    expect(kycReleaseRequired(5_000_000, 2_000_000, true)).toBe(false);
  });
});

describe('SAFE-DEALS · SERVICE/ADVANCE commission', () => {
  it('applies the percentage per payer and keeps the split exact', () => {
    expect(splitCommission(400_000, 500, 'SELLER')).toEqual({ bps: 500, payer: 'SELLER', total: 20_000, buyer: 0, seller: 20_000 });
    expect(splitCommission(400_000, 500, 'BUYER')).toEqual({ bps: 500, payer: 'BUYER', total: 20_000, buyer: 20_000, seller: 0 });
    expect(splitCommission(400_000, 500, 'SPLIT')).toEqual({ bps: 500, payer: 'SPLIT', total: 20_000, buyer: 10_000, seller: 10_000 });
  });

  it('puts the odd piastre on the seller so the two shares always add up', () => {
    const odd = splitCommission(99_999, 333, 'SPLIT');
    expect(odd.total).toBe(3_330); // 9,999.99 × 3.33% = 332.99967 EGP → 3,330 piastres
    expect(odd.buyer + odd.seller).toBe(odd.total);
    expect(odd.seller).toBeLessThanOrEqual(odd.buyer);
    const single = splitCommission(1, 5000, 'SPLIT'); // 1 piastre at 50% → 1 total, buyer 1, seller 0
    expect(single.buyer + single.seller).toBe(single.total);
  });

  it('treats a zero rate as no fee and clamps out-of-range input', () => {
    expect(splitCommission(500_000, 0, 'SELLER').total).toBe(0);
    expect(splitCommission(500_000, 9000, 'SELLER').bps).toBe(5000);
    expect(splitCommission(500_000, -5, 'SELLER').bps).toBe(0);
  });
});
