import { describe, expect, it } from 'vitest';
import { AiService } from '../src/services/ai_service';
import { DISCLAIMER_TRIAGE, TEMPLATES, TriageResponseSchema, type CaseType } from '../src/schemas/triage';
import type { TriageProvider } from '../src/services/providers/types';

function scripted(outputs: string[]) {
  const calls: string[] = [];
  const provider: TriageProvider & { calls: string[] } = {
    model: 'scripted',
    calls,
    async complete(_system: string, user: string) {
      calls.push(user);
      return outputs[Math.min(calls.length - 1, outputs.length - 1)];
    },
  };
  return { provider, calls };
}

const validOutput = (caseType: CaseType): string =>
  JSON.stringify({
    case_type: caseType,
    urgency: 'high',
    overview_bn: 'পর্যালোচনা সম্পন্ন।',
    actions_bn: ['কাগজপত্র সংগ্রহ করুন'],
    checklist: TEMPLATES[caseType]
      .slice(0, 1)
      .map((t) => ({ template_id: null, item_name_bn: t.item_name_bn, importance: t.importance, reason_bn: t.reason_bn })),
    questions_to_ask_lawyer_bn: ['পরবর্তী শুনানি কবে?'],
    disclaimer_bn: DISCLAIMER_TRIAGE,
  });

describe('TRD §7.2 — the approved template set is delivered to the model', () => {
  it('triage user payload contains every approved template item for the case type', async () => {
    const { provider, calls } = scripted([validOutput('bail')]);
    const service = new AiService({}, { triageProvider: provider });
    const result = await service.triage({ case_type: 'bail', answers: { arrested: true } });
    expect(result.fallback_used).toBe(false);
    const payload = JSON.parse(calls[0]) as Record<string, any>;
    expect(payload.case_type).toBe('bail');
    expect(payload.answers).toEqual({ arrested: true });
    expect(Array.isArray(payload.checklist_template)).toBe(true);
    const names = payload.checklist_template.map((i: { item_name_bn: string }) => i.item_name_bn);
    for (const t of TEMPLATES.bail) expect(names).toContain(t.item_name_bn);
    expect(payload.checklist_template[0]).toHaveProperty('importance');
    expect(payload.checklist_template[0]).toHaveProperty('reason_bn');
  });

  it('answers stay PII-redacted while the template set rides along', async () => {
    const { provider, calls } = scripted([validOutput('criminal')]);
    const service = new AiService({}, { triageProvider: provider });
    await service.triage({
      case_type: 'criminal',
      answers: { story: 'রহিম গ্রেপ্তার, ফোন 01712345678, নিড 1234567890123' },
      names: ['রহিম'],
    });
    const sent = calls[0];
    expect(sent).not.toContain('01712345678');
    expect(sent).not.toContain('1234567890123');
    expect(sent).not.toContain('রহিম');
    expect(sent).toContain('[PHONE]');
    expect(sent).toContain('[NID]');
    expect(sent).toContain('[NAME_1]');
    const payload = JSON.parse(sent) as Record<string, any>;
    expect(payload.checklist_template).toHaveLength(TEMPLATES.criminal.length);
  });

  it('labor (populated template, DEF-002 fix) delivers the full approved set within schema', async () => {
    expect(TEMPLATES.labor.length).toBeGreaterThanOrEqual(2);
    const { provider, calls } = scripted([validOutput('labor')]);
    const service = new AiService({}, { triageProvider: provider });
    const result = await service.triage({ case_type: 'labor', answers: {} });
    expect(() => TriageResponseSchema.parse(result)).not.toThrow();
    const payload = JSON.parse(calls[0]) as Record<string, any>;
    expect(payload.checklist_template).toHaveLength(TEMPLATES.labor.length);
    expect(result.checklist.length).toBeGreaterThan(0);
  });

  it('mock provider path is unaffected', async () => {
    const service = new AiService({});
    const result = await service.triage({ case_type: 'bail', answers: {} });
    expect(() => TriageResponseSchema.parse(result)).not.toThrow();
    expect(result.model).toBe('mock');
  });
});