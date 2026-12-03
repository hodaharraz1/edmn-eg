/**
 * PKG-ENGAGE-01 — installment provider contract. UI + mock driver only: valU / Sympl / Contact / Souhoola need
 * contracts (docs/payments/INSTALLMENTS_PLAN.md) and are NOT implemented. No driver here moves money or posts to the ledger.
 */
export interface InstallmentPlan {
  months: number;
  /** Per-month amount (piastres), rounded UP so the plan never under-collects. */
  monthlyPiastres: number;
  /** What the customer pays in total over the plan (piastres). */
  totalPiastres: number;
  /** Provider fee included in the total (piastres). */
  feePiastres: number;
}

export interface InstallmentSession {
  providerCode: string;
  sessionId: string;
  months: number;
  amountPiastres: number;
}

export interface InstallmentWebhookEvent {
  sessionId: string;
  status: 'APPROVED' | 'DECLINED' | 'CANCELLED';
}

export interface InstallmentProvider {
  readonly code: string;
  readonly displayNameAr: string;
  isConfigured(): boolean;
  /** Plans for an amount in piastres; empty when the amount is outside the provider's range. */
  quote(amountPiastres: number): InstallmentPlan[];
  startSession(input: { orderRef: string; amountPiastres: number; months: number }): InstallmentSession;
  verifyWebhook(rawBody: string, headers: { signature?: string | null; timestamp?: string | null }): boolean;
  parseWebhook(rawBody: string): InstallmentWebhookEvent | null;
}
