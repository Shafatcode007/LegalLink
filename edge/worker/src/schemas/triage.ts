import { z } from 'zod';

export const CASE_TYPES = [
  'bail',
  'criminal',
  'family',
  'property',
  'labor',
  'women_child',
] as const;

export type CaseType = (typeof CASE_TYPES)[number];

export type Importance = 'high' | 'medium' | 'low';

export interface TemplateItem {
  item_name_bn: string;
  importance: Importance;
  reason_bn: string;
}

/**
 * Admin template set, mirroring `checklist_templates` in db/seed.sql
 * (item_name_bn, importance, purpose_bn → reason_bn, sort_order). `labor`
 * has no seeded rows yet: raised at the W3 contract freeze.
 */
export const TEMPLATES: Record<CaseType, readonly TemplateItem[]> = {
  bail: [
    { item_name_bn: 'এফআইআর কপি', importance: 'high', reason_bn: 'মামলার মূল দলিল' },
    { item_name_bn: 'গ্রেপ্তার মেমো', importance: 'high', reason_bn: 'গ্রেপ্তারের আইনি প্রমাণ' },
    { item_name_bn: 'গ্রেপ্তার ব্যক্তির এনআইডি', importance: 'medium', reason_bn: 'পরিচয় যাচাই' },
  ],
  criminal: [
    { item_name_bn: 'এফআইআর কপি', importance: 'high', reason_bn: 'অভিযোগের ভিত্তি' },
    { item_name_bn: 'সাক্ষীর তালিকা', importance: 'medium', reason_bn: 'সাক্ষ্য প্রস্তুতি' },
  ],
  family: [
    { item_name_bn: 'বিবাহের কাবিননামা', importance: 'high', reason_bn: 'মামলার ভিত্তি দলিল' },
    { item_name_bn: 'ভরণপোষণের হিসাব', importance: 'medium', reason_bn: 'দাবির পরিমাণ নির্ধারণ' },
  ],
  property: [
    { item_name_bn: 'দলিল/খতিয়ান', importance: 'high', reason_bn: 'মালিকানার প্রমাণ' },
    { item_name_bn: 'মৌজা ম্যাপ', importance: 'medium', reason_bn: 'সীমানা নির্ধারণ' },
  ],
  labor: [],
  women_child: [
    { item_name_bn: 'মেডিকেল রিপোর্ট', importance: 'high', reason_bn: 'প্রমাণ সংরক্ষণ' },
    { item_name_bn: 'নিরাপত্তা আবেদন খসড়া', importance: 'high', reason_bn: 'জরুরি সুরক্ষা' },
  ],
};

function templateNames(): Record<CaseType, readonly string[]> {
  const names = {} as Record<CaseType, readonly string[]>;
  for (const caseType of CASE_TYPES) names[caseType] = TEMPLATES[caseType].map((t) => t.item_name_bn);
  return names;
}

export const TEMPLATE_ITEMS = templateNames();

export const DISCLAIMER_TRIAGE = 'এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।';

export const BANNED_PHRASES = ['জামিন পাবেন', 'হেরে যাবেন', 'আপনার করা উচিত'] as const;

export function hasBannedPhrase(text: string): boolean {
  return BANNED_PHRASES.some((phrase) => text.includes(phrase));
}

export const MAX_ACTIONS = 5;
export const MAX_CHECKLIST_ITEMS = 15;

export const ChecklistItemSchema = z.object({
  template_id: z.string().uuid().nullable().default(null),
  item_name_bn: z.string().min(1),
  importance: z.enum(['high', 'medium', 'low']),
  reason_bn: z.string().min(1),
  ai_extra: z.boolean().optional(),
});

export type ChecklistItem = z.infer<typeof ChecklistItemSchema>;

export const TriageRequestSchema = z.object({
  case_type: z.enum(CASE_TYPES),
  answers: z.record(z.string(), z.unknown()).optional().default({}),
  /** Additive (W3): names to redact before any model call; never forwarded. */
  names: z.array(z.string().trim().min(1).max(100)).max(20).optional(),
});

export type TriageRequest = z.infer<typeof TriageRequestSchema>;

export const TriageResponseSchema = z.object({
  case_type: z.enum(CASE_TYPES),
  urgency: z.enum(['high', 'medium', 'low']),
  overview_bn: z.string().min(1),
  actions_bn: z.array(z.string().min(1)).max(MAX_ACTIONS),
  checklist: z.array(ChecklistItemSchema).max(MAX_CHECKLIST_ITEMS),
  questions_to_ask_lawyer_bn: z.array(z.string().min(1)),
  disclaimer_bn: z.string().min(1),
  model: z.string().min(1),
  prompt_version: z.string().min(1),
  cached: z.boolean(),
  /** Additive (W3): true whenever the template fallback answered. */
  fallback_used: z.boolean(),
  /** Additive (W3): present only when a banned phrase forced the fallback. */
  flagged: z.literal(true).optional(),
});

export type TriageResponseBody = z.infer<typeof TriageResponseSchema>;

export function filterChecklist(caseType: CaseType, items: ChecklistItem[]): ChecklistItem[] {
  const allowed = new Set<string>(TEMPLATE_ITEMS[caseType]);
  return items
    .filter((item) => allowed.has(item.item_name_bn) || item.ai_extra === true)
    .slice(0, MAX_CHECKLIST_ITEMS);
}
