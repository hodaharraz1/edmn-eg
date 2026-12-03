/**
 * PKG-LOCATION-01: match a reverse-geocoded governorate name (any language or
 * common spelling) to the seeded `governorates` row id. «الجيزة»، «محافظة
 * الجيزة» and "Giza" are the same governorate. The ids below mirror the seed
 * order in src/server/db/seed/reference.ts (GOVERNORATES); a unit test pins
 * that mapping so a seed change cannot drift silently.
 */

export interface GovernorateDef {
  id: number;
  code: string;
  nameAr: string;
  nameEn: string;
  /** Extra common spellings (Arabic prefixes, English variants), normalized the same way. */
  aliases: string[];
}

export const GOVERNORATE_DEFS: GovernorateDef[] = [
  { id: 1, code: 'CAI', nameAr: 'القاهرة', nameEn: 'Cairo', aliases: ['al qahirah', 'el cairo', 'القاهره'] },
  { id: 2, code: 'GIZ', nameAr: 'الجيزة', nameEn: 'Giza', aliases: ['gizeh', 'al jizah', 'el giza', 'الجيزه', 'giza governorate'] },
  { id: 3, code: 'ALX', nameAr: 'الإسكندرية', nameEn: 'Alexandria', aliases: ['alex', 'al iskandariyah', 'el alexandria', 'اسكندرية', 'الاسكندريه', 'الإسكندريه', 'alexandria governorate'] },
  { id: 4, code: 'QLY', nameAr: 'القليوبية', nameEn: 'Qalyubia', aliases: ['kaliobeya', 'qalubia', 'kalyubia', 'el qalyubia', 'القليوبيه', 'qalioubiya'] },
  { id: 5, code: 'SHR', nameAr: 'الشرقية', nameEn: 'Sharqia', aliases: ['sharqiya', 'ash sharqiyah', 'el sharqia', 'الشرقيه', 'sharkia', 'al sharqia'] },
  { id: 6, code: 'DKH', nameAr: 'الدقهلية', nameEn: 'Dakahlia', aliases: ['daqahliya', 'el dakahlia', 'الدقهليه', 'dakahleya'] },
  { id: 7, code: 'BHR', nameAr: 'البحيرة', nameEn: 'Beheira', aliases: ['buheira', 'el beheira', 'al buhayrah', 'البحيره', 'behira'] },
  { id: 8, code: 'GHR', nameAr: 'الغربية', nameEn: 'Gharbia', aliases: ['gharbiya', 'el gharbia', 'al gharbiyah', 'الغربيه'] },
  { id: 9, code: 'MNF', nameAr: 'المنوفية', nameEn: 'Monufia', aliases: ['menoufia', 'minufiyah', 'el monufia', 'المنوفيه', 'menofia'] },
  { id: 10, code: 'KFS', nameAr: 'كفر الشيخ', nameEn: 'Kafr El Sheikh', aliases: ['kafr al shaykh', 'kafr el sheikh', 'kafr ash sheikh', 'كفر الشيخ', 'kafr elsheikh'] },
  { id: 11, code: 'DMT', nameAr: 'دمياط', nameEn: 'Damietta', aliases: ['dumyat', 'dimyat', 'damietta governorate'] },
  { id: 12, code: 'PTS', nameAr: 'بورسعيد', nameEn: 'Port Said', aliases: ['portsaid', 'bur said', 'بور سعيد'] },
  { id: 13, code: 'ISM', nameAr: 'الإسماعيلية', nameEn: 'Ismailia', aliases: ['ismailia', 'al ismailiyah', 'الإسماعيليه', 'الاسماعيلية', 'الاسماعيليه'] },
  { id: 14, code: 'SUZ', nameAr: 'السويس', nameEn: 'Suez', aliases: ['as suways', 'el suez'] },
  { id: 15, code: 'FYM', nameAr: 'الفيوم', nameEn: 'Faiyum', aliases: ['fayoum', 'el fayoum', 'al fayyum', 'الفيوم'] },
  { id: 16, code: 'BNS', nameAr: 'بني سويف', nameEn: 'Beni Suef', aliases: ['bani suwayf', 'beni suef', 'بني سويف'] },
  { id: 17, code: 'MNY', nameAr: 'المنيا', nameEn: 'Minya', aliases: ['el minya', 'al minya', 'menia', 'el minia'] },
  { id: 18, code: 'AST', nameAr: 'أسيوط', nameEn: 'Asyut', aliases: ['assiut', 'asyut', 'اسيوط', 'asyout'] },
  { id: 19, code: 'SHG', nameAr: 'سوهاج', nameEn: 'Sohag', aliases: ['suhaj', 'sohag governorate'] },
  { id: 20, code: 'QNA', nameAr: 'قنا', nameEn: 'Qena', aliases: ['qina', 'kena', 'quena'] },
  { id: 21, code: 'LXR', nameAr: 'الأقصر', nameEn: 'Luxor', aliases: ['al uqsur', 'el luxor', 'الاقصر'] },
  { id: 22, code: 'ASN', nameAr: 'أسوان', nameEn: 'Aswan', aliases: ['asswan', 'assouan', 'اسوان'] },
  { id: 23, code: 'RSE', nameAr: 'البحر الأحمر', nameEn: 'Red Sea', aliases: ['al bahr al ahmar', 'red sea governorate', 'البحر الاحمر', 'el bahr el ahmar'] },
  { id: 24, code: 'NVL', nameAr: 'الوادي الجديد', nameEn: 'New Valley', aliases: ['al wadi al jadid', 'new valley governorate', 'الوادى الجديد', 'el wadi el gedid'] },
  { id: 25, code: 'MTR', nameAr: 'مطروح', nameEn: 'Matrouh', aliases: ['marsa matruh', 'matruh', 'مرسى مطروح', 'marsa matrouh'] },
  { id: 26, code: 'NSN', nameAr: 'شمال سيناء', nameEn: 'North Sinai', aliases: ['shamal sina', 'north sinai governorate', 'شمال سيناء'] },
  { id: 27, code: 'SSN', nameAr: 'جنوب سيناء', nameEn: 'South Sinai', aliases: ['janub sina', 'south sinai governorate', 'جنوب سيناء'] },
];

