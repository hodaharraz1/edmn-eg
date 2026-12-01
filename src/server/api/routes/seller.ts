import { z } from 'zod';
import {
  sellerFunds,
  sellerHome,
  sellerMembership,
  sellerOrdersPage,
  sellerOrderStep,
  sellerOrderView,
  sellerProductsPage,
  sellerSaveShipment,
  sellerSetStock,
} from '@/server/modules/mobile/seller';
import { couponApiRow, sellerOwnCoupons, setCouponPaused, createSellerCoupon } from '@/server/modules/promo/coupons';
import { flashSubmitSchema, sellerOwnFlashDeals, submitFlashDeal } from '@/server/modules/promo/flash';
import { requestCarrierPickup } from '@/server/modules/shipping/pickup';
import { defineRoute } from '../http';
import { isoDateTime, piastres, uuid } from '../schemas';

/**
 * Seller Center in the Customer App. The store is ALWAYS the session user's membership (auth mode `seller`); each
 * service checks the role's store permission (orders.manage, inventory.manage, finance.view…). Fulfilment steps run
 * only when the server lists them in allowedActions. Funds are read-only here.
 */
const base = { api: 'mobile' as const, auth: 'seller' as const, tags: ['Seller'] };

const SELLER_STEPS = ['CONFIRM_ORDER', 'START_PROCESSING', 'MARK_READY_TO_SHIP', 'MARK_SHIPPED', 'ACCEPT_CANCELLATION'] as const;

export const myStore = defineRoute({
  id: 'getMySellerMembership',
  api: 'mobile',
  method: 'GET',
  path: '/api/v1/me/seller',
  summary: 'My store membership (null when I am not a seller) — drives the buyer ⇄ seller switch',
  tags: ['Seller'],
  auth: 'customer',
  rate: 'read',
  response: z.object({
    membership: z
      .object({
        status: z.string(),
        type: z.string(),
        role: z.string(),
        permissions: z.array(z.string()),
        store: z.object({ name: z.string(), slug: z.string() }).nullable(),
        canOperate: z.boolean(),
      })
      .nullable(),
  }),
  handler: ({ actor }) => sellerMembership(actor!),
});

export const sellerDashboardRoute = defineRoute({
  ...base,
  id: 'getSellerHome',
  method: 'GET',
  path: '/api/v1/seller/home',
  summary: 'Seller Center dashboard (sales figures only for finance.view members)',
  rate: 'read',
  response: z.object({
    orders: z.object({ pendingConfirmation: z.number().int(), processing: z.number().int(), readyToShip: z.number().int(), shipped: z.number().int(), openReturns: z.number().int(), last30Days: z.number().int() }),
    products: z.object({ live: z.number().int(), outOfStock: z.number().int(), lowStock: z.number().int() }),
    rating: z.object({ average: z.number(), count: z.number().int() }),
    sales: z.object({ todayPiastres: piastres, last30DaysGrossPiastres: piastres, last30DaysNetPiastres: piastres }).nullable(),
    onTimeRate: z.number().nullable(),
  }),
  handler: ({ actor }) => sellerHome(actor!),
});

const sellerOrderSummary = z.object({
  id: uuid,
  number: z.string(),
  status: z.string(),
  paidAt: isoDateTime,
  itemCount: z.number().int(),
  thumbnails: z.array(z.string()),
  merchandiseSubtotalPiastres: piastres,
});

const sellerOrder = z
  .object({
    id: uuid,
    number: z.string(),
    status: z.string(),
    paidAt: isoDateTime.nullable(),
    processingDays: z.number().int().nullable(),
    shipTo: z.object({
      recipientName: z.string().nullable(),
      phone: z.string().nullable(),
      governorate: z.string().nullable(),
      city: z.string().nullable(),
      district: z.string().nullable(),
      street: z.string().nullable(),
      building: z.string().nullable(),
      floor: z.string().nullable(),
      apartment: z.string().nullable(),
      landmark: z.string().nullable(),
    }),
    items: z.array(
      z.object({
        id: uuid,
        title: z.string(),
        variantLabel: z.string(),
        condition: z.string(),
        imageUrl: z.string().nullable(),
        quantity: z.number().int(),
        unitPricePiastres: piastres,
        lineTotalPiastres: piastres,
      }),
    ),
    merchandiseSubtotalPiastres: piastres,
    shippingFeePiastres: piastres,
    economics: z.object({ commissionPiastres: piastres, sellerNetPiastres: piastres }).nullable(),
    shipment: z
      .object({
        status: z.string(),
        carrierName: z.string(),
        trackingNumber: z.string().nullable(),
        shippedAt: isoDateTime.nullable(),
        expectedDeliveryAt: isoDateTime.nullable(),
        hasWaybill: z.boolean(),
      })
      .nullable(),
    cancellationRequest: z.object({ id: uuid, note: z.string().nullable(), createdAt: isoDateTime }).nullable(),
    openDispute: z.boolean(),
    allowedActions: z.array(z.string()),
  })
  .meta({ id: 'SellerOrder' });

