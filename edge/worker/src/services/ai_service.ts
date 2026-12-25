import type { Bindings } from '../env';
import {
  CASE_TYPES,
  DISCLAIMER_TRIAGE,
  TEMPLATES,
  hasBannedPhrase,
  type CaseType,
  type TriageResponseBody,
} from '../schemas/triage';
import { DISCLAIMER_SUMMARY, type SummaryResponseBody } from '../schemas/summary';
import { TRIAGE_PROMPT_VERSION, TRIAGE_SYSTEM_PROMPT } from '../../prompts/triage_v1';
import { SUMMARY_PROMPT_VERSION, SUMMARY_SYSTEM_PROMPT } from '../../prompts/summary_v1';
import { selectHttpProvider, selectTriageProvider } from './providers';
import type { TriageProvider } from './providers/types';
import { redactAnswers } from './redact_answers';
import {
  CITATION_INSTRUCTIONS,
  allowedCitationsPrompt,
  resolveCitations,
  topRankedCitations,
  type StatuteRow,
} from './statutes';
import {
  TriageOutputError,
  containsBannedPhrase,
  parseTriageOutput,
  restoreTriage,
  type TriageFailure,
} from './triage_output';

const TIMEOUT_MS = 30_000;
const MAX_WORDS = 120;

export interface TriageInput {
  case_type: CaseType;
  answers: Record<string, unknown>;
  names?: string[];
}

export interface SummaryInput {
  raw_notes: string;
  case_type?: CaseType;
  language: 'bn' | 'en';
}

export interface AiServiceOptions {
  triageProvider?: TriageProvider | null;
  timeoutMs?: number;
  /** PR #84: grounds prompts with curated statute metadata and resolves
   *  model-cited act ids back onto server-fetched rows. Omitted (or a
   *  missing-config fetch) degrades to citations: [] without any other
   *  behaviour change. */
  statuteFetcher?: (caseType: CaseType) => Promise<StatuteRow[]>;
}

export class TemplateAIService {
  triage(caseType: CaseType): TriageResponseBody {
    return {
      case_type: caseType,
      urgency: caseType === 'bail' ? 'high' : 'medium',
      overview_bn:
        'আপনার মামলার জন্য প্রাথমিক তথ্য ও প্রয়োজনীয় কাগজপত্রের তালিকা নিচে দেওয়া হলো।',
      actions_bn: ['সংশ্লিষ্ট কাগজপত্র সংগ্রহ করুন।', 'স্থানীয় আইনজীবীর সাথে যোগাযোগ করুন।'],
      checklist: TEMPLATES[caseType].map((t) => ({ template_id: null, ...t })),
      questions_to_ask_lawyer_bn: ['পরবর্তী শুনানির তারিখ কী?'],
      disclaimer_bn: DISCLAIMER_TRIAGE,
      model: 'template',
      prompt_version: TRIAGE_PROMPT_VERSION,
      cached: false,
      fallback_used: true,
      citations: [],
    };
  }

  summarize(input: SummaryInput): SummaryResponseBody {
    return {
      draft_bn: 'মামলার তথ্য সংক্ষেপে লিপিবদ্ধ করা হয়েছে।',
      model: 'template',
      prompt_version: SUMMARY_PROMPT_VERSION,
      tokens: 0,
      fallback_used: true,
      cached: false,
      disclaimer_bn: DISCLAIMER_SUMMARY,
      citations: [],
    };
  }
}

export class AiService {
  private readonly template = new TemplateAIService();
  private readonly triageProvider: TriageProvider | null;
  private readonly timeoutMs: number;
  private readonly statuteFetcher: ((caseType: CaseType) => Promise<StatuteRow[]>) | null;

  constructor(
    private readonly env: Bindings,
    options: AiServiceOptions = {},
  ) {
    this.triageProvider =
      options.triageProvider === undefined ? selectTriageProvider(env) : options.triageProvider;
    this.timeoutMs = options.timeoutMs ?? TIMEOUT_MS;
    this.statuteFetcher = options.statuteFetcher ?? null;
  }

  async triage(input: TriageInput): Promise<TriageResponseBody> {
    const provider = this.triageProvider;
    // PR #84 grounding: curated statutes fetched BEFORE prompt building so
    // the allowlist is inside the model's context on every attempt. Any
    // fetch failure degrades to [] (triage still succeeds).
    const rows = await this.fetchStatutesSafely(input.case_type);
    if (!provider) {
      return this.triageFallback(input.case_type, 'no_provider', 'none', undefined, rows);
    }

    const { answers, restore } = redactAnswers(input.answers, input.names ?? []);
    // TRD §7.2: the model receives the approved template set alongside the
    // intake answers so it can customize within membership; the Worker's
    // template-membership filter stays the enforcement backstop.
    const user = JSON.stringify({
      case_type: input.case_type,
      answers,
      checklist_template: TEMPLATES[input.case_type].map((t) => ({
        item_name_bn: t.item_name_bn,
        importance: t.importance,
        reason_bn: t.reason_bn,
      })),
      allowed_citations: allowedCitationsPrompt(rows),
    });
    const citationBlock = rows.length > 0 ? `\n${CITATION_INSTRUCTIONS}` : '';
    const stricterPrompt = `${TRIAGE_SYSTEM_PROMPT}
- Return STRICT JSON only — no prose, no markdown fences.
- "urgency" must be exactly one of: "high", "medium", "low" (lowercase English words).
- "overview_bn" must be a non-empty Bangla string.
- Every checklist item must contain item_name_bn, importance ("high"|"medium"|"low") and reason_bn.`;

    for (let attempt = 0; attempt < 2; attempt++) {
      const prompt = (attempt === 0 ? TRIAGE_SYSTEM_PROMPT : stricterPrompt) + citationBlock;
      let result: TriageResponseBody;
      try {
        const raw = await this.withTimeout((signal) => provider.complete(prompt, user, signal));
        result = parseTriageOutput(raw, input.case_type, provider.model, TRIAGE_PROMPT_VERSION, rows);
      } catch (err) {
        // TRD §7.5: one stricter-prompt retry on malformed model output.
        // Provider/network/timeout errors never retry (no retry storms; the
        // 30 s budget stays single-window) — they fall back immediately.
        if (err instanceof TriageOutputError && attempt === 0) continue;
        const reason = err instanceof TriageOutputError ? err.reason : 'provider_error';
        return this.triageFallback(input.case_type, reason as TriageFailure | 'banned_phrase' | 'no_provider', provider.model, reason, rows);
      }
      if (!containsBannedPhrase(result)) return restoreTriage(result, restore);
      if (attempt === 1) break;
    }
    return { ...this.triageFallback(input.case_type, 'banned_phrase', provider.model, 'banned_phrase', rows), flagged: true };
  }

