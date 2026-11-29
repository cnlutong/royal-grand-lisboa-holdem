import { describe, expect, it } from 'vitest';
import { HandCategory, evaluateBestHand, parseCard } from '../../shared/src/index.js';

const cards = (str: string) => str.trim().split(/\s+/).map(parseCard);

describe('Texas Holdem Hand Evaluator', () => {
  it('identifies Royal Flush vs Straight Flush', () => {
    const royal = evaluateBestHand(cards('As Ks Qs Js Ts 2d 3c'));
    const sf = evaluateBestHand(cards('9h 8h 7h 6h 5h As Kc'));
    expect(royal.category).toBe(HandCategory.RoyalFlush);
    expect(royal.detailName).toBe('皇家同花顺');
    expect(sf.category).toBe(HandCategory.StraightFlush);
    expect(royal.score).toBeGreaterThan(sf.score);
  });

  it('identifies Wheel Straight (A-2-3-4-5) and compares against 6-high Straight', () => {
    const wheel = evaluateBestHand(cards('As 2d 3c 4h 5s Kd Qc'));
    const sixHigh = evaluateBestHand(cards('2s 3d 4c 5h 6s As Kc'));
    expect(wheel.category).toBe(HandCategory.Straight);
    expect(wheel.detailName).toContain('5高');
    expect(sixHigh.score).toBeGreaterThan(wheel.score);
  });

  it('ranks Four of a Kind, Full House, Flush, Straight, Trips, Two Pair, Pair, High Card in strict order', () => {
    const quads = evaluateBestHand(cards('As Ad Ac Ah Ks 2d 3c'));
    const fullHouse = evaluateBestHand(cards('Ks Kd Kc Qh Qs 2d 3c'));
    const flush = evaluateBestHand(cards('As Qs 9s 5s 2s Kd Qc'));
    const straight = evaluateBestHand(cards('Ts Jd Qc Kh As 2d 3c'));
    const trips = evaluateBestHand(cards('Qs Qd Qc 9s 4h 2d 3c'));
    const twoPair = evaluateBestHand(cards('Ks Kd 7c 7s Ah 2d 3c'));
    const onePair = evaluateBestHand(cards('As Ad Ks 9c 4h 2d 3c'));
    const highCard = evaluateBestHand(cards('As Qd Jc 9s 5h 2d 3c'));

    const ordered = [quads, fullHouse, flush, straight, trips, twoPair, onePair, highCard];
    for (let i = 0; i < ordered.length - 1; i++) {
      expect(ordered[i].score).toBeGreaterThan(ordered[i + 1].score);
    }
  });

  it('breaks ties accurately with kickers and recognizes exact board chop', () => {
    const pairA_K = evaluateBestHand(cards('As Kd 9c 4h 2s Ac 7d'));
    const pairA_Q = evaluateBestHand(cards('As Qd 9c 4h 2s Ac 7d'));
    expect(pairA_K.score).toBeGreaterThan(pairA_Q.score);

    const chop1 = evaluateBestHand(cards('2c 3d As Ks Qs Js Ts'));
    const chop2 = evaluateBestHand(cards('4h 5c As Ks Qs Js Ts'));
    expect(chop1.score).toBe(chop2.score);
  });

  it('handles 7-card best five selection when board has two pairs and hole has higher pair', () => {
    // Board: KKQQ2, Hole: AA -> best hand is AA + KK + Q = Two Pair A&K? Wait: AA + KK + Q (Two Pair A&K, Q kicker) beats KK + QQ + A!
    const aaOnBoard = evaluateBestHand(cards('As Ad Kh Kd Qs Qc 2d'));
    expect(aaOnBoard.category).toBe(HandCategory.TwoPair);
    expect(aaOnBoard.tiebreakers).toEqual([14, 13, 12]);
  });
});