export const listSellerOrders = defineRoute({
  ...base,
  id: 'listSellerOrders',
  method: 'GET',
  path: '/api/v1/seller/orders',
  summary: "My store's paid orders (orders.manage)",
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.string().max(40).optional(), page: z.coerce.number().int().min(1).max(500).optional() }),
  response: z.object({ page: z.number().int(), pageSize: z.number().int(), items: z.array(sellerOrderSummary) }),
  handler: ({ actor, query }) => sellerOrdersPage(actor!, query.status ?? null, query.page ?? 1),
});

const soParams = z.object({ sellerOrderId: uuid });

export const getSellerOrder = defineRoute({
  ...base,
  id: 'getSellerOrder',
  method: 'GET',
  path: '/api/v1/seller/orders/{sellerOrderId}',
  summary: 'One paid order of my store with the server-allowed fulfilment actions',
  rate: 'read',
  errors: ['forbidden', 'not_found'],
  params: soParams,
  response: sellerOrder,
  handler: ({ actor, params }) => sellerOrderView(actor!, params.sellerOrderId),
});

export const sellerOrderStepRoute = defineRoute({
  ...base,
  id: 'runSellerOrderStep',
  method: 'POST',
  path: '/api/v1/seller/orders/{sellerOrderId}/steps',
  summary: 'Run one fulfilment step (confirm, processing, ready, shipped, accept cancellation) if currently allowed',
  description: 'The step must be in the order\'s allowedActions; the seller-order state machine is enforced by the fulfilment service. Moves no money.',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'not_found', 'invalid_state'],
  params: soParams,
  body: z.object({ step: z.enum(SELLER_STEPS), note: z.string().trim().max(500).optional() }),
  response: sellerOrder,
  handler: ({ actor, params, body }) => sellerOrderStep(actor!, params.sellerOrderId, body.step, body.note ?? null),
});

export const sellerShipmentRoute = defineRoute({
  ...base,
  id: 'saveSellerShipment',
  method: 'POST',
  path: '/api/v1/seller/orders/{sellerOrderId}/shipment',
  summary: 'Save carrier / tracking details and an optional waybill (proof of shipping)',
  description: 'multipart/form-data. A seller can never record a delivery; delivery is an authoritative carrier/operations event.',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'not_found', 'invalid_state'],
  params: soParams,
  multipart: { files: { waybill: { max: 1 } } },
  body: z.object({
    carrierName: z.string().trim().min(2).max(80),
    trackingNumber: z.string().trim().max(80).optional(),
    shippedAt: z.string().min(8).max(40),
    expectedDeliveryAt: z.string().min(8).max(40).optional(),
    note: z.string().trim().max(500).optional(),
  }),
  response: sellerOrder,
  handler: ({ actor, params, body, files }) => sellerSaveShipment(actor!, params.sellerOrderId, body, files.waybill?.[0] ?? null),
});


/** PKG-SHIPPING-01: «اطلب مندوب» — create a carrier shipment + printable waybill. Manual entry stays available. */
export const requestCarrierPickupRoute = defineRoute({
  ...base,
  id: 'requestCarrierPickup',
  method: 'POST',
  path: '/api/v1/seller/orders/{sellerOrderId}/request-pickup',
  summary: 'Request a carrier courier (creates the shipment and the waybill PDF)',
  description: 'Carrier integration (mock/bosta by env, fail closed when unconfigured). Idempotent per seller order + carrier: re-clicking returns the existing carrier shipment.',
  rate: 'write',
  idempotency: 'required',
  errors: ['forbidden', 'not_found', 'invalid_state', 'validation_failed'],
  params: soParams,
  body: z.object({
    carrierCode: z.enum(['mock', 'bosta']),
    weightGrams: z.number().int().min(1).max(200_000).optional(),
    note: z.string().trim().max(500).optional(),
  }),
  response: z.object({
    shipmentId: z.string().uuid(),
    carrierCode: z.string(),
    carrierNameAr: z.string(),
    carrierShipmentId: z.string(),
    trackingNumber: z.string(),
    waybillFileId: z.string().uuid(),
    alreadyRequested: z.boolean(),
  }),
  handler: ({ actor, params, body }) => requestCarrierPickup(actor!, params.sellerOrderId, body),
});

