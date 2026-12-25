import { z } from 'zod';

/** Canonical official-source URL shape enforced on every catalog row
 *  (migration 20261226000001 CHECK mirror — client-side defence in depth). */
export const BDLAWS_ACT_PRINT_URL_RE =
  /^https:\/\/bdlaws\.minlaw\.gov\.bd\/act-print-\d+\.html$/;

export const MAX_CITATIONS = 5;

/** Wire shape of one grounded statute citation. Titles, years and URLs
 *  come EXCLUSIVELY from validated `get_statutes_for_case_type` rows —
 *  never from model-generated text (anti-hallucination whitelist). */
export const StatuteCitationSchema = z.object({
  act_id: z.number().int().positive(),
  title: z.string().min(1).max(200),
  year: z.number().int(),
  source_url: z.string().regex(BDLAWS_ACT_PRINT_URL_RE),
  needs_2026_review: z.boolean().default(false),
  amendment_note_en: z.string().nullable().optional(),
  amendment_note_bn: z.string().nullable().optional(),
  note_en: z.string().nullable().optional(),
  note_bn: z.string().nullable().optional(),
});

export type StatuteCitation = z.infer<typeof StatuteCitationSchema>;