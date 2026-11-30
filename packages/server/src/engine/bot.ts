import {
  BOT_STYLE_IDS,
  type BotLevel,
  type BotProfile,
  type BotStyleId,
  type BotStylePick,
  type Card,
  type PlayerActionPayload,
  type Street,
  createDeck,
} from '@poker/shared';

/**
 * Personal habits layered on top of a style, so two bots of the same style
 * still play like different people.
 */
export type BotQuirk =
  | 'suited' // overvalues suited and connected cards preflop
  | 'pairs' // hates folding a pocket pair
  | 'heroCall' // "you're bluffing": calls down rivers too light
  | 'scared' // folds to big bets more than it should
  | 'bully' // pushes hard when heads-up
  | 'limper' // likes to just call preflop instead of raising
  | 'trapper' // slow-plays big hands
  | 'bigBets' // sizes bets large
  | 'smallBets'; // sizes bets small

export const BOT_QUIRKS: readonly BotQuirk[] = [
  'suited', 'pairs', 'heroCall', 'scared', 'bully', 'limper', 'trapper', 'bigBets', 'smallBets',
];

/** How a bot feels right now; drifts from hand to hand and after big pots. */
export interface BotMood {
  /** Drift in hand selection: > 0 playing looser than usual, < 0 tighter */
  loose: number;
  /** Drift in aggression: > 0 feeling pushy, < 0 passive */
  heat: number;
  /** 0..1 frustration after losing big pots; fades over a few hands */
  tilt: number;
  /** Stack when the last hand started, to see how it went */
  startChips: number | null;
}

/** A bot's resolved tendencies: its style preset (with personal jitter), level, habits and mood. */
export interface BotStyle {
  level: BotLevel;
  styleId: BotStyleId;
  /** Extra equity a bot wants over the price before it continues (tight > 0, loose < 0). */
  tightness: number;
  /** Chance of betting/raising when it has a value hand (0..1). */
  aggression: number;
  /** Chance of betting with air when checked to. */
  bluff: number;
  quirks: BotQuirk[];
  /** How easily big losses get to it (0..1) */
  tiltProne: number;
  /** Speed of play: < 1 quick, > 1 deliberate */
  tempo: number;
  mood: BotMood;
}

export const BOT_NAMES = [
  '阿彪', '肥仔强', '九叔', '大眼仔', '烂命华', '铁头', '黑仔', '豹哥',
  '金牙炳', '花衫明', '刀疤东', '靓仔辉', '老鬼', '十三妹', '细佬', '阿积',
];

const STYLE_PRESETS: Record<BotStyleId, { tightness: number; aggression: number; bluff: number }> = {
  solid: { tightness: 0.04, aggression: 0.62, bluff: 0.07 },
  aggressive: { tightness: -0.03, aggression: 0.85, bluff: 0.14 },
  rock: { tightness: 0.11, aggression: 0.28, bluff: 0.02 },
  station: { tightness: -0.09, aggression: 0.12, bluff: 0.02 },
  maniac: { tightness: -0.12, aggression: 1, bluff: 0.32 },
};

/** Equity budget and judgement per level */
const LEVEL_TUNING: Record<BotLevel, { evals: number; noise: number; blunder: number }> = {
  easy: { evals: 500, noise: 0.16, blunder: 0.12 },
  normal: { evals: 2400, noise: 0.03, blunder: 0.02 },
  hard: { evals: 5000, noise: 0, blunder: 0 },
};

export function resolveBotStyle(pick: BotStylePick, rand: () => number = Math.random): BotStyleId {
  return pick === 'random' ? BOT_STYLE_IDS[Math.floor(rand() * BOT_STYLE_IDS.length)] : pick;
}