export const listSellerProducts = defineRoute({
  ...base,
  id: 'listSellerProducts',
  method: 'GET',
  path: '/api/v1/seller/products',
  summary: "My store's products with stock per variant (products.manage or inventory.manage)",
  rate: 'read',
  errors: ['forbidden'],
  query: z.object({ status: z.enum(['DRAFT', 'SUBMITTED', 'UNDER_REVIEW', 'APPROVED', 'LIVE', 'REJECTED', 'SUSPENDED', 'ARCHIVED']).optional(), page: z.coerce.number().int().min(1).max(500).optional() }),
  response: z.object({
    page: z.number().int(),
    pageSize: z.number().int(),
    items: z.array(
      z.object({
        id: uuid,
        slug: z.string(),
        titleAr: z.string(),
        status: z.string(),
        condition: z.string(),
        imageUrl: z.string().nullable(),
        variants: z.array(
          z.object({
            id: uuid,
            label: z.string(),
            pricePiastres: piastres,
            stockOnHand: z.number().int(),
            reserved: z.number().int(),
            available: z.number().int(),
            lowStockThreshold: z.number().int(),
            active: z.boolean(),
          }),
        ),
      }),
    ),
  }),
  handler: ({ actor, query }) => sellerProductsPage(actor!, query.status ?? null, query.page ?? 1),
});

export const setVariantStock = defineRoute({
  ...base,
  id: 'setSellerVariantStock',
  method: 'PUT',
  path: '/api/v1/seller/variants/{variantId}/stock',
  summary: 'Set stock on hand of one of my variants (never below units reserved by open orders)',
  rate: 'write',
  errors: ['forbidden', 'not_found'],
  params: z.object({ variantId: uuid }),
  body: z.object({ stockOnHand: z.number().int().min(0).max(1_000_000) }),
  response: z.object({ id: uuid, stockOnHand: z.number().int(), reserved: z.number().int(), available: z.number().int() }),
  handler: ({ actor, params, body }) => sellerSetStock(actor!, params.variantId, body.stockOnHand),
});

export const sellerFundsRoute = defineRoute({
  ...base,
  id: 'getSellerFunds',
  method: 'GET',
  path: '/api/v1/seller/funds',
  summary: "My store's funds position — read only (finance.view)",
  description:
    'Holds, booked debt and uncovered claims are reported separately and are never withdrawable; withdrawablePiastres = available − held (never negative). Payout requests stay on the web Seller Center (Maker/Checker on the EDMN side).',
  rate: 'read',
  errors: ['forbidden'],
  response: z.object({
    pendingPiastres: piastres,
    availablePiastres: z.number().int().meta({ description: 'Ledger available balance; negative = booked debt.' }),
    heldPiastres: piastres,
    reservedForPayoutPiastres: piastres,
    bookedDebtPiastres: piastres,
    unsecuredClaimsPiastres: piastres,
    withdrawablePiastres: piastres,
    openPayoutRequests: z.number().int(),
    blockReasonAr: z.string().nullable(),
  }),
  handler: ({ actor }) => sellerFunds(actor!),
});
const couponOut = z
  .object({
    id: uuid,
    code: z.string(),
    type: z.enum(['PERCENT', 'FIXED', 'FREE_SHIPPING']),
    percentBps: z.number().int().nullable(),
    fixedPiastres: piastres.nullable(),
    maxDiscountPiastres: piastres.nullable(),
    minOrderPiastres: piastres,
    startsAt: isoDateTime,
    endsAt: isoDateTime,
    usageLimitTotal: z.number().int().nullable(),
    usageLimitPerCustomer: z.number().int(),
    firstOrderOnly: z.boolean(),
    condition: z.string(),
    status: z.string(),
  })
  .meta({ id: 'SellerCoupon' });

/** PKG-PROMO-01: my store's coupons (seller-funded, active immediately — no staff approval). */
export const listSellerCoupons = defineRoute({
  ...base,
  id: 'listSellerCoupons',
  method: 'GET',
  path: '/api/v1/seller/coupons',
  summary: "My store's coupons, newest first",
  rate: 'read',
  errors: ['forbidden'],
  response: z.object({ items: z.array(couponOut) }).meta({ id: 'ListSellerCouponsResponse' }),
  handler: async ({ actor }) => ({ items: (await sellerOwnCoupons(actor!)).map(couponApiRow) }),
});

