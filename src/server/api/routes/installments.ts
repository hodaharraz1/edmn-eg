import { z } from 'zod';
import { installmentQuote } from '@/server/modules/payments/installments';
import { defineRoute } from '../http';
import { piastres } from '../schemas';

/**
 * PKG-ENGAGE-01 — «قسّطها على X شهر». Read-only quote. Disabled by default (payments.installmentsEnabled) and only a
 * mock provider exists; the app must hide the section when `enabled` is false. Nothing here moves money.
 */
export const getInstallmentQuote = defineRoute({
  api: 'mobile' as const, auth: 'customer' as const, tags: ['Installments'],
  id: 'getInstallmentQuote', method: 'GET', path: '/api/v1/installments/quote',
  summary: 'Installment plans for an amount (empty and disabled unless the owner turned installments on)',
  rate: 'read', errors: ['forbidden' as const],
  query: z.object({ amountPiastres: z.coerce.number().int().min(0).max(1_000_000_000) }),
  response: z.object({
    enabled: z.boolean(),
    providerNameAr: z.string().nullable(),
    plans: z.array(z.object({ months: z.number().int(), monthlyPiastres: piastres, totalPiastres: piastres, feePiastres: piastres })),
  }).meta({ id: 'InstallmentQuote' }),
  handler: ({ query }) => installmentQuote(query.amountPiastres),
});

export const installmentRoutes = [getInstallmentQuote];
