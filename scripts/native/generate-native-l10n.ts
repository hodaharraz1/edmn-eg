/**
 * Generates the native string resources from the single source of truth:
 * packages/edmn_design/lib/l10n/app_ar.arb and app_en.arb.
 *
 *   npx tsx scripts/native/generate-native-l10n.ts [--check]
 *
 * Writes (build inputs, not committed — see docs/mobile/NATIVE_MIGRATION.md §4):
 *   native/android/app/customer/src/main/res/values/strings.xml        (Arabic, default)
 *   native/android/app/customer/src/main/res/values-en/strings.xml     (English)
 *   native/android/core/strings/src/main/res/values{,-en}/strings.xml  (the same set, for feature modules)
 *   native/ios/Apps/AzmnCustomer/Resources/Localizable.xcstrings
 *
 * --check writes nothing. It asserts what the native side depends on:
 *   - both ARB files carry exactly the same key set,
 *   - every key maps to a unique, valid Android resource name,
 *   - every placeholder in a key exists in both languages with the same type,
 *   - every value converts (ICU plural included) without loss.
 *
 * Scope: simple placeholders and ICU plural. ICU `select` is not used by the app today; if one appears the script
 * fails loudly instead of emitting a string that renders wrong.
 */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';

const ROOT = resolve(dirname(new URL(import.meta.url).pathname), '../..');
const AR = resolve(ROOT, 'packages/edmn_design/lib/l10n/app_ar.arb');
const EN = resolve(ROOT, 'packages/edmn_design/lib/l10n/app_en.arb');
const ANDROID_RES = resolve(ROOT, 'native/android/app/customer/src/main/res');
// The same resources for feature modules. A library module cannot read the app's R, and the house rule forbids literals
// in a patch, so the classifieds, messaging and notifications modules depend on :core:strings and read R.string there.
const ANDROID_STRINGS_RES = resolve(ROOT, 'native/android/core/strings/src/main/res');
const IOS_CATALOG = resolve(ROOT, 'native/ios/Apps/AzmnCustomer/Resources/Localizable.xcstrings');
const check = process.argv.includes('--check');

type Arb = Record<string, string | Record<string, unknown>>;

const read = (p: string): Arb => JSON.parse(readFileSync(p, 'utf8')) as Arb;
const ar = read(AR);
const en = read(EN);

const keys = Object.keys(ar).filter((k) => !k.startsWith('@')).sort();
const enKeys = Object.keys(en).filter((k) => !k.startsWith('@')).sort();

const fail = (msg: string): never => {
  console.error('FAIL ' + msg);
  process.exit(1);
};

if (keys.length !== enKeys.length || keys.some((k, i) => k !== enKeys[i])) {
  const missingInEn = keys.filter((k) => !enKeys.includes(k));
  const missingInAr = enKeys.filter((k) => !keys.includes(k));
  fail(`ARB key sets differ: ar=${keys.length} en=${enKeys.length} missing_in_en=${missingInEn.slice(0, 5)} missing_in_ar=${missingInAr.slice(0, 5)}`);
}

/** camelCase → snake_case, and uppercase runs split: adminSafetyReasonPROHIBITED_ITEM → admin_safety_reason_prohibited_item */
const resourceName = (key: string) =>
  key
    .replace(/([a-z0-9])([A-Z])/g, '$1_$2')
    .replace(/([A-Z]+)([A-Z][a-z])/g, '$1_$2')
    .toLowerCase();

const seen = new Map<string, string>();
for (const key of keys) {
  const name = resourceName(key);
  if (!/^[a-z][a-z0-9_]*$/.test(name)) fail(`key ${key} → ${name} is not a valid Android resource name`);
  const other = seen.get(name);
  if (other) fail(`keys ${other} and ${key} both map to resource ${name}`);
  seen.set(name, key);
}

interface Placeholder {
  name: string;
  type: 'int' | 'double' | 'String';
}

const inferred = new Set<string>();

