import { describe, expect, it } from 'vitest';
import { redactPii } from '../src/middleware/pii_redactor';

describe('DEF-004 — PII redaction boundary cases (redactPii)', () => {
  it('keeps short digit runs (< 10 digits) and ISO dates untouched', () => {
    const text = 'কোড 123456789 এবং শুনানি 2026-12-24 তারিখে';
    expect(redactPii(text).redacted).toBe(text);
  });

  it.each([10, 13, 17, 18, 22])('redacts %i-digit numeric runs as [NID]', (len) => {
    const digits = '1'.repeat(len);
    const { redacted } = redactPii(`নম্বর ${digits} শেষ`);
    expect(redacted).toContain('[NID]');
    expect(redacted).not.toContain(digits);
  });

  it('redacts BD phone shapes as [PHONE] (phone pass runs before NID pass)', () => {
    for (const phone of ['01712345678', '+8801812345678', '8801712345678']) {
      const { redacted } = redactPii(`ফোন ${phone} যোগাযোগ করুন`);
      expect(redacted).toContain('[PHONE]');
      expect(redacted).not.toContain(phone.replace('+', ''));
    }
  });

  it('leaves UUID tails untouched (hyphen guard class)', () => {
    const uuid = 'আইডি 11111111-1111-1111-1111-111111111111 সংরক্ষিত';
    expect(redactPii(uuid).redacted).toBe(uuid);
  });

  it('redacts hyphen-labelled NID runs (NID-1234567890123) while full UUIDs stay intact', () => {
    const text = 'সনদ NID-1234567890123 এবং UUID 11111111-1111-1111-1111-111111111111 যাচাই করা হলো';
    const { redacted } = redactPii(text);
    expect(redacted).toContain('NID-[NID]');
    expect(redacted).not.toContain('1234567890123');
    expect(redacted).toContain('11111111-1111-1111-1111-111111111111');
  });

  it('catches a bare 18-digit run adjacent to Bangla text — the DEF-004 fix', () => {
    expect(redactPii('হিসাব 123456789012345678 বকেয়া').redacted).toBe('হিসাব [NID] বকেয়া');
  });

  it('applies phone → NID → names order and rehydrates every token back to the original', () => {
    const text = 'রহিম ফোন 01712345678, নিড 123456789012345678, সাক্ষী করিম';
    const { redacted, restore } = redactPii(text, ['রহিম', 'করিম']);
    expect(redacted).toContain('[PHONE]');
    expect(redacted).toContain('[NID]');
    expect(redacted).toContain('[NAME_1]');
    expect(redacted).toContain('[NAME_2]');
    expect(redacted).not.toContain('01712345678');
    expect(redacted).not.toContain('123456789012345678');
    expect(restore(redacted)).toBe(text);
  });

  it('rehydrates repeated matches per bucket in occurrence order', () => {
    const text = 'এক 1111111111 দুই 2222222222 আবার 1111111111';
    const { redacted, restore } = redactPii(text);
    expect(redacted).toBe('এক [NID] দুই [NID] আবার [NID]');
    expect(restore(redacted)).toBe(text);
  });
});