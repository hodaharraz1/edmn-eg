import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import { afterEach, describe, expect, it } from 'vitest';
import { db } from '@/server/db/client';
import { jobs, notifications } from '@/server/db/schema';
import { fileReport } from '@/server/modules/safety/service';
import { requestMovement } from '@/server/modules/finance/movements';
import { makeAdmin, makeCustomer, makeUser } from '../helpers/factory';

/**
 * PKG-APP-ESSENTIALS-01 (staff events): a new maker/checker request and a new safety report notify
 * the responsible staff (approvals-queue viewers / safety reviewers) so the admin app's push reaches
 * the right phones. The event names feed the staff push toggle; bodies carry no amounts and no
 * reported identity.
 */
describe('staff push events (PKG-APP-ESSENTIALS-01)', () => {
  afterEach(async () => {
    await db.delete(jobs).where(sql`${jobs.type} = 'notify.device-push'`);
  });

  async function pushJobsFor(event: string) {
    return db.select().from(jobs).where(sql`${jobs.type} = 'notify.device-push' and ${jobs.payload}->>'event' = ${event}`);
  }

  it('a new safety report notifies the safety review team, not the reporter', async () => {
    const staff = await makeAdmin(['SUPER_ADMIN']);
    const reporter = await makeCustomer();
    const target = await makeUser({ name: 'مُبلَّغ عنه' });

    await fileReport(reporter.actor, { type: 'USER', id: target.id }, { reason: 'SCAM', note: 'اختبار' });

    // Scope every assertion to THIS test's users: the integration suite shares one database.
    const rows = (await db.select().from(notifications).where(sql`${notifications.event} = 'SAFETY_REPORT_FILED'`)).filter((r) => [staff.userId, reporter.user.id].includes(r.userId));
    const mine = rows.find((r) => r.userId === staff.userId);
    expect(mine).toBeTruthy();
    expect(rows.map((r) => r.userId)).not.toContain(reporter.user.id);
    expect(mine!.link).toBe('/admin/safety');
    // Never the reported person's identity in the rendered copy.
    expect(mine!.body).not.toContain('مُبلَّغ عنه');
    expect(mine!.body).toContain('مستخدم');

    const pushes = await pushJobsFor('SAFETY_REPORT_FILED');
    expect(pushes.some((j) => (j.payload as { userIds: string[] }).userIds.includes(staff.userId!))).toBe(true);
    expect(pushes.some((j) => (j.payload as { userIds: string[] }).userIds.includes(reporter.user.id))).toBe(false);
  });

  it('a duplicate report (same reporter + target) does not re-notify', async () => {
    const staff = await makeAdmin(['SUPER_ADMIN']);
    const reporter = await makeCustomer();
    const target = await makeUser({ name: 'شخص' });
    await fileReport(reporter.actor, { type: 'USER', id: target.id }, { reason: 'OTHER' });
    await expect(fileReport(reporter.actor, { type: 'USER', id: target.id }, { reason: 'OTHER' })).rejects.toThrow();
    const rows = await db.select().from(notifications).where(sql`${notifications.event} = 'SAFETY_REPORT_FILED' and ${notifications.userId} = ${staff.userId}`);
    expect(rows).toHaveLength(1);
  });

  it('a new maker/checker request notifies the approvals queue, not the maker, with no amount in the body', async () => {
    const checker = await makeAdmin(['SUPER_ADMIN']);
    const maker = await makeAdmin(['SUPER_ADMIN']);

    const req = await requestMovement(maker, 'REFUND_APPROVAL', { entityId: randomUUID(), amount: 125000, reason: 'اعتماد استرداد لطلب اختبار' });

    const rows = (await db.select().from(notifications).where(sql`${notifications.event} = 'FINANCE_MOVEMENT_REQUESTED'`)).filter((r) => [checker.userId, maker.userId].includes(r.userId));
    const mine = rows.find((r) => r.userId === checker.userId);
    expect(mine).toBeTruthy();
    expect(rows.map((r) => r.userId)).not.toContain(maker.userId);
    expect(mine!.link).toBe('/admin/approvals');
    expect(mine!.body).toContain('اعتماد استرداد');
    expect(mine!.body).not.toContain('1250');
    expect(mine!.body).not.toContain('125000');

    const pushes = await pushJobsFor('FINANCE_MOVEMENT_REQUESTED');
    expect(pushes.some((j) => (j.payload as { userIds: string[] }).userIds.includes(checker.userId!))).toBe(true);
    expect(pushes.some((j) => (j.payload as { userIds: string[] }).userIds.includes(maker.userId!))).toBe(false);
    expect(req.status).toBe('PENDING');
  });

  it('staff events fall under the staffPush toggle', async () => {
    const { pushCategoryForEvent } = await import('@/server/modules/notifications/device-push');
    expect(pushCategoryForEvent('FINANCE_MOVEMENT_REQUESTED')).toBe('staff');
    expect(pushCategoryForEvent('SAFETY_REPORT_FILED')).toBe('staff');
  });
});
