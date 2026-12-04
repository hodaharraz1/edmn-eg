import { saveAddressAction } from '@/app/_actions/checkout';
import { MapAddressPicker } from '@/app/_components/map-address-picker';
import { allGovernorates } from '@/server/web/context';
import { ActionForm, FieldError, SubmitButton } from '@/ui/action-form';
import { Checkbox, Field, Input, Select } from '@/ui/form';
import type { addresses } from '@/server/db/schema';

export async function AddressForm({ back, address, defaultName, defaultPhone, quick, idPrefix = '' }: { back?: string; address?: typeof addresses.$inferSelect; defaultName?: string; defaultPhone?: string; quick?: { governorateId: number; city: string; lat?: number; lng?: number } | null; idPrefix?: string }) {
  const govs = await allGovernorates();
  return (
    <ActionForm action={saveAddressAction} className="grid gap-3 sm:grid-cols-2" successMessage="العنوان اتحفظ">
      {back && <input type="hidden" name="back" value={back} />}
      {address && <input type="hidden" name="id" value={address.id} />}
      {/* PKG-LOCATION-01 (owner spec): the map button sits above the form, fills the recognized
          fields (never auto-submits) and carries the pin in hidden fields; encrypted server-side. */}
      <div className="sm:col-span-2"><MapAddressPicker fieldPrefix={idPrefix} coordsNamePrefix="" initialPin={quick?.lat != null && quick?.lng != null ? { lat: quick.lat, lng: quick.lng } : undefined} /></div>
      <Field label="اسم المستلم" htmlFor={`${idPrefix}recipientName`} required>
        <Input id={`${idPrefix}recipientName`} name="recipientName" defaultValue={address?.recipientName ?? defaultName} required />
        <FieldError name="recipientName" />
      </Field>
      <Field label="رقم الموبايل" htmlFor={`${idPrefix}phone`} required>
        <Input id={`${idPrefix}phone`} name="phone" type="tel" dir="ltr" className="text-start" defaultValue={address?.phone ?? defaultPhone?.replace('+20', '0')} required />
        <FieldError name="phone" />
      </Field>
      <Field label="المحافظة" htmlFor={`${idPrefix}governorateId`} required>
        <Select id={`${idPrefix}governorateId`} name="governorateId" defaultValue={address?.governorateId ?? quick?.governorateId ?? ''} required>
          <option value="" disabled>اختار المحافظة</option>
          {govs.map((g) => (
            <option key={g.id} value={g.id}>{g.nameAr}</option>
          ))}
        </Select>
        <FieldError name="governorateId" />
      </Field>
      <Field label="المدينة / المنطقة" htmlFor={`${idPrefix}city`} required>
        <Input id={`${idPrefix}city`} name="city" defaultValue={address?.city ?? quick?.city} required />
      </Field>
      <Field label="الحي" htmlFor={`${idPrefix}district`}>
        <Input id={`${idPrefix}district`} name="district" defaultValue={address?.district ?? ''} />
      </Field>
      <Field label="الشارع" htmlFor={`${idPrefix}street`} required>
        <Input id={`${idPrefix}street`} name="street" defaultValue={address?.street} required />
      </Field>
      <div className="grid grid-cols-3 gap-2 sm:col-span-2">
        {/* PKG-LOCATION-01 (owner spec): marked required to the customer; the server keeps them optional. */}
        <Field label="رقم العمارة (لو موجود)" htmlFor={`${idPrefix}building`}><Input id={`${idPrefix}building`} name="building" defaultValue={address?.building ?? ''} /></Field>
        <Field label="الدور (لو موجود)" htmlFor={`${idPrefix}floor`}><Input id={`${idPrefix}floor`} name="floor" defaultValue={address?.floor ?? ''} /></Field>
        <Field label="الشقة (لو موجود)" htmlFor={`${idPrefix}apartment`}><Input id={`${idPrefix}apartment`} name="apartment" defaultValue={address?.apartment ?? ''} /></Field>
      </div>
      <Field label="علامة مميزة" htmlFor={`${idPrefix}landmark`} className="sm:col-span-2"><Input id={`${idPrefix}landmark`} name="landmark" defaultValue={address?.landmark ?? ''} /></Field>
      <Field label="اسم العنوان (اختياري)" htmlFor={`${idPrefix}label`}><Input id={`${idPrefix}label`} name="label" placeholder="البيت / الشغل" defaultValue={address?.label ?? ''} /></Field>
      <div className="flex items-end"><Checkbox name="isDefault" defaultChecked={address?.isDefault} label="خليه العنوان الافتراضي" /></div>
      <div className="sm:col-span-2"><SubmitButton>حفظ العنوان</SubmitButton></div>
    </ActionForm>
  );
}
