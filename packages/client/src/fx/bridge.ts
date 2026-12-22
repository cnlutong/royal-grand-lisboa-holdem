/**
 * Late-bound handles to the character cut-in system and the table dealer.
 * The director talks to these; the hero modules register real implementations
 * when they load, so gameplay code never hard-depends on the 3D character layer.
 */

export type CutInKind = 'allin' | 'win' | 'dealer';
export type DealerMood = 'fortune' | 'wink' | 'win' | 'split' | 'consolation' | 'bust_consolation' | 'announce';

export interface CutInOptions {
  characterId: number;
  kind: CutInKind;
  tier: 1 | 2 | 3 | 4;
  playerName: string;
  caption?: string;
  subtitle?: string;
  dealerMood?: DealerMood;
  amount?: number;
}

export interface CutInApi {
  play(o: CutInOptions): Promise<void>;
  clear(): void;
  isBusy(): boolean;
  /** build + compile the rigs for these character ids ahead of time */
  prewarm(ids: number[]): void;
  /** drop the GL context and cached rigs */
  release(): void;
}

export type DealerAction =
  | 'shuffle'
  | 'deal'
  | 'reveal'
  | 'gasp'
  | 'announce'
  | 'celebrate'
  | 'wink'
  | 'kiss'
  | 'beckon'
  | 'nod'
  | 'excited'
  | 'pity'
  | 'hurry';

export interface DealerApi {
  act(a: DealerAction): void;
  lookAt(normX: number, normY?: number): void;
  handPoint(): { x: number; y: number } | null;
}

let cutInImpl: CutInApi | null = null;
let dealerImpl: DealerApi | null = null;

export function registerCutIn(api: CutInApi): void {
  cutInImpl = api;
}

export function registerDealer(api: DealerApi): void {
  dealerImpl = api;
}

export const cutIn: CutInApi = {
  play: (o) => (cutInImpl ? cutInImpl.play(o) : Promise.resolve()),
  clear: () => cutInImpl?.clear(),
  isBusy: () => cutInImpl?.isBusy() ?? false,
  prewarm: (ids) => cutInImpl?.prewarm(ids),
  release: () => cutInImpl?.release(),
};

export const dealer: DealerApi = {
  act: (a) => dealerImpl?.act(a),
  lookAt: (x, y) => dealerImpl?.lookAt(x, y),
  handPoint: () => dealerImpl?.handPoint() ?? null,
};

/** Approximate on-screen length of a cut-in, used to schedule what follows it. */
export function cutInDuration(kind: CutInKind, tier: number): number {
  if (!cutInImpl) return 0;
  if (kind === 'allin') return 2000;
  if (kind === 'dealer') return 1400;
  return [0, 1500, 2200, 2800, 3400][tier] ?? 2200;
}

/** Hand category → cut-in tier. */
export function tierForCategory(category: number): 1 | 2 | 3 | 4 {
  if (category >= 7) return 4; // quads, straight flush, royal
  if (category >= 4) return 3; // straight, flush, full house
  if (category >= 2) return 2; // two pair, trips
  return 1;
}
