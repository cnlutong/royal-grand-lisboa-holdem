import type { PotView } from './types.js';

export interface PlayerContribution {
  playerId: string;
  totalBet: number;
  folded: boolean;
}

/**
 * Calculates Main Pot and Side Pots accurately.
 * Players who folded still contribute their chips to pots they put money into,
 * though they are not eligible to win them.
 * Consecutive pot layers with identical eligible player sets are merged cleanly.
 */
export function calculatePots(contributions: PlayerContribution[]): PotView[] {
  const positiveLevels = Array.from(
    new Set(contributions.filter((c) => c.totalBet > 0).map((c) => c.totalBet)),
  ).sort((a, b) => a - b);

  if (positiveLevels.length === 0) {
    return [];
  }

  const rawSlices: Array<{ amount: number; eligiblePlayerIds: string[] }> = [];
  let prevLevel = 0;

  for (const level of positiveLevels) {
    const sliceHeight = level - prevLevel;
    let sliceAmount = 0;
    const eligible: string[] = [];

    for (const c of contributions) {
      if (c.totalBet > prevLevel) {
        sliceAmount += Math.min(c.totalBet - prevLevel, sliceHeight);
        if (!c.folded && c.totalBet >= level) {
          eligible.push(c.playerId);
        }
      }
    }

    if (sliceAmount > 0) {
      // Merge with previous slice if eligible set is identical (e.g. a folded player bet more/less)
      const prev = rawSlices[rawSlices.length - 1];
      const sameEligible =
        prev &&
        prev.eligiblePlayerIds.length === eligible.length &&
        prev.eligiblePlayerIds.every((id, idx) => id === eligible[idx]);

      if (sameEligible) {
        prev.amount += sliceAmount;
      } else {
        rawSlices.push({ amount: sliceAmount, eligiblePlayerIds: eligible });
      }
    }

    prevLevel = level;
  }

  // If the top slice has 0 eligible players (should not happen in normal play,
  // unless everyone else folded before a single uncalled bet wasn't returned),
  // keep it safely labeled.
  return rawSlices.map((slice, idx) => ({
    amount: slice.amount,
    eligiblePlayerIds: slice.eligiblePlayerIds,
    label: idx === 0 ? '主池' : `边池 ${idx}`,
  }));
}
