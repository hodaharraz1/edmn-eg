import { asc } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { governorates } from '@/server/db/schema';
import { providerDealAction } from '@/app/_actions/deals';
import { LocationPicker } from '@/app/_components/location-picker';
import { getSetting } from '@/server/modules/settings';
import { requireUser } from '@/server/web/session';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Stepper } from '@/ui/commerce';
import { PageHeader } from '@/ui/data';
import { Alert } from '@/ui/feedback';
import { Checkbox, Field, Input, Select, Textarea } from '@/ui/form';
import Link from '@/ui/link';
import { ProtectionNote } from '@/ui/protection';

export const metadata = { title: 'اعمل صفقة خدمة أو دفعة مقدمة' };
const STEPS = ['المطلوب ودورك', 'المبلغ والعمولة', 'الميعاد'];

/**
 * SAFE-DEALS: the provider starts a SERVICE (online work) or ADVANCE (down payment on a custom job) deal.
 * Step 1 also carries the role: a payer starts the existing createDeal wizard with the same type instead.
 * Nothing is charged here; the price entered in step 2 becomes the offer the other side must accept.
 */
export default async function NewServiceDealPage(props: PageProps<'/account/deals/new-service'>) {
  await requireUser('/account/deals/new-service');
  const sp = await props.searchParams;
  const initialType = sp.type === 'ADVANCE' ? 'ADVANCE' : 'SERVICE';
  const govs = await db.select({ id: governorates.id, nameAr: governorates.nameAr }).from(governorates).orderBy(asc(governorates.sortOrder));
  const [serviceBps, advanceBps, payer] = await Promise.all([
    getSetting('safeDeals.serviceCommissionBps'),
    getSetting('safeDeals.advanceCommissionBps'),
    getSetting('safeDeals.commissionPayer'),
  ]);
  const pct = (bps: number) => `${(bps / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })}%`;
  const payerLabel = payer === 'BUYER' ? 'على اللي بيدفع' : payer === 'SELLER' ? 'على مقدّم الخدمة' : 'بالمناصفة';
  return (
    <div className="space-y-4">
      <PageHeader
        title="صفقة خدمة أو دفعة مقدمة"
        description="اختار دورك الأول. لو انت اللي بتقدّم الخدمة، بتحدد السعر والميعاد وتشارك لينك؛ ولو انت اللي بتدفع، بتكتب المطلوب وتحدد السعر اللي تعرضه."
      />
      <Stepper steps={STEPS} current={1} hrefFor={() => null} />

      <section className="card space-y-3 p-5">
        <h2 className="text-base font-bold text-brand-950">دورك في الصفقة</h2>
        <div className="grid gap-3 sm:grid-cols-2">
          <Link href={`/account/deals/new?type=${initialType}`} className="rounded-xl border border-line p-4 transition-shadow hover:shadow-[var(--shadow-pop)]">
            <span className="block font-bold text-brand-950">أنا اللي هدفع</span>
            <span className="mt-1 block text-xs text-muted">بتكتب المطلوب والسعر اللي تعرضه، وتاخد لينك تبعته لمقدّم الخدمة يوافق عليه.</span>
          </Link>
          <div className="rounded-xl border-2 border-brand-500 bg-brand-50/40 p-4">
            <span className="block font-bold text-brand-950">أنا مقدّم الخدمة / صاحب الحاجة</span>
            <span className="mt-1 block text-xs text-muted">بتحدد السعر والميعاد وتشارك لينك؛ الطرف التاني يوافق على السعر قبل ما يدفع.</span>
          </div>
        </div>
      </section>

      <ProtectionNote>
        مفيش أي دفع دلوقتي. فلوس الطرف التاني بتتحجز عند اضمن، ومش بتوصلك غير بعد ما تسجّل التسليم (بملاحظة وإثبات) ويأكد الاستلام أو تنتهي مهلته بدون اعتراض، وبعد موافقة الإدارة.
      </ProtectionNote>

      <ActionForm action={providerDealAction} className="space-y-5">
        <fieldset className="card space-y-3 p-5">
          <legend className="px-1 text-sm font-bold">١. المطلوب ودورك</legend>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="نوع الصفقة" htmlFor="dealType" hint="خدمة أونلاين، أو دفعة مقدمة على شغل مخصص.">
              <Select id="dealType" name="dealType" defaultValue={initialType}>
                <option value="SERVICE">خدمة أونلاين</option>
                <option value="ADVANCE">دفعة مقدمة على شغل مخصص</option>
              </Select>
            </Field>
            <Field label="اسم الخدمة" htmlFor="title" required><Input id="title" name="title" required placeholder="تصميم شعار، تطوير صفحة…" /></Field>
          </div>
          <Field label="وصف الخدمة وكل اللي اتفقتوا عليه" htmlFor="description" required>
            <Textarea id="description" name="description" rows={4} required placeholder="اكتب المطلوب بالتفصيل: عدد التعديلات، الملفات المسلّمة، أي حدود…" />
          </Field>
        </fieldset>

        <fieldset className="card space-y-3 p-5">
          <legend className="px-1 text-sm font-bold">٢. المبلغ والعمولة</legend>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="السعر (جنيه)" htmlFor="unitPrice" required><Input id="unitPrice" name="unitPrice" inputMode="decimal" required placeholder="4000" /></Field>
            <Field label="مدة الفحص للطرف التاني (أيام)" htmlFor="inspectionDays"><Input id="inspectionDays" name="inspectionDays" type="number" min={1} max={14} defaultValue={2} /></Field>
          </div>
          <Alert tone="info">
            عمولة الخدمة الأونلاين {pct(serviceBps)} وعمولة الدفعة المقدمة {pct(advanceBps)}، و{payerLabel}. المبلغ بالجنيه بيظهر للطرف التاني في صفحة اللينك قبل ما يوافق، ومفيش أي خصم مفاجئ بعد كده.
          </Alert>
        </fieldset>

        <fieldset className="card space-y-3 p-5">
          <legend className="px-1 text-sm font-bold">٣. الميعاد والتسليم</legend>
          <Field label="طريقة التسليم" htmlFor="deliveryMethod" required><Input id="deliveryMethod" name="deliveryMethod" required placeholder="تسليم ملفات أونلاين، جلسة زووم…" /></Field>
          <div className="grid gap-3 sm:grid-cols-3">
            <Field label="أيام التحضير" htmlFor="processingDays"><Input id="processingDays" name="processingDays" type="number" min={0} max={30} defaultValue={0} /></Field>
            <Field label="أقل مدة توصيل (أيام)" htmlFor="deliveryMinDays"><Input id="deliveryMinDays" name="deliveryMinDays" type="number" min={0} max={60} defaultValue={1} /></Field>
            <Field label="أقصى مدة توصيل (أيام)" htmlFor="deliveryMaxDays"><Input id="deliveryMaxDays" name="deliveryMaxDays" type="number" min={0} max={90} defaultValue={3} /></Field>
          </div>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="آخر ميعاد للتسليم" htmlFor="deliverBy" required hint="للدفعة المقدمة: ده ميعاد ومكان الاستلام المتفق عليه، والمهلة بتبدأ منه.">
              <Input id="deliverBy" name="deliverBy" type="datetime-local" required />
            </Field>
            <Field label="مكان التسليم (للدفعة المقدمة)" htmlFor="handoverPlace"><Input id="handoverPlace" name="handoverPlace" placeholder="مثال: فرع المهندسين" /></Field>
          </div>
          <p className="text-xs text-muted">لو الميعاد ده عدّى وانت ما سجّلتش تسليم، الطرف التاني يقدر يفتح بلاغ عدم استلام بعد مهلة سماح، والفلوس تفضل محجوزة لحد قرار الإدارة.</p>
        </fieldset>

        <fieldset className="card space-y-3 p-5">
          <legend className="px-1 text-sm font-bold">بياناتك وبيانات الاستلام</legend>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="اسمك بالكامل" htmlFor="fullName" required><Input id="fullName" name="fullName" required /></Field>
            <Field label="إيميل للتواصل (اختياري)" htmlFor="contactEmail"><Input id="contactEmail" name="contactEmail" dir="ltr" /></Field>
          </div>
          <LocationPicker governorates={govs} title="عنوانك (مكان تقديم الخدمة)" />
          <PayoutFields />
          <Field label="رسالة للطرف التاني (اختياري)" htmlFor="message"><Textarea id="message" name="message" rows={2} /></Field>
          <Checkbox name="lawful" value="1" required label="أقرّ إن الصفقة مش مخالفة للقانون المصري، وإن الخدمة أو الشغل المتفق عليه مسموح بيه." />
          <Checkbox name="acceptTerms" value="1" required label="موافق على شروط الصفقات المحمية، وعلى إن اضمن بتحجز المبلغ ومش بتحوّله ليا غير بعد التسليم والموافقة." />
          <p className="text-xs text-muted">الشروط كاملة هنا: <Link href="/legal/external-deal-terms" className="underline">شروط الصفقات المحمية</Link>.</p>
        </fieldset>

        <div className="flex items-center gap-3">
          <SubmitButton>اعمل الصفقة وطلّع اللينك</SubmitButton>
          <Link href="/account/deals" className="text-sm text-muted underline">رجوع لصفقاتي</Link>
        </div>
      </ActionForm>
    </div>
  );
}

