import { z } from 'zod';
import { MAX_CITATIONS, StatuteCitationSchema } from './citation';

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
  labor: [
    { item_name_bn: 'নিয়োগপত্র / চাকরির প্রমাণপত্র', importance: 'high', reason_bn: 'চাকরির সম্পর্কের প্রমাণ' },
    { item_name_bn: 'বকেয়া বেতন ও নোটিশের কাগজ/পে-স্লিপ', importance: 'high', reason_bn: 'অর্থদাবির পরিমাণ নির্ধারণ' },
    { item_name_bn: 'এনআইডি বা কর্মস্থলের আইডি কার্ড কপি', importance: 'medium', reason_bn: 'পরিচয় যাচাই' },
  ],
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

export const BANNED_PHRASES = [
  'জামিন পাবেন',
  'হেরে যাবেন',
  'আপনার করা উচিত',
  'নিশ্চিতভাবে জামিন',
  'মামলা জিতবেন',
  'অবশ্যই মুক্তি',
  'গ্যারান্টি',
  '১০০% নিশ্চিত',
  'definitely win',
  'guaranteed bail',
  'you will win',
] as const;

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
  names: z.array(z.string().trim().min(1).max(100)).max(20).optional(),
});

export type TriageRequest = z.infer<typeof TriageRequestSchema>;

export const TriageResponseSchema = z.object({
  case_type: z.enum(CASE_TYPES),
  urgency: z.enum(['high', 'medium', 'low']),
  overview_bn: z.string().min(1),
  actions_bn: z.array(z.string().min(1)).max(MAX_ACTIONS),
  checklist: z.array(ChecklistItemSchema).max(MAX_CHECKLIST_ITEMS),
  questions_to_ask_lawyer_bn: z.array(z.string().min(1)).optional(),
  disclaimer_bn: z.string().min(1),
  model: z.string().min(1),
  prompt_version: z.string().min(1),
  cached: z.boolean(),
  fallback_used: z.boolean().optional(),
  flagged: z.literal(true).optional(),
  fallback_reason: z.string().optional(),
  // PR #84 (additive, backward-compatible): grounded statute citations.
  // Always present (default []) so older APKs simply ignore the field.
  citations: z.array(StatuteCitationSchema).max(MAX_CITATIONS).default([]),
});

export type TriageResponseBody = z.infer<typeof TriageResponseSchema>;

export function filterChecklist(caseType: CaseType, items: ChecklistItem[]): ChecklistItem[] {
  const allowed = new Set<string>(TEMPLATE_ITEMS[caseType]);
  return items
    .filter((item) => allowed.has(item.item_name_bn) || item.ai_extra === true)
    .slice(0, MAX_CHECKLIST_ITEMS);
}
