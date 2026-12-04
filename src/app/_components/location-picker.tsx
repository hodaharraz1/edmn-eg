'use client';

import { Field, Input, Select, Textarea } from '@/ui/form';
import { MapAddressPicker } from '@/app/_components/map-address-picker';

type Gov = { id: number; nameAr: string };
export type LocationDefaults = Partial<{ governorateId: number; city: string; street: string; building: string; floor: string; apartment: string; landmark: string; notes: string }>;

/**
 * Address entry with «📍 حدد موقعي على الخريطة».
 * PKG-LOCATION-01 (owner spec): the map picker REPLACES the old GPS-only flow — one permission
 * prompt inside the map, the pin prefills the written fields (never auto-submits) and rides in
 * the same hidden fields the GPS flow used, encrypted server-side. The manual form always works.
 */
export function LocationPicker({ prefix = 'loc_', governorates, defaults, title = 'تحديد موقع الاستلام' }: { prefix?: string; governorates: Gov[]; defaults?: LocationDefaults; title?: string }) {
  return (
    <fieldset className="space-y-3 rounded-xl border border-line p-4" data-testid="location-picker">
      <legend className="px-1 text-sm font-bold">{title}</legend>
      <MapAddressPicker fieldPrefix={prefix} coordsNamePrefix={prefix} />
      <p className="text-xs text-muted">الموقع بيظهر بس للطرف التاني في الصفقة في المرحلة المناسبة، ولفريق التشغيل المختص.</p>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="المحافظة" htmlFor={`${prefix}governorateId`} required>
          <Select id={`${prefix}governorateId`} name={`${prefix}governorateId`} defaultValue={defaults?.governorateId ?? ''} required>
            <option value="" disabled>اختار المحافظة</option>
            {governorates.map((g) => <option key={g.id} value={g.id}>{g.nameAr}</option>)}
          </Select>
        </Field>
        <Field label="المدينة / المنطقة" htmlFor={`${prefix}city`} required><Input id={`${prefix}city`} name={`${prefix}city`} defaultValue={defaults?.city} required minLength={2} /></Field>
      </div>
      <Field label="الشارع" htmlFor={`${prefix}street`} required><Input id={`${prefix}street`} name={`${prefix}street`} defaultValue={defaults?.street} required minLength={2} /></Field>
      <div className="grid grid-cols-3 gap-3">
        <Field label="رقم العمارة (لو موجود)" htmlFor={`${prefix}building`}><Input id={`${prefix}building`} name={`${prefix}building`} defaultValue={defaults?.building} /></Field>
        <Field label="الدور (لو موجود)" htmlFor={`${prefix}floor`}><Input id={`${prefix}floor`} name={`${prefix}floor`} defaultValue={defaults?.floor} /></Field>
        <Field label="الشقة (لو موجود)" htmlFor={`${prefix}apartment`}><Input id={`${prefix}apartment`} name={`${prefix}apartment`} defaultValue={defaults?.apartment} /></Field>
      </div>
      <Field label="علامة مميزة" htmlFor={`${prefix}landmark`}><Input id={`${prefix}landmark`} name={`${prefix}landmark`} defaultValue={defaults?.landmark} placeholder="جنب…" /></Field>
      <Field label="ملاحظات للتسليم" htmlFor={`${prefix}notes`}><Textarea id={`${prefix}notes`} name={`${prefix}notes`} rows={2} defaultValue={defaults?.notes} /></Field>
    </fieldset>
  );
}
