import type { RoomSnapshot, SeatPlayerView } from '@poker/shared';
import { useEffect, useRef } from 'react';
import { sfx } from '../audio/sfxKit.js';
import { DEALER_ID, voice } from '../audio/voice.js';
import { soundEngine } from '../audio/soundEngine.js';
import { A, anchorPoint, anchorRect, type Pt } from '../utils/anchors.js';
import { fmt } from '../utils/format.js';
import { cutIn, cutInDuration, dealer, tierForCategory } from './bridge.js';
import { fx3d } from './fx3d.js';
import { manga, mangaWord } from './manga/bus.js';
import { DEAL_STAGGER, boardRevealDelay, streetForBoardIndex } from './timing.js';

/** Seats that receive cards this hand, in deal order (left of dealer, clockwise). */
export function dealOrder(s: RoomSnapshot): number[] {
  const n = s.seats.length;
  const start = s.dealerSeat ?? 0;
  const out: number[] = [];
  for (let k = 1; k <= n; k++) {
    const i = (start + k) % n;
    const p = s.seats[i];
    if (p && (p.hasCards || p.cards) && p.status !== 'waiting_next_hand' && p.status !== 'busted') out.push(i);
  }
  return out;
}

function othersRevealed(s: RoomSnapshot): boolean {
  if (s.street === 'waiting') return false;
  return s.seats.some((q) => q && q.id !== s.myPlayerId && q.cards && q.status !== 'folded' && !q.hasShownCards);
}

export function isDramatic(s: RoomSnapshot): boolean {
  const runout = s.actingSeat === null && s.street !== 'showdown' && othersRevealed(s);
  return runout || s.totalPot >= s.config.bigBlind * 40;
}

function seatPt(i: number): Pt | null {
  return anchorPoint(A.seat(i));
}

