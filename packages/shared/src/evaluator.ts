import { rankToLabel } from './cards.js';
import { type Card, type EvaluatedHand, HandCategory } from './types.js';

const CATEGORY_NAME: Record<HandCategory, string> = {
  [HandCategory.HighCard]: '高牌',
  [HandCategory.OnePair]: '一对',
  [HandCategory.TwoPair]: '两对',
  [HandCategory.ThreeOfAKind]: '三条',
  [HandCategory.Straight]: '顺子',
  [HandCategory.Flush]: '同花',
  [HandCategory.FullHouse]: '葫芦',
  [HandCategory.FourOfAKind]: '四条',
  [HandCategory.StraightFlush]: '同花顺',
  [HandCategory.RoyalFlush]: '皇家同花顺',
};

function encodeScore(category: HandCategory, tiebreakers: number[]): number {
  let score = category;
  for (let i = 0; i < 5; i++) {
    score = score * 15 + (tiebreakers[i] ?? 0);
  }
  return score;
}

function getStraightHighRank(sortedDescRanks: number[]): number | null {
  // Expects 5 distinct ranks sorted descending
  if (sortedDescRanks[0] - sortedDescRanks[4] === 4) {
    return sortedDescRanks[0];
  }
  // Wheel straight: A-5-4-3-2
  if (
    sortedDescRanks[0] === 14 &&
    sortedDescRanks[1] === 5 &&
    sortedDescRanks[2] === 4 &&
    sortedDescRanks[3] === 3 &&
    sortedDescRanks[4] === 2
  ) {
    return 5;
  }
  return null;
}

function buildDetailName(category: HandCategory, tiebreakers: number[]): string {
  const r = tiebreakers.map(rankToLabel);
  switch (category) {
    case HandCategory.RoyalFlush:
      return '皇家同花顺';
    case HandCategory.StraightFlush:
      return `同花顺 · ${r[0]}高`;
    case HandCategory.FourOfAKind:
      return `四条 · 四张${r[0]}`;
    case HandCategory.FullHouse:
      return `葫芦 · ${r[0]}带${r[1]}`;
    case HandCategory.Flush:
      return `同花 · ${r[0]}高`;
    case HandCategory.Straight:
      return `顺子 · ${r[0]}高`;
    case HandCategory.ThreeOfAKind:
      return `三条 · 三张${r[0]}`;
    case HandCategory.TwoPair:
      return `两对 · ${r[0]}与${r[1]}`;
    case HandCategory.OnePair:
      return `一对 · 一对${r[0]}`;
    case HandCategory.HighCard:
      return `高牌 · ${r[0]}`;
  }
}

