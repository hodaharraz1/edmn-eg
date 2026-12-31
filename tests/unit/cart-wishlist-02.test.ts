import { describe, expect, it } from 'vitest';
import { cartOut } from '@/server/modules/mobile/buyer';
import type { PricedCart, PricedLine } from '@/server/modules/commerce/pricing';

/**
 * CART-WISHLIST-02: the app moves a cart line to the wishlist by product id. The priced line already carries it, and the
 * cart's read model is the only thing the app sees, so the id has to survive `cartOut` unchanged — a wrong id there
 * would put a different product in the wishlist, and the buyer would only notice at checkout of that other product.
 */
const line = (productId: string, variantId: string): PricedLine => ({
  variantId,
  productId,
  productSlug: 'chair',
  title: 'كرسي',
  variantLabel: 'أسود',
  sku: 'SKU-1',
  condition: 'NEW',
  categoryId: null,
  imageKey: null,
  imageFileId: null,
  unitPrice: 100_00,
  compareAtPrice: null,
  quantity: 1,
  lineTotal: 100_00,
  available: 5,
  priceSeen: undefined,
  issues: [],
  returnPolicy: { type: 'NONE', windowDays: null, conditions: [], shippingPayer: 'BUYER', notes: '' },
  fee: null,
  flash: null,
});

const cart = (lines: PricedLine[]): PricedCart => ({
  groups: [
    {
      sellerId: 'seller-1',
      storeName: 'متجر',
      storeSlug: 'store',
      storeVerified: false,
      lines,
      merchandiseSubtotal: lines.reduce((sum, l) => sum + l.lineTotal, 0),
      shippingFee: 0,
      freeShippingApplied: true,
      etaMinDays: null,
      etaMaxDays: null,
      processingDays: 1,
      buyerFee: 0,
      sellerFee: 0,
      total: lines.reduce((sum, l) => sum + l.lineTotal, 0),
      quote: null,
      shippingCharged: 0,
      discount: 0,
    },
  ],
  merchandiseTotal: lines.reduce((sum, l) => sum + l.lineTotal, 0),
  shippingTotal: 0,
  discountTotal: 0,
  buyerFeeTotal: 0,
  sellerFeeTotal: 0,
  pricingVersionId: null,
  pricingUnavailable: null,
  grandTotal: lines.reduce((sum, l) => sum + l.lineTotal, 0),
  itemCount: lines.length,
  hasIssues: false,
  shippingResolved: true,
  coupon: null,
  couponError: null,
});

describe('cartOut', () => {
  it('carries the product id of every line, unchanged', () => {
    const first = '11111111-1111-4111-8111-111111111111';
    const second = '22222222-2222-4222-8222-222222222222';
    const out = cartOut(cart([line(first, 'a'), line(second, 'b')]));

    expect(out.groups[0].lines.map((l) => l.productId)).toEqual([first, second]);
  });

  it('keeps the product id next to the variant it belongs to', () => {
    const productId = '33333333-3333-4333-8333-333333333333';
    const out = cartOut(cart([line(productId, 'variant-1')]));

    expect(out.groups[0].lines[0].productId).toBe(productId);
    expect(out.groups[0].lines[0].variantId).toBe('variant-1');
  });
});