function PayoutFields() {
  return (
    <fieldset className="space-y-3 rounded-xl border border-line p-4">
      <legend className="px-1 text-sm font-bold">وسيلة الاستلام</legend>
      <p className="text-xs text-muted">بتتسجل مع الصفقة كمرجع. التحويل الفعلي بيتم لما تطلب سحب على «بيانات استلام الأموال» المتحقق منها والإدارة تعتمده.</p>
      <Field label="الوسيلة" htmlFor="payoutType"><Select id="payoutType" name="payoutType" defaultValue="INSTAPAY"><option value="INSTAPAY">إنستاباي</option><option value="MOBILE_WALLET">محفظة موبايل</option><option value="BANK_ACCOUNT">حساب بنكي</option></Select></Field>
      <Field label="اسم صاحب الحساب" htmlFor="holderName" required><Input id="holderName" name="holderName" required /></Field>
      <Field label="عنوان إنستاباي (لإنستاباي)" htmlFor="instapayAddress"><Input id="instapayAddress" name="instapayAddress" dir="ltr" /></Field>
      <div className="grid gap-2 sm:grid-cols-2">
        <Field label="مزود المحفظة" htmlFor="walletProvider"><Input id="walletProvider" name="walletProvider" placeholder="فودافون كاش" /></Field>
        <Field label="رقم المحفظة" htmlFor="walletNumber"><Input id="walletNumber" name="walletNumber" dir="ltr" /></Field>
      </div>
      <div className="grid gap-2 sm:grid-cols-3">
        <Field label="البنك" htmlFor="bankName"><Input id="bankName" name="bankName" /></Field>
        <Field label="رقم الحساب" htmlFor="accountNumber"><Input id="accountNumber" name="accountNumber" dir="ltr" /></Field>
        <Field label="IBAN" htmlFor="iban"><Input id="iban" name="iban" dir="ltr" /></Field>
      </div>
    </fieldset>
  );
}
