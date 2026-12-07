// Example: hard-coded business rules on the error policy (BR-003). Not derived from ERROR_POLICY itself.
import { ERROR_POLICY, backoffDelayMs } from './errors';

const entries = Object.entries(ERROR_POLICY) as [string, { class: string; retry: string; max?: number }][];

describe('error policy invariants', () => {
  it('never retries terminal or escalate errors', () => {
    for (const [code, p] of entries) {
      if (p.class === 'terminal' || p.class === 'escalate') {
        expect({ code, retry: p.retry }).toEqual({ code, retry: 'none' });
      }
    }
  });

  it('gives every retryable error a finite, small limit', () => {
    for (const [code, p] of entries) {
      if (p.retry !== 'none') {
        expect({ code, ok: typeof p.max === 'number' && p.max >= 1 && p.max <= 5 }).toEqual({ code, ok: true });
      }
    }
  });

  it('uses backoff only for transient errors', () => {
    for (const [code, p] of entries) {
      if (p.retry === 'backoff') expect({ code, cls: p.class }).toEqual({ code, cls: 'transient' });
    }
  });

  it('caps the backoff delay', () => {
    expect(backoffDelayMs(20, 500, 30_000, () => 0)).toBe(30_000);
    expect(backoffDelayMs(1, 500, 30_000, () => 0)).toBe(500);
    expect(backoffDelayMs(3, 500, 30_000, () => 0)).toBe(2_000);
  });
});
