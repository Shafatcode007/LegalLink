import { z } from 'zod';
import { MAX_CITATIONS, StatuteCitationSchema } from './citation';
import { CASE_TYPES } from './triage';

export const DISCLAIMER_SUMMARY = 'এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।';

export const SummaryRequestSchema = z.object({
  raw_notes: z.string().min(1),
  // PR #84: optional so callers omitting case_type keep working; statutes
  // are fetched only when a valid case_type is present.
  case_type: z.enum(CASE_TYPES).optional(),
  language: z.enum(['bn', 'en']).default('bn'),
});

export type SummaryRequest = z.infer<typeof SummaryRequestSchema>;

export const SummaryResponseSchema = z.object({
  draft_bn: z.string().min(1),
  model: z.string().min(1),
  prompt_version: z.string().min(1),
  tokens: z.number().int().nonnegative(),
  fallback_used: z.boolean(),
  disclaimer_bn: z.string().min(1),
  cached: z.boolean(),
  // PR #84 (additive): grounded statute citations, default [] for older clients.
  citations: z.array(StatuteCitationSchema).max(MAX_CITATIONS).default([]),
});

export type SummaryResponseBody = z.infer<typeof SummaryResponseSchema>;
