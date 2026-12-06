import { CASE_TYPES, DISCLAIMER_TRIAGE, TEMPLATES, type CaseType } from '../../schemas/triage';
import type { TriageProvider } from './types';

function caseTypeOf(user: string): CaseType {
  try {
    const value = (JSON.parse(user) as { case_type?: unknown }).case_type;
    return CASE_TYPES.find((c) => c === value) ?? 'bail';
  } catch {
    return 'bail';
  }
}

/**
 * Deterministic W3 stand-in for the model (TRD §7.2 shape). It deliberately
 * returns one non-template item and one item with an invalid importance so
 * the Worker's guards are exercised on every call.
 */
export class MockTriageProvider implements TriageProvider {
  readonly model = 'mock';

  async complete(_system: string, user: string): Promise<string> {
    const caseType = caseTypeOf(user);
    const templates = TEMPLATES[caseType];
    return JSON.stringify({
      case_type: caseType,
      urgency: caseType === 'bail' ? 'high' : 'medium',
      overview_bn: 'আপনার পরিস্থিতির জন্য প্রয়োজনীয় কাগজপত্রের প্রস্তাবিত তালিকা নিচে দেওয়া হলো।',
      actions_bn: ['তালিকার কাগজপত্র সংগ্রহ করুন।', 'একজন যাচাইকৃত আইনজীবীর সাথে যোগাযোগ করুন।'],
      checklist: [
        ...templates.map((t) => ({ template_id: null, ...t })),
        { template_id: null, item_name_bn: 'অনুমোদনহীন দলিল', importance: 'high', reason_bn: 'টেমপ্লেটে নেই' },
        {
          template_id: null,
          item_name_bn: templates[0]?.item_name_bn ?? 'এফআইআর কপি',
          importance: 'critical',
          reason_bn: 'অবৈধ গুরুত্ব',
        },
      ],
      questions_to_ask_lawyer_bn: ['পরবর্তী শুনানির তারিখ কবে?'],
      disclaimer_bn: DISCLAIMER_TRIAGE,
    });
  }
}
