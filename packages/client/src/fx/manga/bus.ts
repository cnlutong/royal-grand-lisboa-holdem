export type MangaTone = 'gold' | 'crimson' | 'magenta' | 'cyan' | 'blood' | 'white';

export type MangaFx =
  | { kind: 'speedlines'; x?: number; y?: number; tone?: MangaTone; duration?: number; density?: number }
  | { kind: 'sfx'; text: string; x: number; y: number; size?: number; rotate?: number; tone?: MangaTone; duration?: number }
  | { kind: 'impact'; mode?: 'invert' | 'duo'; frames?: number }
  | { kind: 'stamp'; text: string; sub?: string; tone?: MangaTone; size?: 'm' | 'l' | 'xl'; duration?: number; y?: number }
  | { kind: 'freeze'; text?: string; duration?: number }
  | { kind: 'spot'; x: number; y: number; r?: number; duration?: number }
  | { kind: 'flash'; color?: string; duration?: number }
  | { kind: 'ink'; x: number; y: number; size?: number; color?: string; duration?: number }
  | { kind: 'count'; amount: number; x?: number; y?: number; size?: number; duration?: number; label?: string };

export type MangaEntry = MangaFx & { id: number; born: number };

type Listener = (fx: MangaEntry) => void;
type ShakeListener = (strength: 's' | 'l') => void;

let seq = 1;
const listeners = new Set<Listener>();
const shakeListeners = new Set<ShakeListener>();

// Title stamps never overlap: they queue and later ones get shortened when backed up.
let stampFreeAt = 0;
let stampTimers: number[] = [];

function dispatch(fx: MangaFx): void {
  const entry = { ...fx, id: seq++, born: performance.now() } as MangaEntry;
  for (const l of listeners) l(entry);
}

export const manga = {
  emit(fx: MangaFx): void {
    if (fx.kind !== 'stamp') {
      dispatch(fx);
      return;
    }
    const now = performance.now();
    const wait = Math.max(0, stampFreeAt - now);
    const dur = wait > 0 ? Math.min(fx.duration ?? 1600, 1100) : (fx.duration ?? 1600);
    stampFreeAt = now + wait + dur * 0.9;
    if (wait === 0) dispatch({ ...fx, duration: dur });
    else stampTimers.push(window.setTimeout(() => dispatch({ ...fx, duration: dur }), wait));
  },
  /** Drop queued stamps (e.g. when a new hand starts). */
  reset(): void {
    for (const t of stampTimers) clearTimeout(t);
    stampTimers = [];
    stampFreeAt = 0;
  },
  shake(strength: 's' | 'l' = 's'): void {
    for (const l of shakeListeners) l(strength);
  },
  /** Ring of jittering katakana around a point (the "ゴゴゴゴ" aura) */
  menace(
    x: number,
    y: number,
    opts: { text?: string; tone?: MangaTone; spread?: number; size?: number; duration?: number; count?: number } = {},
  ): void {
    const text = opts.text ?? 'ゴ';
    const spread = opts.spread ?? 90;
    const slots = [
      { dx: -1.1, dy: -0.55, r: -14 },
      { dx: 1.05, dy: -0.7, r: 12 },
      { dx: -1.25, dy: 0.45, r: -8 },
      { dx: 1.2, dy: 0.35, r: 16 },
    ];
    slots.slice(0, opts.count ?? 4).forEach((s, i) => {
      this.emit({
        kind: 'sfx',
        text: text.length === 1 ? text.repeat(3 + (i % 2)) : text,
        x: x + s.dx * spread,
        y: y + s.dy * spread,
        rotate: s.r,
        size: (opts.size ?? 34) * (i % 2 ? 0.85 : 1),
        tone: opts.tone ?? 'crimson',
        duration: opts.duration ?? 1800,
      });
    });
  },
  subscribe(l: Listener): () => void {
    listeners.add(l);
    return () => listeners.delete(l);
  },
  onShake(l: ShakeListener): () => void {
    shakeListeners.add(l);
    return () => shakeListeners.delete(l);
  },
};
