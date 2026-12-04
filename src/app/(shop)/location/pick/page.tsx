import type { Metadata } from 'next';
import { setQuickLocationAction } from '@/app/_actions/shop';
import { MapAddressPicker } from '@/app/_components/map-address-picker';
import { allGovernorates, deliveryQuickLocation } from '@/server/web/context';
import { PageHeader } from '@/ui/data';
import { Field, Input, Select } from '@/ui/form';

export const metadata: Metadata = { title: 'موقع التوصيل', robots: { index: false } };

/**
 * PKG-LOCATION-02 (owner answers 2026-12-01): the quick location picker — governorate + area + optional pin
 * on the SAME map component as PKG-LOCATION-01 (no new map). Device-saved, no name, no phone; the visitor
 * sees shipping fees and delivery time priced by it. Phone verification at order confirmation is untouched.
 * The form posts natively (works before hydration) and returns the visitor to where he was.
 */
export default async function QuickLocationPickPage(props: PageProps<'/location/pick'>) {
  const sp = await props.searchParams;
  const back = typeof sp.back === 'string' && sp.back.startsWith('/') && !sp.back.startsWith('//') ? sp.back : '/';
  const govs = await allGovernorates();
  const quick = await deliveryQuickLocation();
  return (
    <div className="container-page py-6">
      <PageHeader title="موقع التوصيل" description="اختار المحافظة والمنطقة وشوف مصاريف الشحن ومدة التوصيل، من غير اسم أو رقم موبايل." />
      <form action={setQuickLocationAction as unknown as (fd: FormData) => void} className="card mt-4 grid max-w-xl gap-3 p-5" data-testid="quick-location-form">
        <input type="hidden" name="back" value={back} />
        {/* The pin is optional; it fills the governorate and area when recognized and rides in hidden fields. */}
        <MapAddressPicker fieldPrefix="" coordsNamePrefix="" initialPin={quick?.lat != null && quick?.lng != null ? { lat: quick.lat, lng: quick.lng } : undefined} />
        <Field label="المحافظة" htmlFor="governorateId" required>
          <Select id="governorateId" name="governorateId" defaultValue={quick?.governorateId ?? ''} required>
            <option value="" disabled>اختار المحافظة</option>
            {govs.map((g) => (
              <option key={g.id} value={g.id}>{g.nameAr}</option>
            ))}
          </Select>
        </Field>
        <Field label="المدينة / المنطقة" htmlFor="city">
          <Input id="city" name="area" maxLength={100} defaultValue={quick?.area ?? ''} />
        </Field>
        {quick?.lat !== undefined && <p className="text-xs text-brand-700">الدبوس اتحط ✓</p>}
        <div>
          <button className="h-11 rounded-xl bg-brand-700 px-6 text-sm font-semibold text-white hover:bg-brand-800" data-testid="quick-location-save">احفظ الموقع</button>
        </div>
      </form>
    </div>
  );
}
