import type { Bindings } from '../../env';
import type { TriageProvider } from './types';

export type HttpProviderKind = 'local' | 'huggingface';

const HF_URL = 'https://router.huggingface.co/v1/chat/completions';
const LOCAL_URL = 'http://localhost:8080/v1/chat/completions';

/** Hugging Face router or the local hf_server.py, both OpenAI-compatible. */
export class HttpChatProvider implements TriageProvider {
  readonly model: string;

  constructor(
    private readonly kind: HttpProviderKind,
    private readonly env: Bindings,
    private readonly fetchImpl: typeof fetch = (input, init) => fetch(input, init),
  ) {
    this.model = kind === 'huggingface' ? 'qwen2.5-7b-instruct' : 'qwen2.5-3b-local';
  }

  async complete(system: string, user: string, signal?: AbortSignal): Promise<string> {
    const huggingface = this.kind === 'huggingface';
    const response = await this.fetchImpl(huggingface ? HF_URL : (this.env.LOCAL_LLM_URL ?? LOCAL_URL), {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...(huggingface && this.env.HF_API_KEY ? { authorization: `Bearer ${this.env.HF_API_KEY}` } : {}),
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