const placeholdersOf = (key: string, lang: 'ar' | 'en'): Placeholder[] => {
  const meta = (ar['@' + key] ?? {}) as { placeholders?: Record<string, { type?: string }> };
  const declared = Object.entries(meta.placeholders ?? {}).map(([name, v]) => ({
    name,
    type: (v.type === 'int' ? 'int' : v.type === 'double' ? 'double' : 'String') as Placeholder['type'],
  }));
  const text = String((lang === 'ar' ? ar : en)[key] ?? '');
  const used = new Set<string>();
  // Only `{name}` and `{name, plural|select,` are placeholders. `{No other devices}` (a plural case body) is text.
  for (const m of text.matchAll(/\{\s*(\w+)\s*[,}]/g)) used.add(m[1]);
  const declaredNames = new Set(declared.map((d) => d.name));
  // 11 keys in app_ar.arb use {count} with no `placeholders` metadata; gen_l10n types those as Object, and every call
  // site passes a string. They are inferred as string arguments here and counted in the output, never silently dropped.
  for (const u of used) {
    if (!declaredNames.has(u)) {
      declared.push({ name: u, type: 'String' });
      declaredNames.add(u);
      inferred.add(`${key}.${u}`);
    }
  }
  return declared.filter((d) => used.has(d.name));
};

/** ICU plural: {count, plural, =0{...} =1{...} few{...} other{...}} → { count, cases: {zero,one,two,few,many,other} } */
function parsePlural(key: string, text: string): { arg: string; cases: Record<string, string> } | null {
  const start = text.indexOf(', plural,');
  if (start < 0) {
    if (text.includes(', select,')) fail(`key ${key} uses ICU select, which this generator does not implement`);
    return null;
  }
  const arg = text.slice(0, start).replace(/^\{\s*/, '').trim();
  let i = start + ', plural,'.length;
  const cases: Record<string, string> = {};
  const numToCat: Record<string, string> = { '=0': 'zero', '=1': 'one', '=2': 'two' };
  while (i < text.length) {
    while (i < text.length && /[\s}]/.test(text[i])) {
      if (text[i] === '}' && i === text.length - 1) break;
      i++;
    }
    const m = /^\s*(=?\w+)\s*\{/.exec(text.slice(i));
    if (!m) break;
    const label = m[1];
    i += m[0].length;
    let depth = 1;
    const from = i;
    while (i < text.length && depth > 0) {
      if (text[i] === '{') depth++;
      else if (text[i] === '}') depth--;
      if (depth === 0) break;
      i++;
    }
    const body = text.slice(from, i);
    i++; // closing }
    const cat = numToCat[label] ?? label;
    if (!['zero', 'one', 'two', 'few', 'many', 'other'].includes(cat)) fail(`key ${key} has unsupported plural category ${label}`);
    cases[cat] = body;
  }
  if (!cases.other) fail(`key ${key} has a plural with no other case`);
  return { arg, cases };
}

const xmlEscape = (s: string) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, "\\'");

/**
 * A string that is formatted (it has placeholders, or is a plural) reads a literal % as the start of a conversion:
 * «خصم {percent}%» became `خصم %1$d%`, and Android's formatter threw UnknownFormatConversionException on the bare % at
 * the end, so the home screen crashed on the first discounted product (the Android purchase tour, run 52273230038).
 * Such a % is written %%. A string with no placeholders is never formatted and keeps its % as typed.
 */
const escapePercent = (text: string, formatted: boolean) => (formatted ? text.replace(/%/g, '%%') : text);

/** {name} → %n$s / %n$d, in the order the placeholders are declared. */
function androidFormat(text: string, phs: Placeholder[], formatted = phs.length > 0): string {
  return escapePercent(text, formatted).replace(/\{\s*(\w+)\s*\}/g, (_m, name: string) => {
    const idx = phs.findIndex((p) => p.name === name);
    if (idx < 0) fail(`placeholder {${name}} is used but not declared`);
    const p = phs[idx];
    return `%${idx + 1}$${p.type === 'int' ? 'd' : p.type === 'double' ? 'f' : 's'}`;
  });
}

function iosFormat(text: string, phs: Placeholder[], formatted = phs.length > 0): string {
  return escapePercent(text, formatted).replace(/\{\s*(\w+)\s*\}/g, (_m, name: string) => {
    const idx = phs.findIndex((p) => p.name === name);
    if (idx < 0) fail(`placeholder {${name}} is used but not declared`);
    const p = phs[idx];
    return `%${idx + 1}$${p.type === 'int' ? 'lld' : p.type === 'double' ? 'f' : '@'}`;
  });
}

interface Entry {
  key: string;
  name: string;
  ar: string;
  en: string;
  pluralAr?: { arg: string; cases: Record<string, string> };
  pluralEn?: { arg: string; cases: Record<string, string> };
  placeholders: Placeholder[];
}

