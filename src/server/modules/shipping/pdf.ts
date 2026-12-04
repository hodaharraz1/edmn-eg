import path from 'node:path';
import bidiFactory from 'bidi-js';
import PDFDocument from 'pdfkit';

/**
 * PKG-SHIPPING-01 — Arabic RTL PDF renderer (order receipts + carrier waybills).
 *
 * The pipeline is load-bearing and was verified visually (PoC renders in the package
 * meta Tests section):
 *  - pdfkit + fontkit applies OpenType shaping (init/medi/fina/liga/mark) when text
 *    features are passed, and REVERSES any run it detects as RTL.
 *  - It detects ONE direction per string and reverses the whole string, so a mixed
 *    line ("الإجمالي: 1,307.79 ج.م") would mirror the digits. We therefore split the
 *    LOGICAL string into visual-order runs ourselves (bidi-js UBA) and hand pdfkit
 *    each run separately: RTL runs in logical order (fontkit re-reverses correctly),
 *    LTR runs as they appear.
 *  - No presentation-form reshaping: the Cairo build (repo and upstream) lacks the
 *    isolated forms (FE8D/FE93/FE87...), which renders as tofu. GSUB does the shaping.
 *  - Fonts: the Cairo TTFs already in the repo (packages/edmn_design/fonts), embedded
 *    and subsetted by pdfkit.
 */

const bidi = bidiFactory();

export const AR_FEATURES = ['isol', 'init', 'medi', 'fina', 'rlig', 'liga', 'calt', 'mark', 'mkmk', 'kern'] as const;

const FONT_DIR = path.resolve(process.cwd(), 'packages/edmn_design/fonts');
const FONTS = { regular: path.join(FONT_DIR, 'Cairo-Regular.ttf'), bold: path.join(FONT_DIR, 'Cairo-Bold.ttf') } as const;

interface VisualRun {
  text: string;
  rtl: boolean;
}

/** Split logical text into visual-order runs; each run is returned in the order pdfkit expects. */
export function visualRuns(s: string): VisualRun[] {
  const levels = bidi.getEmbeddingLevels(s, 'rtl');
  const idx = bidi.getReorderedIndices(s, levels);
  const runs: VisualRun[] = [];
  for (let v = 0; v < idx.length; v++) {
    const li = idx[v];
    const ch = s[li];
    if (ch === undefined) continue;
    const rtl = (levels.levels[li] ?? 0) % 2 === 1;
    const last = runs[runs.length - 1];
    if (last && last.rtl === rtl) {
      last.text = rtl ? ch + last.text : last.text + ch;
    } else {
      runs.push({ text: ch, rtl });
    }
  }
  return runs;
}

type Doc = InstanceType<typeof PDFDocument>;

/** Draw one right-aligned RTL line; returns nothing (advance doc.y yourself). */
export function drawRTL(doc: Doc, s: string, rightX: number, y: number): void {
  const runs = visualRuns(s);
  const widths = runs.map((r) => doc.widthOfString(r.text, { features: [...AR_FEATURES] }));
  let x = rightX - widths.reduce((a, b) => a + b, 0);
  for (let i = 0; i < runs.length; i++) {
    doc.text(runs[i].text, x, y, { lineBreak: false, features: [...AR_FEATURES] });
    x += widths[i];
  }
}

/** Width of a logical RTL line as it will be drawn by drawRTL. */
export function rtlWidth(doc: Doc, s: string): number {
  return visualRuns(s).reduce((a, r) => a + doc.widthOfString(r.text, { features: [...AR_FEATURES] }), 0);
}

export function registerArabicFonts(doc: Doc): { regular: string; bold: string } {
  doc.registerFont('ar', FONTS.regular);
  doc.registerFont('ar-bold', FONTS.bold);
  return { regular: 'ar', bold: 'ar-bold' };
}

/** Collect a finished PDFDocument into a Buffer. */
export function renderPdf(build: (doc: Doc) => void): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ size: 'A4', margin: 40, bufferPages: true });
    const chunks: Buffer[] = [];
    doc.on('data', (c: Buffer) => chunks.push(c));
    doc.on('error', reject);
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    build(doc);
    doc.end();
  });
}

export const PAGE = { width: 595.28, margin: 40, right: 595.28 - 40 } as const;
