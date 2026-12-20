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
    const fallbackUsed = hasBannedPhrase(input.raw_notes);
    const cleaned = input.raw_notes
      .replace(/জামিন পাবেন/g, 'জামিনের আবেদন করা যেতে পারে')
      .replace(/হেরে যাবেন/g, 'ফলাফল অনিশ্চিত')
      .replace(/আপনার করা উচিত/g, 'আইনজীবীর পরামর্শ নেওয়া প্রয়োজন')
      .trim();

    return {
      draft_bn: cleaned.length > 0 ? cleaned : 'মামলার তথ্য সংক্ষেপে লিপিবদ্ধ করা হয়েছে।',
      model: 'template',
      prompt_version: SUMMARY_PROMPT_VERSION,
      tokens: 0,
      fallback_used: fallbackUsed,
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
    const user = JSON.stringify({ case_type: input.case_type, answers });
    for (let attempt = 0; attempt < 2; attempt++) {
      let result: TriageResponseBody;
      try {
        const raw = await this.withTimeout((signal) => provider.complete(TRIAGE_SYSTEM_PROMPT, user, signal));
        result = parseTriageOutput(raw, input.case_type, provider.model, TRIAGE_PROMPT_VERSION);
      } catch (err) {
        const reason = err instanceof TriageOutputError ? err.reason : 'provider_error';
        const errMsg = err instanceof Error ? err.message : String(err);
        const statusMatch = errMsg.match(/provider_http_(\d+)/);
        const googleStatus = statusMatch ? statusMatch[1] : undefined;
        const googleReason = errMsg.includes(':') ? errMsg.split(':').slice(1).join(':').trim().slice(0, 200) : undefined;
        console.error('gemini_upstream_failure', {
          status: googleStatus,
          googleStatus,
          googleReason,
          errorMessageSlice: errMsg.slice(0, 200),
        });
        return this.triageFallback(input.case_type, reason as TriageFailure | 'banned_phrase' | 'no_provider', provider.model, reason);
      }
      if (!containsBannedPhrase(result)) return restoreTriage(result, restore);
    }
    return { ...this.triageFallback(input.case_type, 'banned_phrase', provider.model, 'banned_phrase'), flagged: true };
  }

  async summarize(input: SummaryInput): Promise<SummaryResponseBody> {
    const fallback = this.template.summarize(input);
    const provider = selectHttpProvider(this.env);
    if (!provider) return fallback;

    try {
      const raw = await this.withTimeout((signal) =>
        provider.complete(SUMMARY_SYSTEM_PROMPT, JSON.stringify(input), signal),
      );
      const parsed = JSON.parse(raw) as Record<string, unknown>;
      const draft = typeof parsed.draft_bn === 'string' ? parsed.draft_bn.trim() : '';

      if (!draft || hasBannedPhrase(draft)) {
        return { ...fallback, fallback_used: true };
      }

      return {
        draft_bn: draft,
        model: provider.model,
        prompt_version: SUMMARY_PROMPT_VERSION,
        tokens: typeof parsed.tokens === 'number' ? parsed.tokens : 0,
        fallback_used: false,
        disclaimer_bn: DISCLAIMER_SUMMARY,
      };
    } catch {
      return { ...fallback, fallback_used: true };
    }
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

  private async withTimeout(call: (signal: AbortSignal) => Promise<string>): Promise<string> {
    const controller = new AbortController();
    let timer: ReturnType<typeof setTimeout> | null = null;
    const timeout = new Promise<never>((_, reject) => {
      timer = setTimeout(() => {
        controller.abort();
        reject(new TriageOutputError('timeout'));
      }, this.timeoutMs);
    });
    try {
      return await Promise.race([call(controller.signal), timeout]);
    } finally {
      clearTimeout(timer);
    }
  }
}
