import { z } from 'zod';
import { formatEGP } from '@/lib/format';

/**
 * PKG-CLASSIFIEDS-01: classified ads taxonomy (vehicles + real estate), shared by the server (validation),
 * the web pages and the tests. These are classifieds, not catalog products: no cart, no checkout, no payment.
 */
export const CLASSIFIED_SECTIONS = ['vehicles', 'real-estate'] as const;
export type ClassifiedSection = (typeof CLASSIFIED_SECTIONS)[number];

export const SECTION_LABELS: Record<ClassifiedSection, string> = {
  vehicles: 'سيارات ومركبات',
  'real-estate': 'عقارات',
};

export interface ClassifiedCategory {
  slug: string;
  section: ClassifiedSection;
  label: string;
  /** Sort order inside the section. */
  order: number;
}

/** The fixed taxonomy from the owner spec. Slugs are stable API values; labels are the only display strings. */
export const CLASSIFIED_CATEGORIES: ClassifiedCategory[] = [
  { slug: 'cars-for-sale', section: 'vehicles', label: 'عربيات للبيع', order: 1 },
  { slug: 'cars-for-rent', section: 'vehicles', label: 'عربيات للإيجار', order: 2 },
  { slug: 'motorcycles-vehicles', section: 'vehicles', label: 'موتوسيكلات وسكوتر', order: 3 },
  { slug: 'commercial-vehicles', section: 'vehicles', label: 'نقل ومركبات تجارية', order: 4 },
  { slug: 'vehicles-other', section: 'vehicles', label: 'أخرى في السيارات', order: 5 },
  { slug: 'apartments-sale', section: 'real-estate', label: 'شقق للبيع', order: 1 },
  { slug: 'apartments-rent', section: 'real-estate', label: 'شقق للإيجار', order: 2 },
  { slug: 'villas', section: 'real-estate', label: 'فيلات وتاون هاوس', order: 3 },
  { slug: 'commercial-property', section: 'real-estate', label: 'محلات ومكاتب وعيادات', order: 4 },
  { slug: 'land', section: 'real-estate', label: 'أراضي', order: 5 },
  { slug: 'vacation-homes', section: 'real-estate', label: 'شاليهات ومصايف', order: 6 },
  { slug: 'real-estate-other', section: 'real-estate', label: 'أخرى في العقارات', order: 7 },
];

export const CATEGORY_SLUGS = CLASSIFIED_CATEGORIES.map((c) => c.slug);
export const VEHICLE_CATEGORY_SLUGS = CLASSIFIED_CATEGORIES.filter((c) => c.section === 'vehicles').map((c) => c.slug);
export const REAL_ESTATE_CATEGORY_SLUGS = CLASSIFIED_CATEGORIES.filter((c) => c.section === 'real-estate').map((c) => c.slug);

export function categoryOf(slug: string): ClassifiedCategory | undefined {
  return CLASSIFIED_CATEGORIES.find((c) => c.slug === slug);
}

/** A «للبيع» category can only carry a SALE ad and a «للإيجار» category a RENT ad. */
export function categoryListingKind(slug: string): 'SALE' | 'RENT' | null {
  if (slug.endsWith('-sale') || slug === 'villas' || slug === 'land' || slug === 'commercial-property' || slug === 'vacation-homes') return 'SALE';
  if (slug.endsWith('-rent')) return 'RENT';
  return null;
}

/** The fixed safety warning the owner requires on every listing page. Never shortened, never localised away. */
export const CLASSIFIED_SAFETY_WARNING = 'متدفعش أي عربون أو فلوس قبل ما تعاين بنفسك وتتأكد من الأوراق. أضمن مش طرف في البيع ده.';

/* ───────────────────────── Vehicle specifications ───────────────────────── */

