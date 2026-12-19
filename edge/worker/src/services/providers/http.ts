import type { Bindings } from '../../env';
import type { TriageProvider } from './types';

const LOCAL_URL = 'http://localhost:8080/v1/chat/completions';

/** OpenAI-compatible chat provider. Routes to Google AI Studio or Hugging Face
 *  based on the configured base URL. */
export class HttpChatProvider implements TriageProvider {
  readonly model: string;

  constructor(
    private readonly env: Bindings,
    private readonly fetchImpl: typeof fetch = (input, init) => fetch(input, init),
  ) {
    this.model = this.env.HF_MODEL ?? 'gemini-3.5-flash-lite';
  }

  private authHeaders(): Record<string, string> {
    const apiKey = this.env.GOOGLE_API_KEY ?? this.env.GEMINI_API_KEY ?? this.env.HF_API_KEY;
    if (!apiKey) return {};
    const baseUrl = this.env.HF_BASE_URL ?? '';
    if (baseUrl.includes('generativelanguage.googleapis.com')) {
      return { 'x-goog-api-key': apiKey };
    }
    return { authorization: `Bearer ${apiKey}` };
  }

  async complete(system: string, user: string, signal?: AbortSignal): Promise<string> {
    const baseUrl = this.env.HF_BASE_URL ?? LOCAL_URL;
    const response = await this.fetchImpl(baseUrl, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...this.authHeaders(),
      },
      body: JSON.stringify({
        model: this.model,
        temperature: 0.2,
        response_format: { type: 'json_object' },
        messages: [
          { role: 'system', content: system },
          { role: 'user', content: user },
        ],
      }),
      signal,
    });

    if (!response.ok) throw new Error(`provider_http_${response.status}`);

    const payload = (await response.json()) as { choices?: Array<{ message?: { content?: string } }> };
    const content = payload.choices?.[0]?.message?.content;
    if (!content) throw new Error('provider_empty');
    return content;
  }
}