function boardCenter(): Pt | null {
  const a = anchorPoint(A.board(0));
  const b = anchorPoint(A.board(4));
  if (!a || !b) return anchorPoint(A.deck);
  return { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
}

function potPt(): Pt | null {
  return anchorPoint(A.pot) ?? anchorPoint(A.deck);
}

function avatarSize(i: number): number {
  return anchorRect(A.seat(i))?.width ?? 48;
}

export function useTableDirector(s: RoomSnapshot): void {
  const prevRef = useRef<RoomSnapshot | null>(null);
  const timers = useRef<number[]>([]);
  const genRef = useRef(0);
  /** hand number in which the dealer already remarked on the size of the pot */
  const bigPotSaid = useRef(-1);

  useEffect(
    () => () => {
      for (const t of timers.current) clearTimeout(t);
      timers.current = [];
    },
    [],
  );

  useEffect(() => {
    const p = prevRef.current;
    prevRef.current = s;
    if (!p) return;

    const later = (ms: number, fn: () => void) => {
      timers.current.push(window.setTimeout(fn, ms));
      if (timers.current.length > 80) timers.current.splice(0, 40);
    };
    const me = s.mySeatIndex;

    // ── Arrivals & departures: the newcomer says hello, the dealer greets / sees them off ──
    {
      let greeted = false;
      let farewell = false;
      s.seats.forEach((q, i) => {
        const pq = p.seats[i];
        if (q && (!pq || pq.id !== q.id) && q.id !== s.myPlayerId && !greeted) {
          greeted = true;
          const d = voice.play(q.characterId, 'sit', { chance: 0.75, delay: 500, interrupt: false });
          voice.play(DEALER_ID, 'join', { chance: d > 0 ? 0.35 : 0.6, delay: d > 0 ? 500 + d * 1000 + 250 : 400, interrupt: false });
        } else if (!q && pq && pq.id !== p.myPlayerId && !farewell) {
          farewell = true;
          voice.play(DEALER_ID, 'leave', { chance: 0.6, delay: 200, interrupt: false });
        }
      });
    }

    // ── New hand: shuffle & 3D deal ─────────────────────────────
    if (s.handNumber !== p.handNumber) {
      for (const t of timers.current) clearTimeout(t);
      timers.current = [];
      manga.reset();
      cutIn.clear();
      genRef.current++;
    }
    const gen = genRef.current;
    const alive = () => genRef.current === gen;
    if (s.handNumber !== p.handNumber && s.street !== 'waiting') {
      soundEngine.playShuffle();
      const order = dealOrder(s);
      dealer.act('deal');
      voice.play(DEALER_ID, 'deal', { chance: 0.4, delay: 250 });
      const from = dealer.handPoint() ?? anchorPoint(A.deck);
      const targets: Pt[] = [];
      let cardW = 0;
      for (let round = 0; round < 2; round++) {
        for (const i of order) {
          const r = anchorRect(A.cards(i));
          const t = r ? { x: r.left + (r.width * (round ? 3 : 1)) / 4, y: r.top + r.height / 2 } : seatPt(i);
          if (r && i !== me) cardW = Math.max(cardW, r.width / 1.6);
          if (t) targets.push(t);
        }
      }
      if (from && targets.length) {
        later(120, () => fx3d.dealCards(from, targets, { stagger: DEAL_STAGGER, cardW: cardW || undefined }));
        targets.forEach((_, k) => later(120 + k * DEAL_STAGGER * 1000, () => soundEngine.playCardDeal()));
      }
      return;
    }
    if (s.handNumber !== p.handNumber) return;

    // ── Seat actions ────────────────────────────────────────────
    s.seats.forEach((q, i) => {
      const pq = p.seats[i];
      if (!q || !pq || q.id !== pq.id) return;
      const la = q.lastAction;
      const pla = pq.lastAction;
      if (!la || la.handId !== s.handNumber) return;
      if (pla && pla.type === la.type && pla.amount === la.amount && pla.handId === la.handId) return;
      if (la.type === 'sb' || la.type === 'bb' || la.type === 'ante') return;
      const mine = i === me;
      const at = seatPt(i);
      const bet = anchorPoint(A.bet(i));
      const av = avatarSize(i);
      if (!at) return;

      switch (la.type) {
        case 'fold':
          if (!mine) soundEngine.playFold();
          voice.bark(q.characterId, 'fold', 0.4);
          break;
        case 'check':
          if (!mine) soundEngine.playCheck();
          voice.bark(q.characterId, 'check', 0.3);
          manga.emit({ kind: 'sfx', text: mangaWord('check', 'トン'), x: at.x + av * 0.7, y: at.y - av * 0.6, size: Math.max(18, av * 0.4), rotate: 10, tone: 'cyan', duration: 650 });
          break;
        case 'call':
          if (!mine) soundEngine.playChips(2);
          voice.bark(q.characterId, 'call', 0.45);
          if (bet) fx3d.chipsFly(at, bet, { count: 5 });
          break;
        case 'raise': {
          if (!mine) soundEngine.playChips(4);
          if (bet) fx3d.chipsFly(at, bet, { count: 10, intensity: 1 });
          const big = (la.amount ?? 0) >= Math.max(p.totalPot, s.config.bigBlind * 4) * 0.75;
          voice.bark(q.characterId, big ? 'bigraise' : 'raise', big ? 0.9 : 0.7);
          manga.emit({ kind: 'sfx', text: mangaWord('raise', 'ドン'), x: at.x - av * 0.8, y: at.y - av * 0.7, size: Math.max(22, av * 0.5), rotate: -12, tone: 'gold', duration: 850 });
          if (big) {
            voice.play(DEALER_ID, 'bigbet', { chance: 0.4, delay: 900, interrupt: false });
            manga.emit({ kind: 'speedlines', x: at.x, y: at.y, tone: 'gold', duration: 520, density: 0.7 });
            fx3d.impact(at, { tone: 'gold', scale: 0.9 });
            soundEngine.playImpact(0.7);
            manga.shake('s');
          }
          break;
        }
        case 'allin': {
          if (!mine) soundEngine.playAllIn();
          soundEngine.playImpact(1.4);
          later(150, () => soundEngine.playMenacing(1.7));
          manga.emit({ kind: 'impact', mode: 'duo', frames: 3 });
          manga.shake('l');
          manga.emit({ kind: 'speedlines', x: at.x, y: at.y, tone: 'magenta', duration: 1100 });
          dealer.act('gasp');
          voice.play(DEALER_ID, 'allin', { chance: 0.75, delay: cutInDuration('allin', 3) > 0 ? 2300 : 600, interrupt: false });
          if (cutInDuration('allin', 3) === 0) voice.play(q.characterId, 'allin');
          if (cutInDuration('allin', 3) > 0) {
            void cutIn.play({ characterId: q.characterId, kind: 'allin', tier: 3, playerName: q.name, caption: 'ALL IN' });
          } else {
            manga.emit({ kind: 'stamp', text: 'ALL IN!!', sub: q.name, tone: 'magenta', size: 'l', duration: 1500 });
          }
          manga.menace(at.x, at.y, { text: mangaWord('allin', 'ド'), tone: 'magenta', spread: av * 1.3, size: Math.max(26, av * 0.6), count: 3 });
          fx3d.impact(at, { tone: 'red', scale: 1.6 });
          manga.emit({ kind: 'ink', x: at.x + av * 1.4, y: at.y - av * 1.5, size: av * 3, color: '#7a0614' });
          fx3d.menacing(at, { duration: 2.2 });
          if (bet) fx3d.chipsFly(at, bet, { count: 40, tone: 'red', intensity: 3 });
          break;
        }
      }
    });

    // ── Bets swept to the pot ───────────────────────────────────
    if (p.street !== s.street) {
      const pot = potPt();
      let swept = 0;
      p.seats.forEach((pq, i) => {
        const q = s.seats[i];
        if (!pq || pq.betThisStreet <= 0 || (q && q.betThisStreet > 0)) return;
        const from = anchorPoint(A.bet(i));
        if (from && pot) {
          later(60 + swept * 60, () =>
            fx3d.chipsFly(from, pot, {
              count: Math.min(14, 4 + Math.round(pq.betThisStreet / s.config.bigBlind)),
              intensity: pq.betThisStreet >= s.config.bigBlind * 20 ? 2 : 1,
            }),
          );
          swept++;
        }
      });
      if (swept) later(80, () => soundEngine.playChips(3));
    }

    // ── "开牌" moment: hole cards turned over before showdown (all-in runout) ──
    const openNow = othersRevealed(s) && !othersRevealed(p) && s.street !== 'showdown';
    if (openNow) showdownOpen(s, later);

    // ── Board reveals with suspense ─────────────────────────────
    if (s.communityCards.length > p.communityCards.length) {
      dealer.act('reveal');
      {
        const st = streetForBoardIndex(s.communityCards.length - 1);
        const bigPot = s.totalPot >= s.config.bigBlind * 40 && bigPotSaid.current !== s.handNumber;
        if (openNow) {
          // the showdown call takes the dealer's voice
        } else if (bigPot && st !== 'river') {
          bigPotSaid.current = s.handNumber;
          voice.play(DEALER_ID, 'bigpot', { chance: 0.8, interrupt: false });
        } else voice.play(DEALER_ID, st, { chance: st === 'flop' ? 0.55 : st === 'turn' ? 0.45 : 0.85, interrupt: false });
      }
      const dramatic = isDramatic(s);
      const center = boardCenter();
      for (let i = p.communityCards.length; i < s.communityCards.length; i++) {
        const street = streetForBoardIndex(i);
        const delay = boardRevealDelay(street, street === 'flop' ? i : 0, dramatic);
        const cardPt = () => anchorPoint(A.board(i));

        if (street !== 'flop' || (dramatic && i === 0)) {
          const c = cardPt() ?? center;
          if (c) {
            const spread = (anchorRect(A.board(0))?.width ?? 60) * 1.4;
            if (street === 'river' || dramatic) {
              manga.menace(c.x, c.y, { text: mangaWord('rumble', 'ゴ'), tone: 'crimson', spread, size: Math.max(28, spread * 0.42), duration: delay + 200 });
              fx3d.menacing(c, { duration: delay / 1000 + 0.3 });
            } else {
              manga.emit({ kind: 'sfx', text: mangaWord('menace', 'ゴゴゴ'), x: c.x + spread * 0.9, y: c.y - spread * 0.55, rotate: 12, size: Math.max(24, spread * 0.36), tone: 'crimson', duration: delay + 150 });
            }
            soundEngine.playMenacing(delay / 1000 + 0.15);
            if (street === 'river' && dramatic) {
              manga.emit({ kind: 'speedlines', x: c.x, y: c.y, tone: 'crimson', duration: delay, density: 0.8 });
            }
          }
        }

        later(delay + 30, () => {
          const c = cardPt();
          if (!c) return;
          const tone = street === 'river' ? 'magenta' : street === 'turn' ? 'cyan' : 'gold';
          fx3d.revealBurst(c, { tone });
          if (street === 'flop') {
            soundEngine.playCardFlip();
            if (i === 0) soundEngine.playReveal(false);
            return;
          }
          soundEngine.playReveal(true);
          soundEngine.playImpact(street === 'river' ? 1.1 : 0.7);
          fx3d.impact(c, { tone, scale: street === 'river' ? 1.3 : 1 });
          const av = anchorRect(A.board(i))?.width ?? 60;
          manga.emit({ kind: 'sfx', text: mangaWord('reveal', 'ドン!'), x: c.x, y: c.y - av * 1.25, size: Math.max(26, av * 0.55), rotate: -8, tone: 'gold', duration: 800 });
          manga.shake(street === 'river' && dramatic ? 'l' : 's');
          if (street === 'river') manga.emit({ kind: 'ink', x: c.x + av * 1.3, y: c.y - av * 1.1, size: av * 2.2, color: '#0a0506' });
          if (street === 'river' && dramatic) manga.emit({ kind: 'impact', mode: 'invert', frames: 2 });
        });
      }
    }

    // ── Showdown & settlement ───────────────────────────────────
    if (s.street === 'showdown' && p.street !== 'showdown' && s.showdownResults && s.showdownResults.length) {
      settle(s, p, later, alive);
    }

    // ── My turn ─────────────────────────────────────────────────
    const myTurn = me !== null && s.actingSeat === me;
    const wasMyTurn = p.mySeatIndex !== null && p.actingSeat === p.mySeatIndex;
    if (myTurn && !wasMyTurn) {
      soundEngine.playTurnAlert();
      voice.play(DEALER_ID, 'yourturn', { chance: 0.3, delay: 200, interrupt: false });
      const mine = me !== null ? s.seats[me] : null;
      const toCall = mine ? Math.max(0, s.currentHighestBet - mine.betThisStreet) : 0;
      // Facing a heavy bet: the room murmurs (ざわ…ざわ…)
      if (mine && toCall >= Math.max(s.config.bigBlind * 10, s.totalPot * 0.45)) {
        const at = seatPt(me!);
        if (at) {
          const av = avatarSize(me!);
          manga.emit({ kind: 'sfx', text: mangaWord('murmur', 'ざわ…'), x: at.x - av * 1.6, y: at.y - av * 1.4, size: Math.max(24, av * 0.5), rotate: -10, tone: 'white', duration: 1900 });
          later(350, () =>
            manga.emit({ kind: 'sfx', text: mangaWord('murmur', 'ざわ…'), x: at.x + av * 1.9, y: at.y - av * 1.7, size: Math.max(22, av * 0.44), rotate: 8, tone: 'white', duration: 1700 }),
          );
          soundEngine.playMenacing(1.2);
          sfx.zawa();
          voice.play(mine.characterId, 'think', { chance: 0.6, delay: 700, interrupt: false });
        }
      }
    }
  }, [s]);
}

type Later = (ms: number, fn: () => void) => void;

function showdownOpen(s: RoomSnapshot, later: Later): void {
  soundEngine.playImpact(1.5);
  soundEngine.playStamp();
  later(200, () => soundEngine.playMenacing(1.8));
  manga.emit({ kind: 'impact', mode: 'invert', frames: 3 });
  manga.shake('l');
  manga.emit({ kind: 'speedlines', tone: 'white', duration: 1100 });
  dealer.act('announce');
  voice.play(DEALER_ID, 'showdown', { delay: 120 });
  if (cutInDuration('dealer', 1) > 0) {
    void cutIn.play({ characterId: 99, kind: 'dealer', tier: 1, playerName: '', caption: '开牌！' });
  } else {
    manga.emit({ kind: 'stamp', text: 'SHOWDOWN!!', sub: '开 牌', tone: 'gold', size: 'xl', duration: 1300 });
  }
  const shown = s.seats.filter((q) => q && q.cards && q.status !== 'folded').length;
  s.seats.forEach((q, i) => {
    if (!q || !q.cards || q.status === 'folded') return;
    const at = seatPt(i);
    if (!at) return;
    const av = avatarSize(i);
    later(250, () => {
      fx3d.menacing(at, { duration: 2 });
      manga.menace(at.x, at.y, {
        text: mangaWord('rumble', 'ゴ'),
        tone: 'crimson',
        spread: av * 1.25,
        size: Math.max(24, av * 0.55),
        duration: 1700,
        count: shown > 2 ? 1 : 2,
      });
    });
  });
}

function settle(s: RoomSnapshot, p: RoomSnapshot, later: Later, alive: () => boolean): void {
  const results = s.showdownResults ?? [];
  const me = s.mySeatIndex;
  const myId = s.myPlayerId;
  const revealed = results.some((r) => r.winners.some((w) => w.hand));
  const bb = s.config.bigBlind;
  const potTotal = results.reduce((a, r) => a + r.potAmount, 0);

  let base = 250;
  if (revealed && !othersRevealed(p)) {
    showdownOpen(s, later);
    base = 1250;
  }

  const main = results[0]?.winners[0];
  const mainSeat = main ? s.seats[main.seatIndex] : null;
  const iWon = results.some((r) => r.winners.some((w) => w.playerId === myId));
  const mySeat: SeatPlayerView | null = me !== null ? s.seats[me] : null;
  const iLost =
    !iWon && revealed && mySeat !== null && mySeat.status !== 'folded' && Boolean(mySeat.cards) && me !== null;
  const intensity: 1 | 2 | 3 = potTotal < bb * 15 ? 1 : potTotal < bb * 50 ? 2 : 3;
  const tier = revealed && main?.hand ? tierForCategory(main.hand.category) : 1;
  let stealLen = 0;
  const won = results.reduce((a, r) => a + r.winners.filter((w) => w.playerId === myId).reduce((x, w) => x + w.amount, 0), 0);

  // 1 · Spotlight the winner and run their character cut-in
  later(base, () => {
    if (!main) return;
    const at = seatPt(main.seatIndex);
    if (at) manga.emit({ kind: 'spot', x: at.x, y: at.y, r: avatarSize(main.seatIndex) * 2.2, duration: 1700 });
    const useCutIn = revealed && main.hand && cutInDuration('win', tier) > 0;
    if (useCutIn) {
      soundEngine.playStamp();
      if (tier >= 3) {
        soundEngine.playImpact(1.3);
        manga.shake('l');
      }
      cutIn
        .play({
          characterId: mainSeat?.characterId ?? 0,
          kind: 'win',
          tier,
          playerName: main.playerName,
          caption: main.hand!.categoryName,
          amount: main.amount,
        })
        .then(() => {
          if (alive()) moneyPhase();
        });
    } else {
      if (revealed && main.hand) {
        const cat = main.hand.category;
        soundEngine.playStamp();
        manga.emit({
          kind: 'stamp',
          text: main.hand.categoryName,
          sub: main.playerName,
          tone: cat >= 6 ? 'magenta' : 'gold',
          size: cat >= 4 ? 'xl' : cat >= 2 ? 'l' : 'm',
          duration: 1400,
        });
        later(900, moneyPhase);
      } else {
        // nobody called: the winner gloats about taking it uncontested
        stealLen = voice.play(mainSeat?.characterId ?? 0, 'steal', { chance: 0.55, delay: 200, interrupt: false });
        later(150, moneyPhase);
      }
    }
  });

  // 2 · Money: pot streams to winners, then the hero's jackpot moment
  function moneyPhase(): void {
    let k = 0;
    for (const r of results) {
      for (const w of r.winners) {
        const wInt: 1 | 2 | 3 = w.amount < bb * 15 ? 1 : w.amount < bb * 50 ? 2 : 3;
        later(k * 240, () => {
          const pot = potPt();
          const at = seatPt(w.seatIndex);
          if (!at) return;
          if (pot) fx3d.chipsFly(pot, at, { count: 20, intensity: wInt });
          soundEngine.playChips(6);
          later(520, () => {
            fx3d.coinFountain(at, { intensity: w.playerId === myId ? wInt : (Math.min(2, wInt) as 1 | 2) });
            soundEngine.playCoins(10);
          });
        });
        k++;
      }
    }
    dealer.act(iWon && intensity === 1 ? 'wink' : 'celebrate');
    if (iWon && intensity === 1) later(200, () => sfx.bell());
    else later(250, () => sfx.dealerClap());
    const split = results.some((r) => r.winners.length > 1);
    if (split) voice.play(DEALER_ID, 'split', { delay: 300, interrupt: false });
    else if (!revealed) {
      if (iWon || Math.random() < 0.3)
        voice.play(DEALER_ID, 'uncontested', { delay: stealLen > 0 ? 50 + stealLen * 1000 + 250 : 500, interrupt: false });
    } else if (iWon && !(intensity === 3 || tier >= 3)) voice.play(DEALER_ID, intensity === 1 ? 'wink' : 'win', { delay: 700, interrupt: false });

    if (iWon && me !== null) {
      later(520, () => {
        const at = seatPt(me);
        if (!at) return;
        const av = avatarSize(me);
        fx3d.winAura(at, { tone: 'gold', duration: 3 });
        fx3d.jackpotBurst(at, { intensity });
        if (intensity >= 2) fx3d.moneyRain({ intensity: intensity === 3 ? 3 : 2 });
        if (intensity >= 2) {
          manga.emit({ kind: 'impact', mode: 'duo', frames: 2 });
          manga.shake('l');
          soundEngine.playJackpot();
        } else {
          soundEngine.playWin(false);
        }
        manga.emit({ kind: 'speedlines', x: at.x, y: at.y, tone: 'gold', duration: 1300 });
        manga.menace(at.x, at.y, { text: mangaWord('allin', 'ド'), tone: 'gold', spread: av * 1.35, size: Math.max(28, av * 0.62), duration: 2000, count: 3 });
        manga.emit({
          kind: 'count',
          amount: won,
          label: intensity === 3 ? '大 满 贯' : '赢',
          y: window.innerHeight * 0.36,
          duration: 2600,
        });
      });
      // The house congratulates big winners
      if (intensity === 3 || tier >= 3) {
        later(1700, () => {
          if (!alive()) return;
          sfx.fortune();
          voice.play(DEALER_ID, 'fortune', { delay: 150 });
          if (cutInDuration('dealer', 1) > 0) void cutIn.play({ characterId: 99, kind: 'dealer', tier: 1, playerName: '', caption: '恭喜发财' });
        });
      }
    } else if (iLost && me !== null) {
      later(300, () => {
        const at = seatPt(me);
        if (at) fx3d.shatter(at, { tone: 'purple' });
        soundEngine.playLose();
        manga.shake('s');
        const busted = (mySeat?.chips ?? 0) === 0 && (mySeat?.pendingRebuy ?? 0) === 0;
        const d = voice.play(mySeat?.characterId ?? 0, busted ? 'bust' : 'lose', { delay: 450 });
        voice.play(DEALER_ID, 'consolation', { chance: 0.6, delay: 450 + Math.max(1.2, d) * 1000 + 300, interrupt: false });
        later(260, () => manga.emit({ kind: 'freeze', text: busted ? '再起不能' : undefined, duration: 2600 }));
      });
    } else if (main && intensity >= 2) {
      // Someone else scooped a big pot: a lighter shower on their seat
      later(600, () => {
        const at = seatPt(main.seatIndex);
        if (at) fx3d.jackpotBurst(at, { intensity: 1 });
      });
    }
  }
}