export const VEHICLE_BRANDS = [
  'toyota',
  'hyundai',
  'kia',
  'chevrolet',
  'nissan',
  'bmw',
  'mercedes',
  'fiat',
  'renault',
  'skoda',
  'mg',
  'chery',
  'other',
] as const;

export const VEHICLE_BRAND_LABELS: Record<(typeof VEHICLE_BRANDS)[number], string> = {
  toyota: 'تويوتا',
  hyundai: 'هيونداي',
  kia: 'كيا',
  chevrolet: 'شيفروليه',
  nissan: 'نيسان',
  bmw: 'بي إم دبليو',
  mercedes: 'مرسيدس',
  fiat: 'فيات',
  renault: 'رينو',
  skoda: 'سكودا',
  mg: 'إم جي',
  chery: 'شيري',
  other: 'أخرى',
};

export const TRANSMISSIONS = ['AUTOMATIC', 'MANUAL'] as const;
export const TRANSMISSION_LABELS: Record<(typeof TRANSMISSIONS)[number], string> = { AUTOMATIC: 'أوتوماتيك', MANUAL: 'مانيوال' };

export const FUEL_TYPES = ['PETROL', 'DIESEL', 'GAS', 'ELECTRIC', 'HYBRID'] as const;
export const FUEL_LABELS: Record<(typeof FUEL_TYPES)[number], string> = {
  PETROL: 'بنزين',
  DIESEL: 'سولار',
  GAS: 'غاز',
  ELECTRIC: 'كهرباء',
  HYBRID: 'هايبرد',
};

export const VEHICLE_CONDITIONS = ['ZERO', 'USED'] as const;
export const VEHICLE_CONDITION_LABELS: Record<(typeof VEHICLE_CONDITIONS)[number], string> = { ZERO: 'زيرو', USED: 'مستعمل' };

const CURRENT_YEAR = new Date().getFullYear();

export const vehicleSpecSchema = z
  .object({
    brand: z.enum(VEHICLE_BRANDS),
    model: z.string().trim().min(1).max(60),
    year: z.number().int().min(1950).max(CURRENT_YEAR + 1),
    mileageKm: z.number().int().min(0).max(2_000_000),
    transmission: z.enum(TRANSMISSIONS),
    fuel: z.enum(FUEL_TYPES),
    condition: z.enum(VEHICLE_CONDITIONS),
    engineCc: z.number().int().min(50).max(10_000).optional(),
    color: z.string().trim().max(30).optional(),
    ownersCount: z.number().int().min(1).max(20).optional(),
    /** YYYY-MM — the month the licence runs to. */
    licenseValidUntil: z
      .string()
      .regex(/^\d{4}-(0[1-9]|1[0-2])$/)
      .optional(),
  })
  .strict();

export type VehicleSpec = z.infer<typeof vehicleSpecSchema>;

/* ───────────────────────── Real-estate specifications ───────────────────────── */

export const LISTING_KINDS = ['SALE', 'RENT'] as const;
export const LISTING_KIND_LABELS: Record<(typeof LISTING_KINDS)[number], string> = { SALE: 'بيع', RENT: 'إيجار' };

export const PROPERTY_TYPES = ['APARTMENT', 'VILLA', 'TOWNHOUSE', 'SHOP', 'OFFICE', 'CLINIC', 'LAND', 'CHALET', 'OTHER'] as const;
export const PROPERTY_TYPE_LABELS: Record<(typeof PROPERTY_TYPES)[number], string> = {
  APARTMENT: 'شقة',
  VILLA: 'فيلا',
  TOWNHOUSE: 'تاون هاوس',
  SHOP: 'محل',
  OFFICE: 'مكتب',
  CLINIC: 'عيادة',
  LAND: 'أرض',
  CHALET: 'شاليه',
  OTHER: 'أخرى',
};
/** Rooms and bathrooms are mandatory only for residential property. */
export const RESIDENTIAL_PROPERTY_TYPES = ['APARTMENT', 'VILLA', 'TOWNHOUSE', 'CHALET'] as const;