/** Evaluate an exact 5-card poker hand */
export function evaluateFiveCards(cards: Card[]): EvaluatedHand {
  if (cards.length !== 5) {
    throw new Error(`evaluateFiveCards requires 5 cards, got ${cards.length}`);
  }

  const sorted = [...cards].sort((a, b) => b.rank - a.rank);
  const isFlush = sorted.every((c) => c.suit === sorted[0].suit);

  const countMap = new Map<number, number>();
  for (const c of sorted) {
    countMap.set(c.rank, (countMap.get(c.rank) ?? 0) + 1);
  }

  // Sort groups by frequency desc, then rank desc
  const groups = Array.from(countMap.entries()).sort((a, b) => {
    if (b[1] !== a[1]) return b[1] - a[1];
    return b[0] - a[0];
  });

  const ranks = sorted.map((c) => c.rank);
  const isDistinct = groups.length === 5;
  const straightHigh = isDistinct ? getStraightHighRank(ranks) : null;

  let category: HandCategory;
  let tiebreakers: number[];

  if (isFlush && straightHigh !== null) {
    category = straightHigh === 14 ? HandCategory.RoyalFlush : HandCategory.StraightFlush;
    tiebreakers = [straightHigh];
  } else if (groups[0][1] === 4) {
    category = HandCategory.FourOfAKind;
    tiebreakers = [groups[0][0], groups[1][0]];
  } else if (groups[0][1] === 3 && groups[1][1] === 2) {
    category = HandCategory.FullHouse;
    tiebreakers = [groups[0][0], groups[1][0]];
  } else if (isFlush) {
    category = HandCategory.Flush;
    tiebreakers = ranks;
  } else if (straightHigh !== null) {
    category = HandCategory.Straight;
    tiebreakers = [straightHigh];
  } else if (groups[0][1] === 3) {
    category = HandCategory.ThreeOfAKind;
    tiebreakers = [groups[0][0], groups[1][0], groups[2][0]];
  } else if (groups[0][1] === 2 && groups[1][1] === 2) {
    category = HandCategory.TwoPair;
    tiebreakers = [groups[0][0], groups[1][0], groups[2][0]];
  } else if (groups[0][1] === 2) {
    category = HandCategory.OnePair;
    tiebreakers = [groups[0][0], groups[1][0], groups[2][0], groups[3][0]];
  } else {
    category = HandCategory.HighCard;
    tiebreakers = ranks;
  }

  // Order bestFiveIds so key cards appear first (helpful visually)
  const orderedCards = [...sorted].sort((a, b) => {
    const ca = countMap.get(a.rank) ?? 0;
    const cb = countMap.get(b.rank) ?? 0;
    if (cb !== ca) return cb - ca;
    return b.rank - a.rank;
  });

  return {
    category,
    categoryName: CATEGORY_NAME[category],
    detailName: buildDetailName(category, tiebreakers),
    score: encodeScore(category, tiebreakers),
    tiebreakers,
    bestFiveIds: orderedCards.map((c) => c.id),
  };
}

/**
 * Evaluate the best 5-card Texas Hold'em hand from 5..7 cards.
 * For 2 hole cards preflop, returns a lightweight preflop hint.
 */
export function evaluateBestHand(cards: Card[]): EvaluatedHand {
  if (cards.length < 5) {
    if (cards.length === 2) {
      const sorted = [...cards].sort((a, b) => b.rank - a.rank);
      if (sorted[0].rank === sorted[1].rank) {
        const tiebreakers = [sorted[0].rank];
        return {
          category: HandCategory.OnePair,
          categoryName: '口袋对子',
          detailName: `口袋对子 · 一对${rankToLabel(sorted[0].rank)}`,
          score: encodeScore(HandCategory.OnePair, tiebreakers),
          tiebreakers,
          bestFiveIds: sorted.map((c) => c.id),
        };
      }
      const suited = sorted[0].suit === sorted[1].suit;
      const tiebreakers = [sorted[0].rank, sorted[1].rank];
      return {
        category: HandCategory.HighCard,
        categoryName: '高牌',
        detailName: `${rankToLabel(sorted[0].rank)}${rankToLabel(sorted[1].rank)}${suited ? '同花' : '杂色'}`,
        score: encodeScore(HandCategory.HighCard, tiebreakers),
        tiebreakers,
        bestFiveIds: sorted.map((c) => c.id),
      };
    }
    throw new Error(`Need 2 or >= 5 cards to evaluate, got ${cards.length}`);
  }

  if (cards.length === 5) {
    return evaluateFiveCards(cards);
  }

  let best: EvaluatedHand | null = null;
  const n = cards.length;
  for (let a = 0; a < n - 4; a++) {
    for (let b = a + 1; b < n - 3; b++) {
      for (let c = b + 1; c < n - 2; c++) {
        for (let d = c + 1; d < n - 1; d++) {
          for (let e = d + 1; e < n; e++) {
            const candidate = evaluateFiveCards([cards[a], cards[b], cards[c], cards[d], cards[e]]);
            if (!best || candidate.score > best.score) {
              best = candidate;
            }
          }
        }
      }
    }
  }

  if (!best) {
    throw new Error('Failed to evaluate hand');
  }
  return best;
}
