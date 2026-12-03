'use client';

import { useState } from 'react';
import { ActionForm, SubmitButton } from '@/ui/action-form';
import { Checkbox, Field, Input, Select, Textarea } from '@/ui/form';
import { Button } from '@/ui/button';
import { createListingAction } from '@/app/_actions/classifieds';
import {
  CLASSIFIED_CATEGORIES,
  FINISHINGS,
  FINISHING_LABELS,
  FUEL_LABELS,
  FUEL_TYPES,
  LISTING_KINDS,
  LISTING_KIND_LABELS,
  PAYMENT_METHODS,
  PAYMENT_METHOD_LABELS,
  PROPERTY_TYPES,
  PROPERTY_TYPE_LABELS,
  SECTION_LABELS,
  TRANSMISSIONS,
  TRANSMISSION_LABELS,
  VEHICLE_BRANDS,
  VEHICLE_BRAND_LABELS,
  VEHICLE_CONDITIONS,
  VEHICLE_CONDITION_LABELS,
  type ClassifiedSection,
} from '@/domain/classifieds';
import { formatEGP } from '@/lib/format';

const STEPS = ['القسم', 'المواصفات', 'الصور', 'السعر والمكان', 'مراجعة ونشر'];

/**
 * The publishing wizard: القسم ← المواصفات ← الصور ← السعر والمكان ← مراجعة ← نشر. One form, five visible steps; the
 * specification fields are collected into a JSON field the server validates against the section's own schema.
 */
