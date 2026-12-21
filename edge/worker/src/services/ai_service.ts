import type { Bindings } from '../env';
import {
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
  case_type: CaseType;
  language: 'bn' | 'en';
}

export interface AiServiceOptions {
  triageProvider?: TriageProvider | null;
  timeoutMs?: number;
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
    };
  }
}

export class AiService {
  private readonly template = new TemplateAIService();
  private readonly triageProvider: TriageProvider | null;
  private readonly timeoutMs: number;

  constructor(
    private readonly env: Bindings,
    options: AiServiceOptions = {},
  ) {
    this.triageProvider =
      options.triageProvider === undefined ? selectTriageProvider(env) : options.triageProvider;
    this.timeoutMs = options.timeoutMs ?? TIMEOUT_MS;
  }

  async triage(input: TriageInput): Promise<TriageResponseBody> {
    const provider = this.triageProvider;
    if (!provider) return this.triageFallback(input.case_type, 'no_provider', 'none');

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
    });
    const stricterPrompt = `${TRIAGE_SYSTEM_PROMPT}
- Return STRICT JSON only — no prose, no markdown fences.
- "urgency" must be exactly one of: "high", "medium", "low" (lowercase English words).
- "overview_bn" must be a non-empty Bangla string.
- Every checklist item must contain item_name_bn, importance ("high"|"medium"|"low") and reason_bn.`;

    for (let attempt = 0; attempt < 2; attempt++) {
      const prompt = attempt === 0 ? TRIAGE_SYSTEM_PROMPT : stricterPrompt;
      let result: TriageResponseBody;
      try {
        const raw = await this.withTimeout((signal) => provider.complete(prompt, user, signal));
        result = parseTriageOutput(raw, input.case_type, provider.model, TRIAGE_PROMPT_VERSION);
      } catch (err) {
        // TRD §7.5: one stricter-prompt retry on malformed model output.
        // Provider/network/timeout errors never retry (no retry storms; the
        // 30 s budget stays single-window) — they fall back immediately.
        if (err instanceof TriageOutputError && attempt === 0) continue;
        const reason = err instanceof TriageOutputError ? err.reason : 'provider_error';
        return this.triageFallback(input.case_type, reason as TriageFailure | 'banned_phrase' | 'no_provider', provider.model, reason);
      }
      if (!containsBannedPhrase(result)) return restoreTriage(result, restore);
      if (attempt === 1) break;
    }
    return { ...this.triageFallback(input.case_type, 'banned_phrase', provider.model, 'banned_phrase'), flagged: true };
  }

  async summarize(input: SummaryInput): Promise<SummaryResponseBody> {
    const provider = selectHttpProvider(this.env);
    if (!provider) return { ...this.template.summarize(input), cached: false };

    const stricterPrompt = `${SUMMARY_SYSTEM_PROMPT}
- Keep the summary to 120 Bangla words or fewer.
- Use Western digits only (e.g. 25 জুন 2026, 5,000 টাকা), never Bengali digits.`;

    for (let attempt = 0; attempt < 2; attempt++) {
      const prompt = attempt === 0 ? SUMMARY_SYSTEM_PROMPT : stricterPrompt;
      try {
        const meta = await this.withTimeout((signal) =>
          provider.completeWithUsage(prompt, JSON.stringify(input), signal),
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
        };
      } catch {
        continue;
      }
    }

    return { ...this.template.summarize(input), cached: false, fallback_used: true };
  }

  private triageFallback(
    caseType: CaseType,
    reason: TriageFailure | 'banned_phrase' | 'no_provider',
    provider: string,
    fallbackReason?: string,
  ): TriageResponseBody {
    console.warn('triage_degraded', { reason, case_type: caseType, provider });
    return {
      ...this.template.triage(caseType),
      ...(fallbackReason ? { fallback_reason: fallbackReason } : {}),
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
