/**
 * PKG-QA-SELLERSTATS-01: Q&A content filters (owner spec — the off-platform rule is «أهم قاعدة»).
 * Anything caught is HELD for review (PENDING), never published, and the writer sees:
 * «مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.»
 */

export const QA_HELD_MESSAGE = 'مينفعش تكتب أرقام أو روابط. التعامل لازم يفضل جوه أضمن علشان فلوسك تبقى محمية.';

export type QaFilterHit = { held: true; reason: 'CONTACT_INFO' | 'PROFANITY' } | { held: false; reason: null };

const AR_DIGITS: Record<string, string> = { '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4', '٥': '5', '٦': '6', '٧': '7', '٨': '8', '٩': '9', '۰': '0', '۱': '1', '۲': '2', '۳': '3', '۴': '4', '۵': '5', '۶': '6', '۷': '7', '۸': '8', '۹': '9' };

/** Fold Arabic-Indic digits, tatweel and hamza/alef/ya variants so obfuscation does not slip past. */
export function normalizeForFilter(raw: string): string {
  let s = raw;
  for (const [k, v] of Object.entries(AR_DIGITS)) s = s.split(k).join(v);
  return s
    .replace(/ـ/g, '')
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/[ؤئ]/g, 'ء')
    .toLowerCase();
}

/* ── Egyptian mobile numbers: 01[0125]xxxxxxxx with optional +20/0020/20, spaced or dashed digits. ── */
function hasEgyptianPhone(normalized: string): boolean {
  // Digits with optional separators between them (spaces, dashes, dots, brackets).
  const spaced = /(?:\+?\s*2\s*0|0\s*0\s*2\s*0|0)?\s*0?\s*1\s*[0125](?:[\s.\-()]*\d){8}/;
  if (spaced.test(normalized)) {
    // Confirm the digit stream really is an 11-digit Egyptian mobile (rejects longer random digit runs).
    const digits = normalized.replace(/\D/g, '');
    for (let i = 0; i <= digits.length - 11; i++) {
      const w = digits.slice(i, i + 11);
      if (/^01[0125]\d{8}$/.test(w)) return true;
    }
    for (let i = 0; i <= digits.length - 12; i++) {
      const w = digits.slice(i, i + 12);
      if (/^201[0125]\d{8}$/.test(w)) return true;
    }
  }
  return false;
}

/* ── Numbers spelled out in Arabic words («صفر واحد صفر واحد اتنين …»). ── */
const NUMBER_WORDS: Record<string, string> = {
  'صفر': '0', 'واحد': '1', 'واحده': '1', 'اتنين': '2', 'اثنين': '2', 'تلاته': '3', 'ثلاثه': '3', 'اربعه': '4', 'أربعه': '4', 'خمسه': '5', 'سته': '6', 'سبعه': '7', 'تمانيه': '8', 'ثمانيه': '8', 'تسعه': '9',
};
function hasSpelledOutPhone(normalized: string): boolean {
  const tokens = normalized.split(/[^\p{L}]+/u);
  let stream = '';
  const streams: string[] = [];
  for (const t of tokens) {
    const d = NUMBER_WORDS[t];
    if (d !== undefined) stream += d;
    else if (stream) { streams.push(stream); stream = ''; }
  }
  if (stream) streams.push(stream);
  return streams.some((w) => /^(?:20)?01[0125]\d{8}$/.test(w) || w.replace(/^20/, '').length === 11 && /^01[0125]\d{8}$/.test(w.replace(/^20/, '')));
}

/* ── Email addresses. ── */
const EMAIL = /[\p{L}\p{N}._%+-]+@[\p{L}\p{N}.-]+\.[A-Za-z]{2,}/u;

/* ── Links: schemes, www., bare domains, shorteners and messenger deep links. ── */
const LINK = /(https?:\/\/|www\.|wa\.me|t\.me|bit\.ly|tinyurl|linktr\.ee|instagram\.com|fb\.com|facebook\.com|m\.me\/)|[\p{L}\p{N}-]+\.(com|net|org|io|me|xyz|store|shop|eg|sa|co|link|site|online)(\b|\/)/iu;

/* ── Off-platform keywords (Egyptian spellings + latin). ── */
const OFF_PLATFORM_WORDS = [
  'واتساب', 'واتس', 'وتساب', 'وتس', 'واتساپ', 'whatsapp', 'whats', 'wats',
  'تليجرام', 'تلجرام', 'تيليجرام', 'تيليقرام', 'telegram', 'تلي',
  'كلمني برا', 'كلمنا برا', 'اكلمني برا', 'بره المنصه', 'برا المنصه', 'بره اضمن', 'برا اضمن',
  'فيسبوك', 'فيس بوك', 'انستجرام', 'انستقرام', 'انستا', 'ماسنجر',
];
function hasOffPlatformWord(normalized: string): boolean {
  const compact = normalized.replace(/\s+/g, ' ');
  return OFF_PLATFORM_WORDS.some((w) => compact.includes(w));
}

/* ── Profanity (Egyptian Arabic) — held for review, like contact info. ── */
const PROFANITY = [
  'خول', 'شرموط', 'شرموطه', 'منيوك', 'متناك', 'عرص', 'خنزير', 'كسم', 'زبي', 'طيزي',
  'ابن المتناكه', 'ابن الوسخه', 'يا حيوان', 'يا بهيم', 'يا غبي', 'يا حمار', 'يا كلب',
  'نيك', 'بضين', 'قحبه', 'مخنث',
];
function hasProfanity(normalized: string): boolean {
  return PROFANITY.some((w) => normalized.includes(w));
}

/** Decide whether a question/answer text must be held for review. Pure and cheap — no I/O. */
export function qaFilter(rawText: string): QaFilterHit {
  const n = normalizeForFilter(rawText);
  if (hasEgyptianPhone(n) || hasSpelledOutPhone(n) || EMAIL.test(n) || LINK.test(n) || hasOffPlatformWord(n)) {
    return { held: true, reason: 'CONTACT_INFO' };
  }
  if (hasProfanity(n)) return { held: true, reason: 'PROFANITY' };
  return { held: false, reason: null };
}
