declare module 'bidi-js' {
  export interface EmbeddingLevels {
    levels: number[];
    paragraphs: { start: number; end: number; level: number }[];
  }
  export interface Bidi {
    getEmbeddingLevels(text: string, baseDirection?: 'ltr' | 'rtl' | 'auto'): EmbeddingLevels;
    getReorderedIndices(text: string, levels: EmbeddingLevels): number[];
    getReorderedString(text: string, levels: EmbeddingLevels): string;
    getReorderSegments(text: string, levels: EmbeddingLevels): [number, number][];
    getBidiCharTypeName(char: string): string;
  }
  export default function bidiFactory(): Bidi;
}
