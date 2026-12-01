import { pickOne, pickVariant } from '../variants.js';

export type MangaTone = 'gold' | 'crimson' | 'magenta' | 'cyan' | 'blood' | 'white';

/**
 * Every kind takes an optional `variant`; when omitted MangaLayer picks one at
 * random (never the same as last time for that kind, see fx/variants.ts).
 * Counts per kind are in MANGA_VARIANTS. Variant 0 is always the original look.
 */
export type MangaFx =
  | { kind: 'speedlines'; x?: number; y?: number; tone?: MangaTone; duration?: number; density?: number; variant?: number }
  | {
      kind: 'sfx';
      text: string;
      x: number;
      y: number;
      size?: number;
      rotate?: number;
      tone?: MangaTone;
      duration?: number;
      variant?: number;
      /** px the word drifts upward over its life */
      rise?: number;
      /** stack the characters top-to-bottom (tategaki) */
      vertical?: boolean;
    }
  | { kind: 'impact'; mode?: 'invert' | 'duo'; frames?: number; variant?: number }
  | { kind: 'stamp'; text: string; sub?: string; tone?: MangaTone; size?: 'm' | 'l' | 'xl'; duration?: number; y?: number; variant?: number }
  | { kind: 'freeze'; text?: string; duration?: number; variant?: number }
  | { kind: 'spot'; x: number; y: number; r?: number; duration?: number; variant?: number }
  | { kind: 'flash'; color?: string; duration?: number; variant?: number }
  | { kind: 'ink'; x: number; y: number; size?: number; color?: string; duration?: number; variant?: number }
  | { kind: 'count'; amount: number; x?: number; y?: number; size?: number; duration?: number; label?: string; variant?: number };

/** How many visual variants each kind has (plus `menace`, which lives in this file). */
export const MANGA_VARIANTS: Record<MangaFx['kind'] | 'menace', number> = {
  speedlines: 3,
  sfx: 3,
  impact: 3,
  stamp: 3,
  freeze: 3,
  spot: 3,
  flash: 3,
  ink: 3,
  count: 3,
  menace: 3,
};

/**
 * Onomatopoeia dictionary (American-comic lettering): ask for a word by
 * meaning, get one of several spellings (no immediate repeats per key).
 *
 *   check   – tap / knock on the table        (was トン)
 *   raise   – chips slammed forward           (was ドン)
 *   thud    – alias of raise
 *   reveal  – board card flips (exclamation)  (was ドン!)
 *   menace  – full menacing word              (was ゴゴゴ)
 *   rumble  – single char for manga.menace()  (was ゴ; repeated into ゴゴゴ)
 *   allin   – single char for all-in / jackpot menace (was ド)
 *   murmur  – crowd murmur                    (was ざわ…)
 */
export const MANGA_WORDS = {
  check: ['TAP', 'KNOK', 'TOK!', 'TAP-TAP'],
  raise: ['BAM!', 'WHAM!', 'THUD!', 'SLAM!'],
  thud: ['BAM!', 'WHAM!', 'THUD!', 'SLAM!'],
  reveal: ['POW!', 'KA-POW!', 'ZING!', 'BAM!'],
  menace: ['RUMBLE', 'GRRRR', 'KRRRK', 'DOOM'],
  rumble: ['RMBL', 'GRR', 'KRK'],
  allin: ['BOOM', 'POW', 'WHAM'],
  murmur: ['MURMUR…', 'oooh…', 'GASP!', 'psst…'],
} as const satisfies Record<string, readonly string[]>;

export type MangaWordKey = keyof typeof MANGA_WORDS;

/** One spelling of the given onomatopoeia; `fallback` is returned for unknown keys. */
export function mangaWord(key: MangaWordKey | (string & {}), fallback = ''): string {
  const list = (MANGA_WORDS as Record<string, readonly string[]>)[key];
  return list?.length ? pickOne(`manga-word:${key}`, list) : fallback;
}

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
  /**
   * Jittering katakana around a point (the "ゴゴゴゴ" aura). Variants:
   * 0 ring of words · 1 spiral rising outward with echo outlines · 2 vertical stacked columns either side.
   * Every variant ends at the same time (`duration` after the call).
   */
  menace(
    x: number,
    y: number,
    opts: {
      text?: string;
      tone?: MangaTone;
      spread?: number;
      size?: number;
      duration?: number;
      count?: number;
      variant?: number;
    } = {},
  ): void {
    const text = opts.text ?? 'ゴ';
    const spread = opts.spread ?? 90;
    const count = opts.count ?? 4;
    const base = opts.size ?? 34;
    const tone = opts.tone ?? 'crimson';
    const duration = opts.duration ?? 1800;
    const variant = opts.variant ?? pickVariant('manga:menace', MANGA_VARIANTS.menace);
    const later = (delay: number, fx: MangaFx) => {
      if (delay <= 0) this.emit(fx);
      else window.setTimeout(() => this.emit(fx), delay);
    };

    if (variant === 1) {
      // spiral: each word further out, bigger, later, and drifting up
      for (let i = 0; i < count; i++) {
        const a = -Math.PI * 0.8 + i * 2.25;
        const rad = spread * (0.8 + i * 0.24);
        const delay = i * 110;
        later(delay, {
          kind: 'sfx',
          variant: 2,
          text: text.length === 1 ? text.repeat(2 + (i % 3)) : text,
          x: x + Math.cos(a) * rad * 1.15,
          y: y + Math.sin(a) * rad * 0.85,
          rotate: (i % 2 ? 1 : -1) * (8 + i * 4),
          size: base * (0.72 + i * 0.14),
          tone,
          rise: spread * 0.5,
          duration: Math.max(400, duration - delay),
        });
      }
      return;
    }

    if (variant === 2) {
      // tategaki columns alternating left / right, stepping outward
      for (let i = 0; i < count; i++) {
        const side = i % 2 ? 1 : -1;
        const step = Math.floor(i / 2);
        const delay = i * 90;
        later(delay, {
          kind: 'sfx',
          variant: 1,
          vertical: true,
          text: text.length === 1 ? text.repeat(4) : text,
          x: x + side * spread * (1.05 + step * 0.5),
          y: y - spread * (0.2 + step * 0.25) + (i % 2 ? -0.12 : 0.08) * spread,
          rotate: side * (5 + step * 3),
          size: base * (step ? 0.72 : 0.86),
          tone,
          duration: Math.max(400, duration - delay),
        });
      }
      return;
    }

    const slots = [
      { dx: -1.1, dy: -0.55, r: -14 },
      { dx: 1.05, dy: -0.7, r: 12 },
      { dx: -1.25, dy: 0.45, r: -8 },
      { dx: 1.2, dy: 0.35, r: 16 },
    ];
    slots.slice(0, count).forEach((s, i) => {
      this.emit({
        kind: 'sfx',
        variant: 0,
        text: text.length === 1 ? text.repeat(3 + (i % 2)) : text,
        x: x + s.dx * spread,
        y: y + s.dy * spread,
        rotate: s.r,
        size: base * (i % 2 ? 0.85 : 1),
        tone,
        duration,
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
