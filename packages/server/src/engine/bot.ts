import {
  type Card,
  type PlayerActionPayload,
  type Street,
  createDeck,
} from '@poker/shared';

/** How a bot leans. Each bot gets its own mix so a table of them doesn't play identically. */
export interface BotStyle {
  /** Extra equity a bot wants over the price before it continues (tight > 0, loose < 0). */
  tightness: number;
  /** Chance of betting/raising when it has a value hand (0..1). */
  aggression: number;
  /** Chance of betting with air when checked to. */
  bluff: number;
}

export const BOT_NAMES = [
  '阿彪', '肥仔强', '九叔', '大眼仔', '烂命华', '铁头', '黑仔', '豹哥',
  '金牙炳', '花衫明', '刀疤东', '靓仔辉', '老鬼', '十三妹', '细佬', '阿积',
];

export function randomBotStyle(rand: () => number = Math.random): BotStyle {
  return {
    tightness: -0.04 + rand() * 0.12,
    aggression: 0.3 + rand() * 0.45,
    bluff: 0.04 + rand() * 0.1,
  };
}

export interface BotDecisionInput {
  holeCards: Card[];
  board: Card[];
  street: Street;
  /** Opponents still holding cards (active or all-in) */
  opponents: number;
  /** All chips committed this hand, including current street bets */
  pot: number;
  toCall: number;
  chips: number;
  betThisStreet: number;
  currentHighestBet: number;
  /** Smallest legal raise-to; equal to currentHighestBet when raising is locked out */
  minRaiseTo: number;
  bigBlind: number;
  smallBlind: number;
  style: BotStyle;
  rand?: () => number;
}

const SUIT_INDEX: Record<Card['suit'], number> = { spades: 0, hearts: 1, diamonds: 2, clubs: 3 };

function encode(category: number, t0 = 0, t1 = 0, t2 = 0, t3 = 0, t4 = 0): number {
  return ((((category * 15 + t0) * 15 + t1) * 15 + t2) * 15 + t3) * 15 + t4;
}

/** Highest straight in a rank bitmask (bit r = rank r present), 0 if none. */
function straightHigh(mask: number): number {
  for (let high = 14; high >= 6; high--) {
    const run = 0b11111 << (high - 4);
    if ((mask & run) === run) return high;
  }
  // Wheel A-2-3-4-5
  return (mask & 0b111100) === 0b111100 && mask & (1 << 14) ? 5 : 0;
}

function topRanks(mask: number, count: number, out: number[]): void {
  for (let r = 14; r >= 2 && out.length < count; r--) if (mask & (1 << r)) out.push(r);
}

/**
 * Fast best-hand score for 5–7 cards, identical to evaluateBestHand(cards).score
 * but without building the 21 five-card combinations. Used by bot simulations.
 */
export function scoreHand(cards: Card[]): number {
  const counts = new Array<number>(15).fill(0);
  const suitMask = [0, 0, 0, 0];
  const suitCount = [0, 0, 0, 0];
  let rankMask = 0;
  for (const c of cards) {
    counts[c.rank]++;
    rankMask |= 1 << c.rank;
    const si = SUIT_INDEX[c.suit];
    suitMask[si] |= 1 << c.rank;
    suitCount[si]++;
  }

  let flushMask = 0;
  for (let si = 0; si < 4; si++) if (suitCount[si] >= 5) flushMask = suitMask[si];
  if (flushMask) {
    const sf = straightHigh(flushMask);
    if (sf) return encode(sf === 14 ? 9 : 8, sf);
  }

  let quad = 0;
  const trips: number[] = [];
  const pairs: number[] = [];
  for (let r = 14; r >= 2; r--) {
    if (counts[r] === 4) quad = r;
    else if (counts[r] === 3) trips.push(r);
    else if (counts[r] === 2) pairs.push(r);
  }

  if (quad) {
    const k: number[] = [];
    topRanks(rankMask & ~(1 << quad), 1, k);
    return encode(7, quad, k[0]);
  }
  if (trips.length > 0 && (trips.length > 1 || pairs.length > 0)) {
    const pair = Math.max(trips[1] ?? 0, pairs[0] ?? 0);
    return encode(6, trips[0], pair);
  }
  if (flushMask) {
    const f: number[] = [];
    topRanks(flushMask, 5, f);
    return encode(5, f[0], f[1], f[2], f[3], f[4]);
  }
  const st = straightHigh(rankMask);
  if (st) return encode(4, st);
  if (trips.length > 0) {
    const k: number[] = [];
    topRanks(rankMask & ~(1 << trips[0]), 2, k);
    return encode(3, trips[0], k[0], k[1]);
  }
  if (pairs.length >= 2) {
    const k: number[] = [];
    topRanks(rankMask & ~(1 << pairs[0]) & ~(1 << pairs[1]), 1, k);
    return encode(2, pairs[0], pairs[1], k[0]);
  }
  if (pairs.length === 1) {
    const k: number[] = [];
    topRanks(rankMask & ~(1 << pairs[0]), 3, k);
    return encode(1, pairs[0], k[0], k[1], k[2]);
  }
  const h: number[] = [];
  topRanks(rankMask, 5, h);
  return encode(0, h[0], h[1], h[2], h[3], h[4]);
}