export const FINISHINGS = ['BRICK', 'SEMI_FINISHED', 'FULLY_FINISHED', 'SUPER_LUX'] as const;
export const FINISHING_LABELS: Record<(typeof FINISHINGS)[number], string> = {
  BRICK: 'على الطوب',
  SEMI_FINISHED: 'نص تشطيب',
  FULLY_FINISHED: 'تشطيب كامل',
  SUPER_LUX: 'سوبر لوكس',
};

export const PAYMENT_METHODS = ['CASH', 'INSTALLMENT'] as const;
export const PAYMENT_METHOD_LABELS: Record<(typeof PAYMENT_METHODS)[number], string> = { CASH: 'كاش', INSTALLMENT: 'تقسيط' };

export const realEstateSpecSchema = z
  .object({
    listingKind: z.enum(LISTING_KINDS),
    propertyType: z.enum(PROPERTY_TYPES),
    areaSqm: z.number().int().min(10).max(100_000),
    rooms: z.number().int().min(0).max(30).optional(),
    bathrooms: z.number().int().min(0).max(20).optional(),
    floor: z.number().int().min(-3).max(60).optional(),
    finishing: z.enum(FINISHINGS),
    furnished: z.enum(['YES', 'NO']),
    paymentMethod: z.enum(PAYMENT_METHODS),
    /** Shown only with INSTALLMENT; piasters, like every amount in EDMN. */
    downPaymentPiasters: z.number().int().min(0).optional(),
    compound: z.string().trim().max(80).optional(),
  })
  .strict()
  .superRefine((v, ctx) => {
    if ((RESIDENTIAL_PROPERTY_TYPES as readonly string[]).includes(v.propertyType)) {
      if (v.rooms === undefined) ctx.addIssue({ code: 'custom', path: ['rooms'], message: 'عدد الغرف مطلوب للسكني' });
      if (v.bathrooms === undefined) ctx.addIssue({ code: 'custom', path: ['bathrooms'], message: 'عدد الحمامات مطلوب للسكني' });
    }
    if (v.paymentMethod === 'INSTALLMENT' && v.downPaymentPiasters === undefined) {
      ctx.addIssue({ code: 'custom', path: ['downPaymentPiasters'], message: 'المقدم مطلوب مع التقسيط' });
    }
  });

export type RealEstateSpec = z.infer<typeof realEstateSpecSchema>;

/** Which spec schema a category validates against. */
export function specSchemaFor(section: ClassifiedSection): typeof vehicleSpecSchema | typeof realEstateSpecSchema {
  return section === 'vehicles' ? vehicleSpecSchema : realEstateSpecSchema;
}

/* ───────────────────────── Browsing ───────────────────────── */

export const CLASSIFIED_SORTS = ['newest', 'cheapest', 'priciest'] as const;
export type ClassifiedSort = (typeof CLASSIFIED_SORTS)[number];
export const CLASSIFIED_SORT_LABELS: Record<ClassifiedSort, string> = { newest: 'الأحدث', cheapest: 'الأرخص', priciest: 'الأغلى' };

/** Card headline: the three specs that matter for the section, e.g. «2019 · 85,000 كم · أوتوماتيك». */
export function cardSpecLine(section: ClassifiedSection, specs: Record<string, unknown>): string {
  if (section === 'vehicles') {
    const s = specs as Partial<VehicleSpec>;
    const parts: string[] = [];
    if (s.year) parts.push(String(s.year));
    if (typeof s.mileageKm === 'number') parts.push(`${s.mileageKm.toLocaleString('en-US')} كم`);
    if (s.transmission) parts.push(TRANSMISSION_LABELS[s.transmission]);
    return parts.join(' · ');
  }
  const s = specs as Partial<RealEstateSpec>;
  const parts: string[] = [];
  if (typeof s.rooms === 'number') parts.push(`${s.rooms} غرف`);
  if (typeof s.areaSqm === 'number') parts.push(`${s.areaSqm} م²`);
  if (s.finishing) parts.push(FINISHING_LABELS[s.finishing]);
  return parts.join(' · ');
}

