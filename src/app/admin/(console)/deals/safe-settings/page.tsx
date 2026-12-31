import { safeDealsSettingsAction } from '@/app/_actions/admin';
import { adminWith, Forbidden } from '@/app/_components/admin-guard';
import { adminSettingsView } from '@/server/modules/settings';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { PageHeader } from '@/ui/data';
import { Alert } from '@/ui/feedback';
import { Field, Input, Select } from '@/ui/form';

export const metadata = { title: 'إعدادات SAFE-DEALS' };

/**
 * The six SAFE-DEALS settings, entered in human units and stored as bps / hours / piastres. Every value is
 * frozen onto a deal when its terms are agreed, so changing a setting never rewrites a deal already running.
 * Saving goes through setSetting (settings.manage + step-up + audit with old/new + reason).
 */
export default async function SafeDealsSettings() {
  const { actor, allowed } = await adminWith('settings.manage');
  if (!allowed) return <Forbidden />;
  const s = await adminSettingsView(actor);
  const pct = (bps: number) => String(bps / 100);
  const egp = (piastres: number) => String(piastres / 100);
  return (
    <div className="space-y-4">
      <PageHeader title="إعدادات SAFE-DEALS" description="عمولة الخدمة والدفعة المقدمة، مين بيدفعها، مدة مهلة الاعتراض، مهلة السماح بعد ميعاد التسليم، وحد توثيق الهوية قبل التحويل." />
      <Alert tone="info">القيم دي بتتجمّد على كل صفقة وقت اتفاق الشروط. تعديلها هنا بيأثر على الصفقات الجديدة بس.</Alert>
      <ActionForm action={safeDealsSettingsAction} className="card grid gap-3 p-5 md:grid-cols-2">
        <input type="hidden" name="back" value="/admin/deals/safe-settings" />
        <Field label="عمولة الخدمة الأونلاين (%)" htmlFor="servicePct"><Input id="servicePct" name="servicePct" defaultValue={pct(s['safeDeals.serviceCommissionBps'])} inputMode="decimal" className="ltr" required /></Field>
        <Field label="عمولة الدفعة المقدمة (%)" htmlFor="advancePct"><Input id="advancePct" name="advancePct" defaultValue={pct(s['safeDeals.advanceCommissionBps'])} inputMode="decimal" className="ltr" required /></Field>
        <Field label="مين بيدفع العمولة" htmlFor="payer">
          <Select id="payer" name="payer" defaultValue={s['safeDeals.commissionPayer']}>
            <option value="SELLER">مقدّم الخدمة (المستلم)</option>
            <option value="BUYER">اللي بيدفع</option>
            <option value="SPLIT">بالمناصفة</option>
          </Select>
        </Field>
        <Field label="مهلة الاعتراض (ساعات)" htmlFor="windowHours" hint="PRODUCT بيفضل max(٢٤ ساعة، مدة الفحص) زي ما هو."><Input id="windowHours" name="windowHours" type="number" min={1} max={336} defaultValue={String(s['safeDeals.responseWindowHours'])} className="ltr" required /></Field>
        <Field label="مهلة السماح بعد ميعاد التسليم (ساعات)" htmlFor="graceHours" hint="بعدها يقدر اللي بيدفع يفتح بلاغ عدم استلام لو مفيش تسليم متسجل."><Input id="graceHours" name="graceHours" type="number" min={0} max={720} defaultValue={String(s['safeDeals.deliveryGraceHours'])} className="ltr" required /></Field>
        <Field label="حد توثيق الهوية قبل التحويل (ج.م)" htmlFor="kycThresholdEgp" hint="فوق الرقم ده، المستلم لازم توثيق هوية معتمد قبل ما الإدارة تقدر تحوّل."><Input id="kycThresholdEgp" name="kycThresholdEgp" defaultValue={egp(s['safeDeals.kycReleaseThreshold'])} inputMode="decimal" className="ltr" required /></Field>
        <Field label="سبب التغيير" htmlFor="reason" required><Input id="reason" name="reason" required minLength={3} /></Field>
        <div className="md:col-span-2"><SubmitButton>حفظ الإعدادات</SubmitButton></div>
      </ActionForm>
    </div>
  );
}