/** Lowercase, strip Arabic diacritics, normalize alef/ya/ta-marbuta, drop «محافظة»/"governorate" and punctuation. */
export function normalizeGovernorateName(raw: string): string {
  let s = raw.trim().toLowerCase();
  s = s.replace(/[ً-ْٰ]/g, '');
  s = s.replace(/[أإآٱ]/g, 'ا').replace(/ى/g, 'ي').replace(/ؤ/g, 'و').replace(/ئ/g, 'ي').replace(/ة/g, 'ه');
  s = s.replace(/محافظه/g, ' ').replace(/\bgovernorate\b/g, ' ');
  s = s.replace(/^(?:el|al)[-\s]+/g, '');
  s = s.replace(/[^\p{L}\p{N} ]+/gu, ' ').replace(/\s+/g, ' ').trim();
  return s;
}

const LOOKUP: Map<string, number> = (() => {
  const m = new Map<string, number>();
  for (const g of GOVERNORATE_DEFS) {
    for (const alias of [g.nameAr, g.nameEn, ...g.aliases]) {
      const key = normalizeGovernorateName(alias);
      if (key && !m.has(key)) m.set(key, g.id);
    }
  }
  return m;
})();

/**
 * Match one reverse-geocoded region string to a governorate id, or null when
 * nothing matches (the caller leaves the field empty for the user to fill).
 * Tries exact match first, then containment both ways for strings like
 * "Giza Governorate, Egypt".
 */
export function matchGovernorate(regionText: string | null | undefined): number | null {
  if (!regionText) return null;
  const key = normalizeGovernorateName(regionText);
  if (!key) return null;
  const exact = LOOKUP.get(key);
  if (exact) return exact;
  // Containment: "north sinai egypt" contains "north sinai"; "قنا" is contained in the raw text.
  let best: { id: number; len: number } | null = null;
  for (const [alias, id] of LOOKUP) {
    if (alias.length >= 3 && key.includes(alias)) {
      if (!best || alias.length > best.len) best = { id, len: alias.length };
    }
  }
  return best?.id ?? null;
}
