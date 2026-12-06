export type ErrorStatus = 400 | 401 | 403 | 404 | 409 | 422 | 429 | 503;

export class ApiError extends Error {
  constructor(
    readonly status: ErrorStatus,
    readonly code: string,
    message: string,
    readonly messageBn: string,
    readonly retryable = false,
    /** Extra fields merged into the §6.7 `error` object, e.g. `reset_at`. */
    readonly extra: Record<string, unknown> = {},
  ) {
    super(message);
    this.name = 'ApiError';
  }
}
