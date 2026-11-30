/**
 * Variant picker shared by every effect: each effect kind owns a key, and a
 * random variant is picked that is never the same as the previous one for
 * that key, so repeated effects always look different back to back.
 *
 * Dev override: `?fxv=2` (or `#…?fxv=2`) forces variant 2 everywhere it
 * exists (clamped), handy for inspecting one variant at a time.
 */

const last = new Map<string, number>();

function forced(): number | null {
  if (!import.meta.env.DEV || typeof location === 'undefined') return null;
  const q = new URLSearchParams(location.search).get('fxv') ?? new URLSearchParams(location.hash.split('?')[1] ?? '').get('fxv');
  if (q === null || q === '') return null;
  const n = Number(q);
  return Number.isFinite(n) ? n : null;
}

export function pickVariant(key: string, n: number): number {
  if (n <= 1) return 0;
  const f = forced();
  if (f !== null) return Math.max(0, Math.min(n - 1, Math.floor(f)));
  let v = Math.floor(Math.random() * n);
  if (v === last.get(key)) v = (v + 1 + Math.floor(Math.random() * (n - 1))) % n;
  last.set(key, v);
  return v;
}

/** Pick one item of a list with the same no-repeat rule. */
export function pickOne<T>(key: string, list: readonly T[]): T {
  return list[pickVariant(key, list.length)];
}
