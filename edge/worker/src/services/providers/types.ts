/** An OpenAI-compatible chat model reached through the gateway (TRD §7.1). */
export interface TriageProvider {
  /** Stored in the response `model` field. */
  readonly model: string;
  /** Returns the assistant message content (expected to be strict JSON). */
  complete(system: string, user: string, signal?: AbortSignal): Promise<string>;
}