export function createBotStyle(
  profile: { level: BotLevel; style: BotStylePick },
  rand: () => number = Math.random,
): BotStyle {
  const styleId = resolveBotStyle(profile.style, rand);
  const base = STYLE_PRESETS[styleId];
  const spread = (n: number, width: number) => n + (rand() * 2 - 1) * width;

  // 0–2 personal habits, never two that contradict each other
  const quirks: BotQuirk[] = [];
  const count = rand() < 0.2 ? 0 : rand() < 0.6 ? 1 : 2;
  while (quirks.length < count) {
    const q = BOT_QUIRKS[Math.floor(rand() * BOT_QUIRKS.length)];
    const clash =
      quirks.includes(q) ||
      (q === 'bigBets' && quirks.includes('smallBets')) ||
      (q === 'smallBets' && quirks.includes('bigBets')) ||
      (q === 'heroCall' && quirks.includes('scared')) ||
      (q === 'scared' && quirks.includes('heroCall'));
    if (!clash) quirks.push(q);
  }

  return {
    level: profile.level,
    styleId,
    tightness: spread(base.tightness, 0.03),
    aggression: clamp01(spread(base.aggression, 0.1)),
    bluff: Math.max(0, spread(base.bluff, 0.03)),
    quirks,
    // Good players keep their cool better
    tiltProne: (0.3 + rand() * 0.7) * (profile.level === 'hard' ? 0.5 : profile.level === 'easy' ? 1.2 : 1),
    tempo: 0.7 + rand() * 0.7,
    mood: { loose: 0, heat: 0, tilt: 0, startChips: null },
  };
}

function clamp01(n: number): number {
  return Math.max(0, Math.min(1, n));
}

/** Roughly normal noise in -1..1 */
function wobble(rand: () => number): number {
  return (rand() + rand() + rand()) / 1.5 - 1;
}

export type BotMoodEvent = 'tilted' | 'calmed' | 'hot' | null;

/**
 * Call once per hand with the bot's current stack, before any rebuy. Moods
 * drift a little every hand; a big loss tilts the bot, a big win fires it up.
 */
export function updateBotMood(
  style: BotStyle,
  chips: number,
  bigBlind: number,
  rand: () => number = Math.random,
): BotMoodEvent {
  const mood = style.mood;
  const net = mood.startChips === null ? 0 : chips - mood.startChips;
  const wasTilted = mood.tilt >= 0.45;

  // Mean-reverting drift: some hands it feels like gambling, some it doesn't
  mood.loose = mood.loose * 0.7 + wobble(rand) * 0.035;
  mood.heat = mood.heat * 0.7 + wobble(rand) * 0.1;
  mood.tilt *= 0.72;

  let event: BotMoodEvent = null;
  const bigPot = 25 * bigBlind;
  if (net <= -bigPot) {
    mood.tilt = Math.min(1, mood.tilt + style.tiltProne * Math.min(1, -net / (60 * bigBlind)) * 0.9);
    if (!wasTilted && mood.tilt >= 0.45) event = 'tilted';
  } else if (net >= bigPot) {
    mood.tilt *= 0.4;
    mood.heat += 0.08;
    if (rand() < 0.35) event = 'hot';
  }
  if (event === null && wasTilted && mood.tilt < 0.45) event = 'calmed';
  mood.startChips = null;
  return event;
}

/** Remember the stack a hand starts with (after rebuys). */
export function markBotHandStart(style: BotStyle, chips: number): void {
  style.mood.startChips = chips;
}

export function profileOf(style: BotStyle): BotProfile {
  return { level: style.level, style: style.styleId };
}