/** The specs table on a listing page: label/value pairs in a stable order, unknown keys never echoed raw. */
export function specRows(section: ClassifiedSection, specs: Record<string, unknown>): { label: string; value: string }[] {
  const rows: { label: string; value: string }[] = [];
  if (section === 'vehicles') {
    const s = specs as Partial<VehicleSpec>;
    if (s.brand) rows.push({ label: 'الماركة', value: VEHICLE_BRAND_LABELS[s.brand] ?? s.brand });
    if (s.model) rows.push({ label: 'الموديل', value: s.model });
    if (s.year) rows.push({ label: 'سنة الصنع', value: String(s.year) });
    if (typeof s.mileageKm === 'number') rows.push({ label: 'الكيلومترات', value: `${s.mileageKm.toLocaleString('en-US')} كم` });
    if (s.transmission) rows.push({ label: 'ناقل الحركة', value: TRANSMISSION_LABELS[s.transmission] });
    if (s.fuel) rows.push({ label: 'الوقود', value: FUEL_LABELS[s.fuel] });
    if (s.condition) rows.push({ label: 'الحالة', value: VEHICLE_CONDITION_LABELS[s.condition] });
    if (typeof s.engineCc === 'number') rows.push({ label: 'سعة المحرك', value: `${s.engineCc} CC` });
    if (s.color) rows.push({ label: 'اللون', value: s.color });
    if (typeof s.ownersCount === 'number') rows.push({ label: 'عدد الملاك', value: String(s.ownersCount) });
    if (s.licenseValidUntil) rows.push({ label: 'الرخصة سارية لحد', value: s.licenseValidUntil });
    return rows;
  }
  const s = specs as Partial<RealEstateSpec>;
  if (s.listingKind) rows.push({ label: 'نوع الإعلان', value: LISTING_KIND_LABELS[s.listingKind] });
  if (s.propertyType) rows.push({ label: 'نوع العقار', value: PROPERTY_TYPE_LABELS[s.propertyType] });
  if (typeof s.areaSqm === 'number') rows.push({ label: 'المساحة', value: `${s.areaSqm} م²` });
  if (typeof s.rooms === 'number') rows.push({ label: 'الغرف', value: String(s.rooms) });
  if (typeof s.bathrooms === 'number') rows.push({ label: 'الحمامات', value: String(s.bathrooms) });
  if (typeof s.floor === 'number') rows.push({ label: 'الدور', value: String(s.floor) });
  if (s.finishing) rows.push({ label: 'التشطيب', value: FINISHING_LABELS[s.finishing] });
  if (s.furnished) rows.push({ label: 'مفروش', value: s.furnished === 'YES' ? 'نعم' : 'لا' });
  if (s.paymentMethod) rows.push({ label: 'طريقة الدفع', value: PAYMENT_METHOD_LABELS[s.paymentMethod] });
  if (typeof s.downPaymentPiasters === 'number' && s.downPaymentPiasters > 0) rows.push({ label: 'المقدم', value: formatEGP(s.downPaymentPiasters) });
  if (s.compound) rows.push({ label: 'الكمبوند', value: s.compound });
  return rows;
}

/** Search-dictionary words for the two sections (added to the catalog search dictionary). */
export const CLASSIFIED_SEARCH_WORDS = [
  'عربية',
  'عربيه',
  'سيارة',
  'سياره',
  'ملاكي',
  'موتوسيكل',
  'سكوتر',
  'شقة',
  'شقه',
  'فيلا',
  'أرض',
  'ارض',
  'محل',
  'شاليه',
  'إيجار',
  'ايجار',
  'تمليك',
  'عقار',
  'عقارات',
];
