import type { Bindings } from '../../env';
import { recordGeminiCall } from '../metrics';
import type { TriageProvider } from './types';

/** S6-4/R3: Gemini usageMetadata telemetry (totalTokenCount, then candidatesTokenCount, else 0). */
export function parseGeminiUsageTokens(payload: Record<string, unknown>): number {
  const meta = payload.usageMetadata;
  if (meta && typeof meta === 'object') {
    const m = meta as Record<string, unknown>;
    for (const key of ['totalTokenCount', 'candidatesTokenCount']) {
      const value = m[key];
      if (typeof value === 'number' && Number.isFinite(value) && value >= 0) return Math.floor(value);
    }
  }
  return 0;
}

/** Native Gemini REST API provider.
 *  Routes to generativelanguage.googleapis.com/v1beta/models/{model}:generateContent
 *  with x-goog-api-key header (NOT Authorization: Bearer).
 *  Omits deprecated generationConfig keys (temperature, topP, topK, candidateCount, thinkingBudget).
 */
export class HttpChatProvider implements TriageProvider {
  readonly model: string;

  constructor(
    private readonly env: Bindings,
    private readonly fetchImpl: typeof fetch = (input, init) => fetch(input, init),
  ) {
    this.model = this.env.HF_MODEL ?? 'gemini-3.5-flash-lite';
  }

  private authHeaders(): Record<string, string> {
    const apiKey = this.env.GOOGLE_API_KEY ?? this.env.GEMINI_API_KEY;
    if (!apiKey) return {};
    const baseUrl = this.env.HF_BASE_URL ?? '';
    if (baseUrl.includes('generativelanguage.googleapis.com')) {
      // Trim surrounding quotes/whitespace from the key
      const cleanKey = apiKey.trim().replace(/^["']|["']$/g, '');
      return { 'x-goog-api-key': cleanKey };
    }
    return { authorization: `Bearer ${apiKey}` };
  }

  private modelUrl(): string {
    const baseUrl = this.env.HF_BASE_URL ?? '';
    // Native Gemini REST: /v1beta/models/{model}:generateContent
    return `${baseUrl.replace(/\/+$/, '')}/models/${this.model}:generateContent`;
  }

  async complete(system: string, user: string, signal?: AbortSignal): Promise<string> {
    const { text } = await this.completeWithUsage(system, user, signal);
    return text;
  }

  async completeWithUsage(
    system: string,
    user: string,
    signal?: AbortSignal,
  ): Promise<{ text: string; tokens: number }> {
    recordGeminiCall();
    const url = this.modelUrl();
    const isGemini = url.includes('generativelanguage.googleapis.com');

    const body: Record<string, unknown> = {
      generationConfig: {
        responseMimeType: 'application/json',
      },
      contents: [
        {
          role: 'user',
          parts: [{ text: `${system}\n\n${user}` }],
        },
      ],
    };

    // Only add systemInstruction if there's a distinct system prompt (Gemini puts it in contents for simplicity,
    // but we can also use systemInstruction field). We'll use systemInstruction for the system prompt
    // and contents for the user message to keep roles clean.
    if (system && system.trim()) {
      body.systemInstruction = {
        role: 'system',
        parts: [{ text: system }],
      };
      // Replace the combined user message with just the user content
      body.contents = [
        {
          role: 'user',
          parts: [{ text: user }],
        },
      ];
    }

    const response = await this.fetchImpl(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...this.authHeaders(),
      },
      body: JSON.stringify(body),
      signal,
    });

    if (!response.ok) {
      const errorBody = await response.text().catch(() => '');
      throw new Error(`provider_http_${response.status}:${errorBody.slice(0, 200)}`);
    }

    const payload: Record<string, unknown> = await response.json();
    const tokens = parseGeminiUsageTokens(payload);

    // Native Gemini response: candidates[0].content.parts[].text
    const candidates = payload.candidates;
    if (!Array.isArray(candidates) || candidates.length === 0) {
      throw new Error('provider_empty: no candidates');
    }

    const content = candidates[0]?.content;
    if (!content || !Array.isArray(content.parts)) {
      throw new Error('provider_empty: no content parts');
    }

    const textParts = content.parts
      .map((p: unknown) => (p as Record<string, unknown> | null)?.text)
      .filter((t: unknown): t is string => typeof t === 'string' && t.trim() !== '');

    if (textParts.length === 0) {
      throw new Error('provider_empty: no text parts');
    }

    let text = textParts.join('');

    // Strip markdown code fences (```json ... ```) and surrounding whitespace
    text = text.trim();
    if (text.startsWith('```json')) text = text.slice(7);
    if (text.startsWith('```')) text = text.slice(3);
    if (text.endsWith('```')) text = text.slice(0, -3);
    text = text.trim();

    return { text, tokens };
  }
}