/** Monte Carlo win probability against `opponents` random hands, ties split. */
export function estimateEquity(
  holeCards: Card[],
  board: Card[],
  opponents: number,
  rand: () => number = Math.random,
): number {
  const opp = Math.max(1, Math.min(8, opponents));
  const known = new Set([...holeCards, ...board].map((c) => c.id));
  const stub = createDeck().filter((c) => !known.has(c.id));
  // ~2400 hand scores per decision: a few milliseconds, low enough noise to act on
  const sims = Math.max(200, Math.floor(2400 / (opp + 1)));
  const need = 5 - board.length + opp * 2;
  let score = 0;

  for (let s = 0; s < sims; s++) {
    // Partial Fisher-Yates: only shuffle the cards we draw
    for (let i = 0; i < need; i++) {
      const j = i + Math.floor(rand() * (stub.length - i));
      const t = stub[i];
      stub[i] = stub[j];
      stub[j] = t;
    }
    const fullBoard = board.concat(stub.slice(0, 5 - board.length));
    const mine = scoreHand(holeCards.concat(fullBoard));
    let ties = 0;
    let lost = false;
    for (let o = 0; o < opp; o++) {
      const at = 5 - board.length + o * 2;
      const theirs = scoreHand([stub[at], stub[at + 1], ...fullBoard]);
      if (theirs > mine) {
        lost = true;
        break;
      }
      if (theirs === mine) ties++;
    }
    if (!lost) score += ties > 0 ? 1 / (ties + 1) : 1;
  }
  return score / sims;
}

function roundTo(value: number, unit: number): number {
  return Math.max(unit, Math.round(value / unit) * unit);
}

export function decideBotAction(input: BotDecisionInput): PlayerActionPayload {
  const rand = input.rand ?? Math.random;
  const { toCall, chips, style, currentHighestBet, minRaiseTo, bigBlind, smallBlind } = input;
  const maxTotal = input.betThisStreet + chips;
  const canRaise = minRaiseTo > currentHighestBet && maxTotal > currentHighestBet;
  const pot = Math.max(input.pot, bigBlind);

  const equity = estimateEquity(input.holeCards, input.board, input.opponents, rand);
  const fair = 1 / (input.opponents + 1);
  // How far ahead of an even share this hand is: 0 = average, 1 = a lock
  const edge = (equity - fair) / (1 - fair);

  const raiseTo = (target: number): PlayerActionPayload => {
    let to = roundTo(target, smallBlind);
    to = Math.max(to, minRaiseTo);
    // Shoving beats leaving a sliver behind
    if (to >= maxTotal * 0.8) return { type: 'allin' };
    return { type: 'raise', raiseTo: to };
  };

  const betSize = (): number => {
    if (input.street === 'preflop') {
      const base = currentHighestBet <= bigBlind ? bigBlind * (2.5 + rand()) : currentHighestBet * (2.6 + rand() * 0.6);
      return base;
    }
    const frac = edge > 0.6 ? 0.7 + rand() * 0.4 : 0.45 + rand() * 0.3;
    return currentHighestBet + Math.max(bigBlind, (pot + toCall) * frac);
  };

  const preflop = input.street === 'preflop';

  if (toCall <= 0) {
    if (canRaise) {
      if (edge > 0.3 + style.tightness && rand() < 0.5 + style.aggression * 0.5) return raiseTo(betSize());
      if (edge > 0.1 && rand() < style.aggression * 0.55) return raiseTo(betSize());
      if (!preflop && input.opponents <= 2 && rand() < style.bluff * 2) return raiseTo(betSize());
    }
    return { type: 'check' };
  }

  const price = toCall / (pot + toCall);
  const commitment = Math.min(1, toCall / Math.max(1, chips));
  // Players still betting are stronger than random hands, and big calls need a cushion
  const needed = price + style.tightness + commitment * 0.08 + (preflop ? 0 : 0.04);
  // Preflop, only continue with hands that beat an average holding
  const playable = !preflop || edge > style.tightness + (toCall > bigBlind ? 0.12 : 0.03);

  if (equity < needed || !playable) {
    // Occasional float with a cheap price
    if (!preflop && price < 0.25 && edge > 0 && rand() < style.bluff) return { type: 'call' };
    return { type: 'fold' };
  }

  if (canRaise && edge > 0.42 + style.tightness && rand() < 0.3 + style.aggression * 0.6) {
    return raiseTo(betSize());
  }
  if (toCall >= chips) return { type: 'allin' };
  return { type: 'call' };
}