export function ClassifiedsWizard({ governorates }: { governorates: { id: number; nameAr: string }[] }) {
  const [step, setStep] = useState(0);
  const [section, setSection] = useState<ClassifiedSection>('vehicles');
  const [category, setCategory] = useState('');
  const [specs, setSpecs] = useState<Record<string, string>>({});
  const [price, setPrice] = useState('');
  const [negotiable, setNegotiable] = useState(false);
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [governorateId, setGovernorateId] = useState('');
  const [area, setArea] = useState('');
  const [pin, setPin] = useState<{ lat: number; lng: number } | null>(null);
  const [photoCount, setPhotoCount] = useState(0);

  const categories = CLASSIFIED_CATEGORIES.filter((c) => c.section === section);
  const set = (k: string, v: string) => setSpecs((s) => ({ ...s, [k]: v }));

  /** Only the fields the section's schema knows; empty optionals are dropped so the server sees a clean object. */
  function specsPayload(): Record<string, unknown> {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(specs)) {
      if (v === '') continue;
      out[k] = ['year', 'mileageKm', 'engineCc', 'ownersCount', 'areaSqm', 'rooms', 'bathrooms', 'floor', 'downPaymentPiasters'].includes(k) ? Number(v) : v;
    }
    if (section === 'real-estate' && out.paymentMethod === 'INSTALLMENT' && typeof out.downPaymentPiasters === 'number') {
      // The form takes pounds; the domain stores piasters.
      out.downPaymentPiasters = Math.round(out.downPaymentPiasters * 100);
    }
    return out;
  }

  const canNext =
    step === 0 ? !!category : step === 1 ? requiredSpecsFilled(section, specs) : step === 2 ? photoCount >= 3 : step === 3 ? !!price && !!governorateId && area.trim().length >= 2 : title.trim().length >= 3 && description.trim().length >= 30;

  return (
    <ActionForm action={createListingAction} className="card space-y-4 p-4" encType="multipart/form-data">
      <ol className="flex flex-wrap gap-2 text-xs" aria-label="خطوات النشر">
        {STEPS.map((s, i) => (
          <li key={s} className={i === step ? 'rounded-full bg-brand-700 px-3 py-1 font-bold text-white' : i < step ? 'rounded-full bg-emerald-100 px-3 py-1 text-emerald-900' : 'rounded-full bg-page px-3 py-1 text-muted'}>
            {i + 1}. {s}
          </li>
        ))}
      </ol>

      <input type="hidden" name="section" value={section} />
      <input type="hidden" name="category" value={category} />
      <input type="hidden" name="specs" value={JSON.stringify(specsPayload())} />
      <input type="hidden" name="price" value={price} />
      {negotiable && <input type="hidden" name="negotiable" value="on" />}
      <input type="hidden" name="title" value={title} />
      <input type="hidden" name="description" value={description} />
      <input type="hidden" name="governorateId" value={governorateId} />
      <input type="hidden" name="area" value={area} />
      {pin && <input type="hidden" name="lat" value={pin.lat} />}
      {pin && <input type="hidden" name="lng" value={pin.lng} />}

      {step === 0 && (
        <div className="space-y-3">
          <Field label="القسم" required>
            <div className="flex flex-wrap gap-3">
              {(['vehicles', 'real-estate'] as ClassifiedSection[]).map((s) => (
                <label key={s} className={section === s ? 'rounded-xl border-2 border-brand-700 px-4 py-2 font-bold' : 'rounded-xl border border-line px-4 py-2'}>
                  <input type="radio" name="sectionChoice" className="sr-only" checked={section === s} onChange={() => { setSection(s); setCategory(''); setSpecs({}); }} /> {SECTION_LABELS[s]}
                </label>
              ))}
            </div>
          </Field>
          <Field label="القسم الفرعي" htmlFor="categoryPick" required>
            <Select id="categoryPick" value={category} onChange={(e) => setCategory(e.target.value)} required>
              <option value="">اختار</option>
              {categories.map((c) => (
                <option key={c.slug} value={c.slug}>{c.label}</option>
              ))}
            </Select>
          </Field>
        </div>
      )}

      {step === 1 && section === 'vehicles' && (
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="الماركة" htmlFor="brand" required>
            <Select id="brand" value={specs.brand ?? ''} onChange={(e) => set('brand', e.target.value)} required>
              <option value="">اختار</option>
              {VEHICLE_BRANDS.map((b) => (
                <option key={b} value={b}>{VEHICLE_BRAND_LABELS[b]}</option>
              ))}
            </Select>
          </Field>
          <Field label="الموديل" htmlFor="model" required>
            <Input id="model" value={specs.model ?? ''} onChange={(e) => set('model', e.target.value)} required />
          </Field>
          <Field label="سنة الصنع" htmlFor="year" required>
            <Input id="year" inputMode="numeric" value={specs.year ?? ''} onChange={(e) => set('year', e.target.value)} required />
          </Field>
          <Field label="الكيلومترات" htmlFor="mileage" required>
            <Input id="mileage" inputMode="numeric" value={specs.mileageKm ?? ''} onChange={(e) => set('mileageKm', e.target.value)} required />
          </Field>
          <Field label="ناقل الحركة" htmlFor="transmission" required>
            <Select id="transmission" value={specs.transmission ?? ''} onChange={(e) => set('transmission', e.target.value)} required>
              <option value="">اختار</option>
              {TRANSMISSIONS.map((t) => (
                <option key={t} value={t}>{TRANSMISSION_LABELS[t]}</option>
              ))}
            </Select>
          </Field>
          <Field label="الوقود" htmlFor="fuel" required>
            <Select id="fuel" value={specs.fuel ?? ''} onChange={(e) => set('fuel', e.target.value)} required>
              <option value="">اختار</option>
              {FUEL_TYPES.map((t) => (
                <option key={t} value={t}>{FUEL_LABELS[t]}</option>
              ))}
            </Select>
          </Field>
          <Field label="الحالة" htmlFor="condition" required>
            <Select id="condition" value={specs.condition ?? ''} onChange={(e) => set('condition', e.target.value)} required>
              <option value="">اختار</option>
              {VEHICLE_CONDITIONS.map((c) => (
                <option key={c} value={c}>{VEHICLE_CONDITION_LABELS[c]}</option>
              ))}
            </Select>
          </Field>
          <Field label="سعة المحرك (CC)" htmlFor="engineCc">
            <Input id="engineCc" inputMode="numeric" value={specs.engineCc ?? ''} onChange={(e) => set('engineCc', e.target.value)} />
          </Field>
          <Field label="اللون" htmlFor="color">
            <Input id="color" value={specs.color ?? ''} onChange={(e) => set('color', e.target.value)} />
          </Field>
          <Field label="عدد الملاك" htmlFor="ownersCount">
            <Input id="ownersCount" inputMode="numeric" value={specs.ownersCount ?? ''} onChange={(e) => set('ownersCount', e.target.value)} />
          </Field>
          <Field label="الرخصة سارية لحد (YYYY-MM)" htmlFor="license">
            <Input id="license" placeholder="2027-03" dir="ltr" value={specs.licenseValidUntil ?? ''} onChange={(e) => set('licenseValidUntil', e.target.value)} />
          </Field>
        </div>
      )}

      {step === 1 && section === 'real-estate' && (
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="نوع الإعلان" htmlFor="listingKind" required>
            <Select id="listingKind" value={specs.listingKind ?? ''} onChange={(e) => set('listingKind', e.target.value)} required>
              <option value="">اختار</option>
              {LISTING_KINDS.map((k) => (
                <option key={k} value={k}>{LISTING_KIND_LABELS[k]}</option>
              ))}
            </Select>
          </Field>
          <Field label="نوع العقار" htmlFor="propertyType" required>
            <Select id="propertyType" value={specs.propertyType ?? ''} onChange={(e) => set('propertyType', e.target.value)} required>
              <option value="">اختار</option>
              {PROPERTY_TYPES.map((p) => (
                <option key={p} value={p}>{PROPERTY_TYPE_LABELS[p]}</option>
              ))}
            </Select>
          </Field>
          <Field label="المساحة (م²)" htmlFor="areaSqm" required>
            <Input id="areaSqm" inputMode="numeric" value={specs.areaSqm ?? ''} onChange={(e) => set('areaSqm', e.target.value)} required />
          </Field>
          <Field label="الغرف" htmlFor="rooms" required={isResidential(specs.propertyType)}>
            <Input id="rooms" inputMode="numeric" value={specs.rooms ?? ''} onChange={(e) => set('rooms', e.target.value)} />
          </Field>
          <Field label="الحمامات" htmlFor="bathrooms" required={isResidential(specs.propertyType)}>
            <Input id="bathrooms" inputMode="numeric" value={specs.bathrooms ?? ''} onChange={(e) => set('bathrooms', e.target.value)} />
          </Field>
          <Field label="الدور" htmlFor="floor">
            <Input id="floor" inputMode="numeric" value={specs.floor ?? ''} onChange={(e) => set('floor', e.target.value)} />
          </Field>
          <Field label="التشطيب" htmlFor="finishing" required>
            <Select id="finishing" value={specs.finishing ?? ''} onChange={(e) => set('finishing', e.target.value)} required>
              <option value="">اختار</option>
              {FINISHINGS.map((f) => (
                <option key={f} value={f}>{FINISHING_LABELS[f]}</option>
              ))}
            </Select>
          </Field>
          <Field label="مفروش" htmlFor="furnished" required>
            <Select id="furnished" value={specs.furnished ?? ''} onChange={(e) => set('furnished', e.target.value)} required>
              <option value="">اختار</option>
              <option value="YES">نعم</option>
              <option value="NO">لا</option>
            </Select>
          </Field>
          <Field label="طريقة الدفع" htmlFor="paymentMethod" required>
            <Select id="paymentMethod" value={specs.paymentMethod ?? ''} onChange={(e) => set('paymentMethod', e.target.value)} required>
              <option value="">اختار</option>
              {PAYMENT_METHODS.map((p) => (
                <option key={p} value={p}>{PAYMENT_METHOD_LABELS[p]}</option>
              ))}
            </Select>
          </Field>
          {specs.paymentMethod === 'INSTALLMENT' && (
            <Field label="المقدم (ج.م)" htmlFor="downPayment" required>
              <Input id="downPayment" inputMode="numeric" value={specs.downPaymentPiasters ?? ''} onChange={(e) => set('downPaymentPiasters', e.target.value)} />
            </Field>
          )}
          <Field label="الكمبوند" htmlFor="compound">
            <Input id="compound" value={specs.compound ?? ''} onChange={(e) => set('compound', e.target.value)} />
          </Field>
        </div>
      )}

      {step === 2 && (
        <Field label="صور الإعلان (3 لـ20 صورة)" htmlFor="photos" required hint="بنشيل بيانات التصوير (EXIF و GPS) تلقائياً قبل النشر.">
          <input id="photos" type="file" name="photos" accept="image/*" multiple required className="text-sm" onChange={(e) => setPhotoCount(e.target.files?.length ?? 0)} />
          <p className="mt-1 text-xs text-muted">{photoCount ? `اخترت ${photoCount} صورة` : 'لازم 3 صور على الأقل'}</p>
        </Field>
      )}

      {step === 3 && (
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="السعر (ج.م)" htmlFor="priceInput" required>
            <Input id="priceInput" inputMode="numeric" value={price} onChange={(e) => setPrice(e.target.value)} required />
          </Field>
          <label className="flex items-center gap-2 self-end text-sm">
            <Checkbox checked={negotiable} onChange={(e) => setNegotiable(e.target.checked)} label="قابل للتفاوض" />
          </label>
          <Field label="المحافظة" htmlFor="gov" required>
            <Select id="gov" value={governorateId} onChange={(e) => setGovernorateId(e.target.value)} required>
              <option value="">اختار</option>
              {governorates.map((g) => (
                <option key={g.id} value={g.id}>{g.nameAr}</option>
              ))}
            </Select>
          </Field>
          <Field label="المنطقة" htmlFor="areaInput" required>
            <Input id="areaInput" value={area} onChange={(e) => setArea(e.target.value)} required />
          </Field>
          <div className="sm:col-span-2">
            <Button type="button" variant="outline" size="sm" onClick={() => {
              if (!navigator.geolocation) return;
              navigator.geolocation.getCurrentPosition((p) => setPin({ lat: p.coords.latitude, lng: p.coords.longitude }));
            }}>
              {pin ? 'الموقع التقريبي اتحدد' : 'حدد موقع تقريبي (اختياري)'}
            </Button>
            <p className="mt-1 text-xs text-muted">الموقع بيتخزن مشفّر، والزوار بيشوفوا المنطقة بس مش العنوان بالظبط.</p>
          </div>
        </div>
      )}

      {step === 4 && (
        <div className="space-y-3">
          <Field label="عنوان الإعلان" htmlFor="titleInput" required>
            <Input id="titleInput" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={120} required />
          </Field>
          <Field label="الوصف (30 لـ2000 حرف)" htmlFor="descInput" required>
            <Textarea id="descInput" value={description} onChange={(e) => setDescription(e.target.value)} maxLength={2000} rows={6} required />
          </Field>
          <p className="text-xs text-muted">{description.trim().length} / 2000</p>
          <div className="rounded-xl bg-page p-3 text-sm">
            <p className="font-bold">ملخص</p>
            <p>{SECTION_LABELS[section]} · {CLASSIFIED_CATEGORIES.find((c) => c.slug === category)?.label ?? '—'}</p>
            <p>{price ? formatEGP(Number(price) * 100) : '—'} {negotiable ? '· قابل للتفاوض' : ''}</p>
            <p>{area} · {governorates.find((g) => String(g.id) === governorateId)?.nameAr ?? '—'}</p>
            <p>{photoCount} صورة</p>
          </div>
          <p className="text-xs text-muted">أول إعلان ليك بيتراجع يدوي قبل ما ينزل. النشر مجاني، ومفيش دفع جوه أضمن.</p>
        </div>
      )}

      <div className="flex items-center justify-between gap-2">
        <Button type="button" variant="ghost" size="sm" onClick={() => setStep((s) => Math.max(0, s - 1))} disabled={step === 0}>السابق</Button>
        {step < 4 ? (
          <Button type="button" size="sm" onClick={() => setStep((s) => Math.min(4, s + 1))} disabled={!canNext}>التالي</Button>
        ) : (
          <SubmitButton pendingText="بننشر...">نشر الإعلان</SubmitButton>
        )}
      </div>
    </ActionForm>
  );
}

function isResidential(propertyType: string | undefined): boolean {
  return !!propertyType && ['APARTMENT', 'VILLA', 'TOWNHOUSE', 'CHALET'].includes(propertyType);
}

/** Client-side completeness gate so the wizard can advance; the server re-validates everything. */
function requiredSpecsFilled(section: ClassifiedSection, s: Record<string, string>): boolean {
  if (section === 'vehicles') return ['brand', 'model', 'year', 'mileageKm', 'transmission', 'fuel', 'condition'].every((k) => !!s[k]);
  const base = ['listingKind', 'propertyType', 'areaSqm', 'finishing', 'furnished', 'paymentMethod'].every((k) => !!s[k]);
  if (!base) return false;
  if (isResidential(s.propertyType) && (!s.rooms || !s.bathrooms)) return false;
  if (s.paymentMethod === 'INSTALLMENT' && !s.downPaymentPiasters) return false;
  return true;
}
