import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { generate } from '../../scripts/generate-web-tokens';

/** PKG-WEB-APPLOOK-01: the generated web tokens track the app's design tokens (drift fails CI). */
describe('generate-web-tokens — web tracks packages/edmn_design', () => {
  const dart = readFileSync('packages/edmn_design/lib/src/tokens.dart', 'utf8');
  const out = generate();

  it('the committed file is exactly what the generator emits (run scripts/generate-web-tokens.ts)', () => {
    expect(readFileSync('src/ui/generated/edmn-tokens.css', 'utf8')).toBe(out);
  });

  it('every Color token anchors to the app value', () => {
    const anchors: [string, string][] = [
      ['--color-brand-600', 'primary'],
      ['--color-brand-700', 'primaryDark'],
      ['--color-brand-800', 'primaryDeep'],
      ['--color-brand-500', 'sunburstCore'],
      ['--color-brand-100', 'infoLight'],
      ['--color-brand-950', 'onAccent'],
      ['--color-lime', 'accent'],
      ['--color-on-lime', 'onAccent'],
      ['--color-ink', 'textPrimary'],
      ['--color-muted', 'textSecondary'],
      ['--color-line', 'border'],
      ['--color-page', 'background'],
      ['--color-soft', 'subtle'],
      ['--color-success', 'success'],
      ['--color-warning', 'warning'],
      ['--color-error', 'error'],
    ];
    for (const [cssVar, dartName] of anchors) {
      const hex = dart.match(new RegExp(`static const ${dartName} =\\s*Color\\(\\s*0xFF([0-9A-Fa-f]{6})`))![1].toLowerCase();
      expect(out, cssVar).toContain(`${cssVar}: #${hex}`);
    }
  });

  it('radii, spacing and sizes come from the app classes', () => {
    expect(out).toContain('--radius-card: 1rem'); // EdmnRadii.card = 16
    expect(out).toContain('--radius-button: 62.4375rem'); // EdmnRadii.button = 999 (pill)
    expect(out).toContain('--height-bottom-nav: 4.25rem'); // EdmnSizes.bottomNavHeight = 68
    expect(out).toContain('--min-touch: 3rem'); // EdmnSizes.minTouch = 48
  });

  it('the font follows EdmnType.fontFamily', () => {
    const font = dart.match(/static const fontFamily = '([^']+)'/)![1];
    expect(out).toContain(`--font-sans: '${font}'`);
  });

  it('globals.css imports the generated file instead of declaring tokens by hand', () => {
    const globals = readFileSync('src/app/globals.css', 'utf8');
    expect(globals).toContain("@import '../ui/generated/edmn-tokens.css';");
    expect(globals).not.toMatch(/@theme \{[\s\S]*--color-brand-600/);
  });
});
