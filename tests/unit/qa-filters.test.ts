import { describe, expect, it } from 'vitest';

import { QA_HELD_MESSAGE, normalizeForFilter, qaFilter } from '../../src/server/modules/qa/filters';

/**
 * PKG-QA-SELLERSTATS-01 (owner spec, «أهم قاعدة»): anything that moves the deal off EDMN —
 * phone numbers, emails, links, whatsapp/telegram words — is HELD, never published.
 */
describe('qaFilter contact-info holds', () => {
  const held = [
    ['plain Egyptian mobile', 'ممكن تكلمني 01012345678'],
    ['Vodafone prefix', '01001234567'],
    ['Orange prefix', '01221234567'],
    ['Etisalat prefix', '01112345678'],
    ['WE prefix', '01512345678'],
    ['international format', '+20 101 234 5678'],
    ['0020 format', '00201012345678'],
    ['spaced digits', '0101 234 5678'],
    ['dashed digits', '010-1234-5678'],
    ['arabic-indic digits', 'كلمني ٠١٠١٢٣٤٥٦٧٨'],
    ['spelled out', 'صفر واحد صفر واحد اتنين تلاته اربعه خمسه سته سبعه تمانيه'],
    ['email', 'ابعتلي على mahmoud@gmail.com'],
    ['https link', 'شوف https://example.com/x'],
    ['www link', 'www.example.com'],
    ['bare domain', 'متجري store.eg'],
    ['wa.me', 'wa.me/201012345678'],
    ['telegram link', 't.me/myshop'],
    ['facebook', 'fb.com/myshop'],
    ['whatsapp word', 'ابعتلي واتساب'],
    ['whatsapp variant', 'عندك واتس؟'],
    ['whatsapp tatweel', 'واتــــساب'],
    ['telegram word', 'على التليجرام'],
    ['off-platform phrase', 'كلمني برا المنصة'],
    ['instagram word', 'على انستا'],
    ['profanity', 'يا حمار انت'],
  ] as const;
  for (const [name, text] of held) {
    it(`holds: ${name}`, () => expect(qaFilter(text).held).toBe(true));
  }

  it('returns the held message with the rule', () => {
    expect(QA_HELD_MESSAGE).toContain('مينفعش');
  });

  it('marks profanity as PROFANITY, contact info as CONTACT_INFO', () => {
    expect(qaFilter('كلمني 01012345678').reason).toBe('CONTACT_INFO');
    expect(qaFilter('يا غبي انت').reason).toBe('PROFANITY');
  });
});

describe('qaFilter clean passes', () => {
  const clean = [
    ['normal question', 'المقاس بيطلع مظبوط؟'],
    ['price with digits', 'ينفع خصم لو خدت بـ 500 جنيه؟'],
    ['size number', 'موجود مقاس 42؟'],
    ['short digit run', 'فضل منه 3 قطع بس؟'],
    ['year mention', 'موديل 2024 ولا 2025؟'],
    ['mixed arabic', 'الخامة قطن ١٠٠٪؟'],
  ] as const;
  for (const [name, text] of clean) {
    it(`passes: ${name}`, () => expect(qaFilter(text)).toEqual({ held: false, reason: null }));
  }
});

describe('normalizeForFilter', () => {
  it('folds arabic-indic digits, hamza and ta marbuta', () => {
    expect(normalizeForFilter('٠١٢')).toBe('012');
    expect(normalizeForFilter('أإآ')).toBe('ااا');
    expect(normalizeForFilter('مدرسة')).toBe('مدرسه');
    expect(normalizeForFilter('كبـر')).toBe('كبر');
  });
});
