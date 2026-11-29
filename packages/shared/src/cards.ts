import type { Card, Rank, Suit } from './types.js';

export const SUITS: readonly Suit[] = ['spades', 'hearts', 'diamonds', 'clubs'] as const;
export const RANKS: readonly Rank[] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14] as const;

const SUIT_CHAR: Record<Suit, string> = {
  spades: 's',
  hearts: 'h',
  diamonds: 'd',
  clubs: 'c',
};

const CHAR_SUIT: Record<string, Suit> = {
  s: 'spades',
  h: 'hearts',
  d: 'diamonds',
  c: 'clubs',
};

const RANK_CHAR: Record<Rank, string> = {
  2: '2',
  3: '3',
  4: '4',
  5: '5',
  6: '6',
  7: '7',
  8: '8',
  9: '9',
  10: 'T',
  11: 'J',
  12: 'Q',
  13: 'K',
  14: 'A',
};

const CHAR_RANK: Record<string, Rank> = {
  '2': 2,
  '3': 3,
  '4': 4,
  '5': 5,
  '6': 6,
  '7': 7,
  '8': 8,
  '9': 9,
  T: 10,
  J: 11,
  Q: 12,
  K: 13,
  A: 14,
};

export function rankToLabel(rank: number): string {
  switch (rank) {
    case 14:
      return 'A';
    case 13:
      return 'K';
    case 12:
      return 'Q';
    case 11:
      return 'J';
    case 10:
      return '10';
    default:
      return String(rank);
  }
}

export function suitToSymbol(suit: Suit): string {
  switch (suit) {
    case 'spades':
      return '♠';
    case 'hearts':
      return '♥';
    case 'diamonds':
      return '♦';
    case 'clubs':
      return '♣';
  }
}

export function suitToChinese(suit: Suit): string {
  switch (suit) {
    case 'spades':
      return '黑桃';
    case 'hearts':
      return '红桃';
    case 'diamonds':
      return '方块';
    case 'clubs':
      return '梅花';
  }
}

export function makeCard(rank: Rank, suit: Suit): Card {
  return {
    rank,
    suit,
    id: `${RANK_CHAR[rank]}${SUIT_CHAR[suit]}`,
  };
}

export function parseCard(id: string): Card {
  if (id.length !== 2) {
    throw new Error(`Invalid card id: ${id}`);
  }
  const rank = CHAR_RANK[id[0].toUpperCase()];
  const suit = CHAR_SUIT[id[1].toLowerCase()];
  if (!rank || !suit) {
    throw new Error(`Invalid card id: ${id}`);
  }
  return { rank, suit, id: `${RANK_CHAR[rank]}${SUIT_CHAR[suit]}` };
}

export function createDeck(): Card[] {
  const deck: Card[] = [];
  for (const suit of SUITS) {
    for (const rank of RANKS) {
      deck.push(makeCard(rank, suit));
    }
  }
  return deck;
}

/** Fisher-Yates shuffle using a caller-supplied unbiased randomInt(maxExclusive) */
export function shuffleDeck(
  deck: Card[],
  randomInt: (maxExclusive: number) => number,
): Card[] {
  const copy = [...deck];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    const tmp = copy[i];
    copy[i] = copy[j];
    copy[j] = tmp;
  }
  return copy;
}
