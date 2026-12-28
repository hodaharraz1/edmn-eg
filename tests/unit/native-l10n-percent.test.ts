import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

// A formatted Android string (one with %n$… arguments) reads every % as a conversion. «خصم %1$d%» crashed the home
// screen with UnknownFormatConversionException on the first discounted product (Android purchase tour). The generator
// now writes a literal % as %%; this checks every formatted string it produces.
describe('native l10n: literal percent signs in formatted strings', () => {
  execFileSync('node', ['--experimental-strip-types', 'scripts/native/generate-native-l10n.ts'], { stdio: 'pipe' });

  for (const lang of ['values', 'values-en']) {
    it(`${lang}: no bare % in a formatted string`, () => {
      const xml = readFileSync(`native/android/app/customer/src/main/res/${lang}/strings.xml`, 'utf8');
      const formatted = [...xml.matchAll(/<string name="([^"]+)">([^<]*)<\/string>/g)];
      expect(formatted.length).toBeGreaterThan(50);
      const bad = formatted
        .filter(([, , text]) => /%(?!\d+\$[dsf]|%)/.test(text.replace(/%%/g, '')))
        .map(([, name]) => name);
      expect(bad).toEqual([]);
      expect(xml).toMatch(/name="discount_percent_label">[^<]*%1\$d[^<]*%%/);
    });
  }
});