export const createSellerCouponRoute = defineRoute({
  ...base,
  id: 'createSellerCoupon',
  method: 'POST',
  path: '/api/v1/seller/coupons',
  summary: 'Create a coupon for MY store only — seller-funded, no approval needed',
  rate: 'write',
  errors: ['forbidden', 'validation_failed'],
  // Mirrors couponInputSchema minus the scope/funding fields the module forces (STORE + SELLER); the schema has
  // refinements so .omit() is not available on it.
  body: z.object({
    code: z.string().min(3).max(40),
    type: z.enum(['PERCENT', 'FIXED', 'FREE_SHIPPING']),
    percentBps: z.number().int().min(1).max(10_000).nullish(),
    fixedPiastres: z.number().int().min(1).nullish(),
    maxDiscountPiastres: z.number().int().min(1).nullish(),
    minOrderPiastres: z.number().int().min(0).default(0),
    startsAt: z.coerce.date(),
    endsAt: z.coerce.date(),
    usageLimitTotal: z.number().int().min(1).nullish(),
    usageLimitPerCustomer: z.number().int().min(1).default(1),
    firstOrderOnly: z.boolean().default(false),
    condition: z.enum(['NEW_ONLY', 'NEW_AND_USED']).default('NEW_AND_USED'),
    allowStackWithFlash: z.boolean().default(false),
  }),
  response: couponOut,
  handler: async ({ actor, body }) => couponApiRow(await createSellerCoupon(actor!, body)),
});

export const setSellerCouponPaused = defineRoute({
  ...base,
  id: 'setSellerCouponPaused',
  method: 'PUT',
  path: '/api/v1/seller/coupons/{couponId}/paused',
  summary: 'Pause or resume one of MY coupons',
  rate: 'write',
  errors: ['forbidden', 'not_found', 'invalid_state'],
  params: z.object({ couponId: uuid }),
  body: z.object({ paused: z.boolean() }),
  response: couponOut,
  handler: async ({ actor, params, body }) => couponApiRow(await setCouponPaused(actor!, params.couponId, body.paused)),
});

const flashOut = z
  .object({
    id: uuid,
    status: z.string(),
    dealPricePiastres: piastres,
    quantityTotal: z.number().int(),
    quantitySold: z.number().int(),
    startsAt: isoDateTime,
    endsAt: isoDateTime,
    decisionNote: z.string().nullable(),
    productId: uuid,
    productTitleAr: z.string(),
    productSlug: z.string(),
  })
  .meta({ id: 'SellerFlashDeal' });

/** PKG-PROMO-01: my store's flash deal submissions (staff-approved). */
export const listSellerFlashDeals = defineRoute({
  ...base,
  id: 'listSellerFlashDeals',
  method: 'GET',
  path: '/api/v1/seller/flash-deals',
  summary: "My store's flash deal submissions, newest first",
  rate: 'read',
  errors: ['forbidden'],
  response: z.object({ items: z.array(flashOut) }).meta({ id: 'ListSellerFlashDealsResponse' }),
  handler: async ({ actor }) => ({
    items: (await sellerOwnFlashDeals(actor!)).map((d) => ({ ...d, startsAt: d.startsAt.toISOString(), endsAt: d.endsAt.toISOString() })),
  }),
});

export const submitSellerFlashDeal = defineRoute({
  ...base,
  id: 'submitSellerFlashDeal',
  method: 'POST',
  path: '/api/v1/seller/flash-deals',
  summary: 'Submit one of MY LIVE products (or a variant) for a flash deal — staff review before it runs',
  description: 'The deal price must undercut the lowest price seen in the last 30 days (per variant).',
  rate: 'write',
  errors: ['forbidden', 'not_found', 'validation_failed'],
  body: flashSubmitSchema,
  response: flashOut.extend({ productTitleAr: z.string().optional(), productSlug: z.string().optional(), decisionNote: z.string().nullable().optional(), quantitySold: z.number().int().optional() }),
  handler: async ({ actor, body }) => {
    const d = await submitFlashDeal(actor!, body);
    return {
      id: d.id,
      status: d.status,
      dealPricePiastres: d.dealPricePiastres,
      quantityTotal: d.quantityTotal,
      quantitySold: d.quantitySold,
      startsAt: d.startsAt.toISOString(),
      endsAt: d.endsAt.toISOString(),
      decisionNote: d.decisionNote,
      productId: d.productId,
    };
  },
});


export const sellerRoutes = [myStore, sellerDashboardRoute, listSellerOrders, getSellerOrder, sellerOrderStepRoute, sellerShipmentRoute, requestCarrierPickupRoute, listSellerProducts, setVariantStock, sellerFundsRoute, listSellerCoupons, createSellerCouponRoute, setSellerCouponPaused, listSellerFlashDeals, submitSellerFlashDeal];
