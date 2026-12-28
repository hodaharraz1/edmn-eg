/**
 * The staff and the seller of the native signed-in tour, on the tour's own local server (native-ci.yml, ios job).
 *
 * The tour is a buyer: it sends its national ID, places an order and uploads a transfer proof from the app. Other
 * people act between those steps and the buyer's next one: an identity reviewer approves the ID, payment reviewers
 * confirm the transfer, and the seller confirms and ships the order.
 * This script is those people. It polls the local database and moves each order on through the same service
 * functions the admin and seller screens call (with the two-person rule: one staff member reviews, another confirms),
 * so the app sees real states, never a shortcut.
 *
 * It refuses to run anywhere but a local database, and only with EDMN_TOUR_OPERATOR=1. It never touches staging.
 */
import { and, eq, gte } from 'drizzle-orm';
import { sellerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { paymentSubmissions, sellerOrders, sellers, userIdentityVerifications } from '@/server/db/schema';
import { reviewIdentity } from '@/server/modules/identity/service';
import { confirmPayment, startReview } from '@/server/modules/payments/service';
import { ensurePaymentSetup, makeAdmin, shipIt } from '../../tests/helpers/factory';

const url = process.env.DATABASE_URL ?? '';
if (process.env.EDMN_TOUR_OPERATOR !== '1' || !/@(localhost|127\.0\.0\.1)[:/]/.test(url)) {
  console.error('tour-operator: refused (needs EDMN_TOUR_OPERATOR=1 and a local DATABASE_URL)');
  process.exit(2);
}

/**
 * Staff re-confirm (2FA step-up) before a sensitive action, and the server holds that confirmation for a short window
 * only. A staff member made when the script starts was refused once the tour reached the review more than that window
 * later («يرجى تأكيد هويتك مرة أخرى»): each action now carries a step-up from just before it, as a real reviewer's would.
 */
const fresh = <T extends { stepUpAt?: Date | null }>(actor: T): T => ({ ...actor, stepUpAt: new Date() });

const log = (msg: string) => console.log(`${new Date().toISOString()} tour-operator: ${msg}`);
const done = new Set<string>();

async function main() {
  await ensurePaymentSetup();
  const reviewer = await makeAdmin(['PAYMENT_REVIEWER']);
  const confirmer = await makeAdmin();
  // Only what the tour does from now on: the demo seed's own pending proofs and paid orders stay as seeded, so the
  // admin screens still show their queues.
  const since = new Date();
  log('ready');
  // TOUR_STAFF=web: the staff and the seller are a real browser on the web screens (tests/native-tour/staff.spec.ts),
  // so this process only prepares the payment setup above and leaves every decision to them.
  if (process.env.TOUR_STAFF === 'web') {
    log('staff decisions are taken through the web screens');
    await new Promise((r) => setTimeout(r, 75 * 60_000));
    process.exit(0);
  }
  const until = Date.now() + 75 * 60_000;
  while (Date.now() < until) {
    // A national ID the buyer sent: a staff reviewer approves it (never the buyer's own account).
    const ids = await db.select().from(userIdentityVerifications)
      .where(and(eq(userIdentityVerifications.status, 'PENDING_REVIEW'), gte(userIdentityVerifications.submittedAt, since)));
    for (const v of ids) {
      const key = `${v.id}:${v.submissionVersion}`;
      if (done.has(key)) continue;
      done.add(key);
      try {
        await reviewIdentity(fresh(confirmer), v.id, 'APPROVE', { expectedVersion: v.submissionVersion });
        log(`identity ${v.id} approved`);
      } catch (e) {
        log(`identity ${v.id} not approved: ${(e as Error).message}`);
      }
    }
    // A transfer proof the buyer uploaded: one staff member reviews it, another confirms it.
    const submitted = await db.select().from(paymentSubmissions).where(and(eq(paymentSubmissions.status, 'SUBMITTED'), gte(paymentSubmissions.createdAt, since)));
    for (const s of submitted) {
      if (done.has(s.id)) continue;
      done.add(s.id);
      try {
        await startReview(fresh(reviewer), s.paymentId);
        await confirmPayment(fresh(confirmer), s.paymentId, s.id);
        log(`payment ${s.paymentId} confirmed`);
      } catch (e) {
        log(`payment ${s.paymentId} not confirmed: ${(e as Error).message}`);
      }
    }
    // A paid order: its seller confirms it and ships it, so the buyer can confirm receipt.
    const paid = await db.select({ so: sellerOrders, owner: sellers.ownerUserId }).from(sellerOrders)
      .innerJoin(sellers, eq(sellers.id, sellerOrders.sellerId))
      .where(and(eq(sellerOrders.status, 'PAID'), gte(sellerOrders.paidAt, since)));
    for (const { so, owner } of paid) {
      if (done.has(so.id)) continue;
      done.add(so.id);
      try {
        const seller = await sellerActor(owner);
        if (!seller) throw new Error('no seller context');
        await shipIt(seller, so.id);
        log(`seller order ${so.id} shipped`);
      } catch (e) {
        log(`seller order ${so.id} not shipped: ${(e as Error).message}`);
      }
    }
    await new Promise((r) => setTimeout(r, 2000));
  }
  process.exit(0);
}

main().catch((e) => {
  log(`stopped: ${(e as Error).message}`);
  process.exit(1);
});
