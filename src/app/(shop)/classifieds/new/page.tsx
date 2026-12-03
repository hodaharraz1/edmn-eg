import type { Metadata } from 'next';
import { ClassifiedsWizard } from '@/app/_components/classifieds-wizard';
import { publicGovernorates } from '@/server/modules/catalog/public-read';
import { requireCustomer } from '@/server/web/session';
import { Breadcrumbs, PageHeader } from '@/ui/data';
import { Alert } from '@/ui/feedback';

export const metadata: Metadata = { title: 'إعلان جديد', robots: { index: false } };
export const dynamic = 'force-dynamic';

/** Publishing wizard. Free; needs a verified phone; the first ad of a user is reviewed by hand. */
export default async function NewClassifiedPage() {
  await requireCustomer('/classifieds/new');
  const govs = await publicGovernorates();
  return (
    <div className="container-page space-y-4 py-6">
      <PageHeader
        breadcrumbs={<Breadcrumbs items={[{ label: 'المبوبات', href: '/classifieds' }, { label: 'إعلان جديد' }]} />}
        title="إعلان جديد"
        description="سيارة أو عقار: اختار القسم، اكتب المواصفات، ارفع 3 صور على الأقل، وحدد السعر والمكان."
      />
      <Alert tone="warning" title="قبل أي فلوس">متدفعش أي عربون أو فلوس قبل ما تعاين بنفسك وتتأكد من الأوراق. أضمن مش طرف في البيع ده.</Alert>
      <ClassifiedsWizard governorates={govs.map((g) => ({ id: g.id, nameAr: g.nameAr }))} />
      <p className="text-xs text-muted">النشر مجاني. مفيش رسوم ولا دفع جوه أضمن، والإعلان بيقعد 60 يوم وتقدر تجدده.</p>
    </div>
  );
}
