import { describe, expect, it, vi } from 'vitest';

vi.mock('server-only', () => ({}));
import { qaFaqJsonLd } from '@/app/_components/qa';
import type { PublicQuestion } from '@/server/modules/qa/service';

const q = (id: string, text: string, answer: string | null): PublicQuestion => ({
  id,
  questionText: text,
  askerFirstName: 'محمود',
  helpfulCount: 0,
  createdAt: '2026-11-30T10:00:00Z',
  answers: answer ? [{ id: 'a1', answerText: answer, answererType: 'SELLER', answererFirstName: 'متجر', helpfulCount: 0, createdAt: '2026-11-30T12:00:00Z' }] : [],
});

/** PKG-QA-SELLERSTATS-01 (owner spec): FAQPage JSON-LD on the product page from answered Q&A only. */
describe('qaFaqJsonLd', () => {
  it('is null with no answered questions', () => {
    expect(qaFaqJsonLd([q('1', 'سؤال من غير رد؟', null)])).toBeNull();
    expect(qaFaqJsonLd([])).toBeNull();
  });

  it('emits FAQPage with only answered questions, capped at 10', () => {
    const many = Array.from({ length: 12 }, (_, i) => q(`q${i}`, `سؤال رقم ${i}؟`, `رد رقم ${i}`));
    const ld = qaFaqJsonLd(many)!;
    expect(ld['@type']).toBe('FAQPage');
    expect(ld.mainEntity).toHaveLength(10);
    expect(ld.mainEntity[0]).toEqual({ '@type': 'Question', name: 'سؤال رقم 0؟', acceptedAnswer: { '@type': 'Answer', text: 'رد رقم 0' } });
  });

  it('skips unanswered questions in the mix', () => {
    const ld = qaFaqJsonLd([q('1', 'مردود عليه؟', 'أيوه'), q('2', 'لسه؟', null)])!;
    expect(ld.mainEntity).toHaveLength(1);
    expect(ld.mainEntity[0]!.name).toBe('مردود عليه؟');
  });
});
