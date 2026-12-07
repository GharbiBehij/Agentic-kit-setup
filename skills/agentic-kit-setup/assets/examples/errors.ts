// Example: packages/contracts/errors.ts — runtime error policy as source of truth.
// Grow it with TDD: write errors.invariants.spec.ts first.
export type ErrorClass = 'transient' | 'correctable' | 'escalate' | 'terminal';
export type RetryStrategy = 'backoff' | 'with_feedback' | 'none';

export interface ErrorPolicy {
  class: ErrorClass;
  retry: RetryStrategy;
  max?: number;
}

export const ERROR_POLICY = {
  RATE_LIMITED:     { class: 'transient',   retry: 'backoff',       max: 4 },
  NETWORK_TIMEOUT:  { class: 'transient',   retry: 'backoff',       max: 3 },
  INVALID_OUTPUT:   { class: 'correctable', retry: 'with_feedback', max: 2 },
  ARCH_DRIFT:       { class: 'escalate',    retry: 'none' },
  SPEC_AMBIGUOUS:   { class: 'escalate',    retry: 'none' },
  AUTH_FAILED:      { class: 'terminal',    retry: 'none' },
  BUDGET_EXHAUSTED: { class: 'terminal',    retry: 'none' },
} as const satisfies Record<string, ErrorPolicy>;

export type ErrorCode = keyof typeof ERROR_POLICY;

/** Delay before retry `attempt` (1-based): min(cap, base * 2^(attempt-1)) + jitter. */
export function backoffDelayMs(attempt: number, baseMs = 500, capMs = 30_000, rand = Math.random): number {
  const exp = Math.min(capMs, baseMs * 2 ** (attempt - 1));
  return exp + Math.floor(rand() * baseMs);
}