const entriesOut: Entry[] = [];
for (const key of keys) {
  const arText = String(ar[key]);
  const enText = String(en[key]);
  const phs = placeholdersOf(key, 'ar');
  const phsEn = placeholdersOf(key, 'en');
  if (phs.map((p) => p.name + ':' + p.type).join(',') !== phsEn.map((p) => p.name + ':' + p.type).join(',')) {
    fail(`key ${key}: placeholders differ between ar (${phs.map((p) => p.name).join(',')}) and en (${phsEn.map((p) => p.name).join(',')})`);
  }
  const pluralAr = parsePlural(key, arText) ?? undefined;
  const pluralEn = parsePlural(key, enText) ?? undefined;
  if (!!pluralAr !== !!pluralEn) fail(`key ${key} is a plural in one language only`);
  entriesOut.push({ key, name: resourceName(key), ar: arText, en: enText, pluralAr, pluralEn, placeholders: phs });
}

function androidXml(entries: Entry[], lang: 'ar' | 'en'): string {
  const head = '<?xml version="1.0" encoding="utf-8"?>\n' +
    `<!-- Generated by scripts/native/generate-native-l10n.ts from ${lang === 'ar' ? 'app_ar' : 'app_en'}.arb. Do not edit. -->\n` +
    '<resources>\n';
  const body: string[] = [];
  for (const e of entries) {
    const plural = lang === 'ar' ? e.pluralAr : e.pluralEn;
    if (plural) {
      body.push(`  <plurals name="${e.name}">`);
      for (const [cat, text] of Object.entries(plural.cases)) {
        body.push(`    <item quantity="${cat}">${xmlEscape(androidFormat(text, e.placeholders, true))}</item>`);
      }
      body.push('  </plurals>');
    } else {
      const text = androidFormat(lang === 'ar' ? e.ar : e.en, e.placeholders);
      const attrs = e.placeholders.length ? '' : ' formatted="false"';
      body.push(`  <string name="${e.name}"${attrs}>${xmlEscape(text)}</string>`);
    }
  }
  return head + body.join('\n') + '\n</resources>\n';
}

function xcstrings(): string {
  const strings: Record<string, unknown> = {};
  for (const e of entriesOut) {
    const loc: Record<string, unknown> = {};
    for (const [lang, text, plural] of [['ar', e.ar, e.pluralAr], ['en', e.en, e.pluralEn]] as Array<['ar' | 'en', string, Entry['pluralAr']]>) {
      if (plural) {
        const variations: Record<string, unknown> = {};
        for (const [cat, body] of Object.entries(plural.cases)) {
          variations[cat] = { stringUnit: { state: 'translated', value: iosFormat(body, e.placeholders, true) } };
        }
        loc[lang] = { variations: { plural: variations } };
      } else {
        loc[lang] = { stringUnit: { state: 'translated', value: iosFormat(text, e.placeholders) } };
      }
    }
    strings[e.key] = { extractionState: 'manual', localizations: loc };
  }
  return JSON.stringify({ sourceLanguage: 'ar', strings, version: '1.0' }, null, 2) + '\n';
}

const androidAr = androidXml(entriesOut, 'ar');
const androidEn = androidXml(entriesOut, 'en');
const ios = xcstrings();

const pluralCount = entriesOut.filter((e) => e.pluralAr).length;
const placeholderCount = entriesOut.filter((e) => e.placeholders.length).length;
if (inferred.size) console.log(`inferred ${inferred.size} undeclared placeholders as string args: ${[...inferred].join(', ')}`);
console.log(
  `ARB → ${entriesOut.length} keys (${placeholderCount} with placeholders, ${pluralCount} plural), ` +
    `android ar ${androidAr.length} B, android en ${androidEn.length} B, ios ${ios.length} B`,
);

if (check) {
  // The generated files are build inputs and are not committed, so --check validates the sources and the generator's
  // invariants instead of diffing bytes. A key that cannot convert already failed above.
  for (const [label, body] of [['android-ar', androidAr], ['android-en', androidEn], ['ios', ios]] as Array<[string, string]>) {
    if (body.length < 1000) fail(`${label} output is suspiciously small (${body.length} B)`);
  }
  console.log('l10n sources are consistent and fully convertible');
} else {
  const androidOut: Array<[string, string]> = [];
  for (const res of [ANDROID_RES, ANDROID_STRINGS_RES]) {
    androidOut.push([resolve(res, 'values/strings.xml'), androidAr], [resolve(res, 'values-en/strings.xml'), androidEn]);
  }
  for (const [path, body] of [...androidOut, [IOS_CATALOG, ios]] as Array<[string, string]>) {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, body);
    console.log('wrote', path, body.length, 'bytes');
  }
}
