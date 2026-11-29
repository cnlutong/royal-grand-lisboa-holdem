/** Shared choreography timings so DOM cards and FX stay in lockstep. */
export const DEAL_STAGGER = 0.07; // s between dealt cards
export const DEAL_FLIGHT = 0.42; // s flight time of a dealt card

export type RevealStreet = 'flop' | 'turn' | 'river';

/** Delay (ms) before a newly arrived board card flips face-up. */
export function boardRevealDelay(street: RevealStreet, idxInStreet: number, dramatic: boolean): number {
  if (street === 'flop') return 280 + idxInStreet * 150 + (dramatic ? 250 : 0);
  if (street === 'turn') return dramatic ? 1000 : 640;
  return dramatic ? 1400 : 1000;
}

export function streetForBoardIndex(i: number): RevealStreet {
  return i < 3 ? 'flop' : i === 3 ? 'turn' : 'river';
}