/** Kept for callers that just want "some bot": a normal bot of random style. */
export function randomBotStyle(rand: () => number = Math.random): BotStyle {
  return createBotStyle({ level: 'normal', style: 'random' }, rand);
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
  /** Last to act on this street among players who can still bet */
  inPosition?: boolean;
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
  evalBudget = 2400,
): number {
  const opp = Math.max(1, Math.min(8, opponents));
  const known = new Set([...holeCards, ...board].map((c) => c.id));
  const stub = createDeck().filter((c) => !known.has(c.id));
  // ~2400 hand scores per decision is a few milliseconds and low enough noise to act on
  const sims = Math.max(100, Math.floor(evalBudget / (opp + 1)));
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

/** Equity-free read of two hole cards for preflop habits. */
function holeShape(hole: Card[]): { pair: boolean; suited: boolean; connected: boolean } {
  if (hole.length < 2) return { pair: false, suited: false, connected: false };
  const [a, b] = hole;
  const gap = Math.abs(a.rank - b.rank);
  return { pair: gap === 0, suited: a.suit === b.suit, connected: gap === 1 || gap === 2 || gap === 12 };
}

/** Per-decision wobble in a bot's thresholds: nobody plays the same spot the same way every time. */
const LEVEL_WOBBLE: Record<BotLevel, number> = { easy: 0.06, normal: 0.04, hard: 0.025 };

export function decideBotAction(input: BotDecisionInput): PlayerActionPayload {
  const rand = input.rand ?? Math.random;
  const { toCall, chips, style, currentHighestBet, minRaiseTo, bigBlind, smallBlind } = input;
  const tuning = LEVEL_TUNING[style.level];
  const hard = style.level === 'hard';
  const easy = style.level === 'easy';
  const maxTotal = input.betThisStreet + chips;
  const canRaise = minRaiseTo > currentHighestBet && maxTotal > currentHighestBet;
  const pot = Math.max(input.pot, bigBlind);
  const preflop = input.street === 'preflop';
  const river = input.street === 'river';
  const has = (q: BotQuirk) => style.quirks.includes(q);
  // Good players lean on their habits less
  const habit = hard ? 0.6 : 1;

  // Today's version of this bot: base style, shifted by mood and tilt, plus a little wobble
  const { mood } = style;
  const wob = LEVEL_WOBBLE[style.level];
  const tightness = style.tightness - mood.loose - mood.tilt * 0.08 + wobble(rand) * wob;
  const headsUpBully = has('bully') && input.opponents === 1 ? 0.2 * habit : 0;
  const aggression = clamp01(style.aggression + mood.heat + mood.tilt * 0.3 + headsUpBully + wobble(rand) * wob * 2);
  const bluff = Math.max(0, style.bluff * (1 + mood.tilt * 1.5) + mood.tilt * 0.05 + headsUpBully * 0.3);

  let equity = estimateEquity(input.holeCards, input.board, input.opponents, rand, tuning.evals);
  // Weaker bots misjudge their hands
  equity = clamp01(equity + (rand() * 2 - 1) * tuning.noise);
  // A big bet usually means a strong hand; better players respect that
  if (hard && toCall > 0) equity -= Math.min(0.12, (toCall / pot) * 0.1);
  const fair = 1 / (input.opponents + 1);
  // How far ahead of an even share this hand is: 0 = average, 1 = a lock
  let edge = (equity - fair) / (1 - fair);
  if (preflop) {
    // Hands people fall in love with
    const shape = holeShape(input.holeCards);
    if (has('suited') && (shape.suited || shape.connected)) edge += 0.07 * habit;
    if (has('pairs') && shape.pair) edge += 0.12 * habit;
  }

  const raiseTo = (target: number): PlayerActionPayload => {
    // People bet round numbers more often than not
    const unit = !hard && target > bigBlind * 8 && rand() < 0.5 ? bigBlind * 5 : smallBlind;
    let to = roundTo(target, unit);
    to = Math.max(to, minRaiseTo);
    // Shoving beats leaving a sliver behind
    if (to >= maxTotal * 0.8) return { type: 'allin' };
    return { type: 'raise', raiseTo: to };
  };

  const betSize = (bluffing = false): number => {
    let sizing = 1;
    if (has('bigBets')) sizing *= 1 + 0.3 * habit;
    if (has('smallBets')) sizing *= 1 - 0.3 * habit;
    if (style.styleId === 'maniac') sizing *= 1.3;
    // Tilted players bet bigger
    sizing *= 1 + mood.tilt * 0.4;
    if (preflop) {
      const base =
        currentHighestBet <= bigBlind
          ? bigBlind * (2.5 + rand() + (hard ? Math.max(0, input.opponents - 2) * 0.3 : 0))
          : currentHighestBet * (2.6 + rand() * 0.6);
      return (easy ? base * (0.6 + rand() * 1.2) : base) * (1 + (sizing - 1) * 0.5);
    }
    let frac: number;
    if (easy) frac = 0.25 + rand() * 1.25;
    else if (hard) frac = bluffing ? 0.45 + rand() * 0.15 : edge > 0.7 ? 0.75 + rand() * 0.35 : 0.5 + rand() * 0.2;
    else frac = edge > 0.6 ? 0.7 + rand() * 0.4 : 0.45 + rand() * 0.3;
    return currentHighestBet + Math.max(bigBlind, (pot + toCall) * frac * sizing);
  };

  // Easy bots (and steaming ones) sometimes just click something
  const blunder = tuning.blunder + mood.tilt * 0.04;
  if (blunder > 0 && rand() < blunder) {
    if (toCall <= 0) return canRaise && rand() < 0.5 ? raiseTo(betSize()) : { type: 'check' };
    return rand() < 0.6 ? (toCall >= chips ? { type: 'allin' } : { type: 'call' }) : { type: 'fold' };
  }

  // Short stack relative to the pot: good hands just get it in
  const spr = chips / pot;
  if (hard && !preflop && spr < 1.2 && edge > 0.35 + tightness) {
    return maxTotal > currentHighestBet && (canRaise || toCall >= chips) ? { type: 'allin' } : { type: 'call' };
  }

  if (toCall <= 0) {
    if (canRaise) {
      const monster = edge > 0.8;
      // Slow-play a monster now and then to let others catch up
      const slowPlay = (hard ? 0.3 : 0.1) + (has('trapper') ? 0.35 * habit : 0);
      if (monster && !preflop && !river && rand() < slowPlay) return { type: 'check' };
      if (edge > 0.3 + tightness && rand() < 0.5 + aggression * 0.5) return raiseTo(betSize());
      if (edge > 0.1 && rand() < aggression * 0.55) return raiseTo(betSize());
      const bluffChance = bluff * (hard && input.inPosition ? 3 : 2);
      if (!preflop && input.opponents <= 2 && rand() < bluffChance) return raiseTo(betSize(true));
    }
    return { type: 'check' };
  }

  const price = toCall / (pot + toCall);
  const commitment = Math.min(1, toCall / Math.max(1, chips));
  // Players still betting are stronger than random hands, and big calls need a cushion
  let needed = easy
    ? price + tightness - 0.04
    : price + tightness + commitment * 0.08 + (preflop ? 0 : 0.04);
  if (has('heroCall') && river) needed -= 0.08 * habit;
  if (has('scared') && toCall > pot * 0.6) needed += 0.07 * habit;
  // Preflop, only continue with hands that beat an average holding
  const playable = !preflop || edge > tightness + (toCall > bigBlind ? 0.12 : 0.03) - (easy ? 0.1 : 0);

  if (equity < needed || !playable) {
    // Occasional float with a cheap price
    if (!preflop && price < 0.25 && edge > 0 && rand() < bluff) return { type: 'call' };
    // Good players turn some folds into bluff raises when in position
    if (hard && canRaise && !preflop && input.inPosition && input.opponents === 1 && rand() < bluff * 0.8) {
      return raiseTo(betSize(true) + toCall);
    }
    return { type: 'fold' };
  }

  // Hard bots don't open-limp: raise playable hands or let them go
  const openLimp = preflop && currentHighestBet <= bigBlind && toCall > 0;
  const limps = has('limper') && preflop && !hard;
  const raiseBar = 0.42 + tightness - (hard && openLimp ? 0.3 : 0);
  const raiseChance = (0.3 + aggression * 0.6 + (hard && openLimp ? 0.4 : 0)) * (limps ? 0.45 : 1);
  if (canRaise && edge > raiseBar && rand() < raiseChance) {
    return raiseTo(betSize());
  }
  if (hard && openLimp && edge < 0.2 && rand() < 0.6) return { type: 'fold' };
  if (toCall >= chips) return { type: 'allin' };
  return { type: 'call' };
}