  async summarize(input: SummaryInput): Promise<SummaryResponseBody> {
    const provider = selectHttpProvider(this.env);
    // Statutes only when a VALID case_type is present (callers omitting it
    // keep working exactly as before, per PR #84 contract).
    const validType =
      input.case_type !== undefined && CASE_TYPES.includes(input.case_type)
        ? input.case_type
        : undefined;
    const rows = validType ? await this.fetchStatutesSafely(validType) : [];
    if (!provider) {
      return {
        ...this.template.summarize(input),
        cached: false,
        citations: topRankedCitations(rows, 3),
      };
    }

    const citationBlock = rows.length > 0 ? `\n${CITATION_INSTRUCTIONS}` : '';
    const groundedUser = JSON.stringify({
      ...input,
      allowed_citations: allowedCitationsPrompt(rows),
    });
    const stricterPrompt = `${SUMMARY_SYSTEM_PROMPT}
- Keep the summary to 120 Bangla words or fewer.
- Use Western digits only (e.g. 25 জুন 2026, 5,000 টাকা), never Bengali digits.`;

    for (let attempt = 0; attempt < 2; attempt++) {
      const prompt = (attempt === 0 ? SUMMARY_SYSTEM_PROMPT : stricterPrompt) + citationBlock;
      try {
        const meta = await this.withTimeout((signal) =>
          provider.completeWithUsage(prompt, groundedUser, signal),
        );
        const stripped = this.stripFences(meta.text);
        const parsed = JSON.parse(stripped) as Record<string, unknown>;
        const draft = typeof parsed.draft_bn === 'string' ? parsed.draft_bn.trim() : '';

        if (!draft) continue;

        const wordCount = draft.split(/\s+/).filter((w) => w.length > 0).length;
        if (wordCount > MAX_WORDS) continue;
        if (hasBannedPhrase(draft)) continue;

        return {
          draft_bn: draft,
          model: provider.model,
          prompt_version: SUMMARY_PROMPT_VERSION,
          // S6-4/R3: usageMetadata is the telemetry source; the model's own
          // JSON `tokens` (usually absent) and 0 are fallbacks. The enforced
          // contract remains Bangla word_count <= 120 above.
          tokens: meta.tokens > 0 ? meta.tokens : typeof parsed.tokens === 'number' ? parsed.tokens : 0,
          fallback_used: false,
          cached: false,
          disclaimer_bn:
            typeof parsed.disclaimer_bn === 'string' && parsed.disclaimer_bn.trim().length > 0
              ? parsed.disclaimer_bn.trim()
              : DISCLAIMER_SUMMARY,
          citations: resolveCitations(parsed.cited_act_ids, rows),
        };
      } catch {
        continue;
      }
    }

    return {
      ...this.template.summarize(input),
      cached: false,
      fallback_used: true,
      citations: topRankedCitations(rows, 3),
    };
  }

  private async fetchStatutesSafely(caseType: CaseType): Promise<StatuteRow[]> {
    if (!this.statuteFetcher) return [];
    try {
      return await this.statuteFetcher(caseType);
    } catch {
      return [];
    }
  }

  private triageFallback(
    caseType: CaseType,
    reason: TriageFailure | 'banned_phrase' | 'no_provider',
    provider: string,
    fallbackReason?: string,
    statuteRows: StatuteRow[] = [],
  ): TriageResponseBody {
    console.warn('triage_degraded', { reason, case_type: caseType, provider });
    return {
      ...this.template.triage(caseType),
      ...(fallbackReason ? { fallback_reason: fallbackReason } : {}),
      // Fallback keeps the template text verbatim (incl. d8a56f9 labor
      // template) and attaches up to 3 top-ranked RPC statutes — or [].
      citations: topRankedCitations(statuteRows, 3),
    };
  }

  private stripFences(text: string): string {
    let t = text.trim();
    if (t.startsWith('```json')) t = t.slice(7);
    if (t.startsWith('```')) t = t.slice(3);
    if (t.endsWith('```')) t = t.slice(0, -3);
    return t.trim();
  }

  private async withTimeout<T>(call: (signal: AbortSignal) => Promise<T>): Promise<T> {
    const controller = new AbortController();
    let timer: ReturnType<typeof setTimeout> | null = null;
    const timeout = new Promise<never>((_, reject) => {
      timer = setTimeout(() => {
        controller.abort();
        reject(new Error('timeout'));
      }, this.timeoutMs);
    });
    try {
      return await Promise.race([call(controller.signal), timeout]);
    } finally {
      clearTimeout(timer);
    }
  }
}
