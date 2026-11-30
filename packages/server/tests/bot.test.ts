import { describe, expect, it } from 'vitest';
import { type RoomConfig, createDeck, evaluateBestHand, parseCard } from '../../shared/src/index.js';
import { PokerRoom } from '../src/engine/PokerRoom.js';
import { decideBotAction, estimateEquity, randomBotStyle, scoreHand } from '../src/engine/bot.js';

const config: RoomConfig = {
  maxPlayers: 6,
  initialChips: 1000,
  smallBlind: 10,
  bigBlind: 20,
  ante: 0,
  turnSeconds: 0,
};

const cards = (...ids: string[]) => ids.map(parseCard);

describe('Bot decisions', () => {
  it('fast scorer matches the shared evaluator exactly', () => {
    const deck = createDeck();
    for (let i = 0; i < 4000; i++) {
      for (let j = deck.length - 1; j > 0; j--) {
        const k = Math.floor(Math.random() * (j + 1));
        [deck[j], deck[k]] = [deck[k], deck[j]];
      }
      const hand = deck.slice(0, 5 + (i % 3));
      expect(scoreHand(hand)).toBe(evaluateBestHand(hand).score);
    }
    // Edge cases: wheel, steel wheel, royal, two trips, three pairs
    for (const ids of [
      ['Ah', '2c', '3d', '4s', '5h', 'Kc', 'Kd'],
      ['Ah', '2h', '3h', '4h', '5h', 'Kc', 'Kd'],
      ['Ah', 'Kh', 'Qh', 'Jh', 'Th', '9h', '2c'],
      ['9h', '9c', '9d', '4s', '4h', '4c', '2c'],
      ['9h', '9c', '4d', '4s', '2h', '2c', 'Ac'],
      ['9h', '9c', '9d', '9s', 'Kh', 'Kc', 'Kd'],
    ]) {
      expect(scoreHand(cards(...ids))).toBe(evaluateBestHand(cards(...ids)).score);
    }
  });

  it('estimates equity sensibly', () => {
    const aces = estimateEquity(cards('As', 'Ah'), [], 1);
    const junk = estimateEquity(cards('7c', '2d'), [], 1);
    expect(aces).toBeGreaterThan(0.75);
    expect(junk).toBeLessThan(0.4);
    // Nut flush on the river is never beaten
    expect(estimateEquity(cards('Ah', 'Kh'), cards('2h', '7h', '9h', 'Jc', '3d'), 3)).toBe(1);
  });

  it('folds trash to a big bet and never folds when checking is free', () => {
    const style = { tightness: 0.02, aggression: 0.5, bluff: 0 };
    const base = {
      board: cards('Ac', 'Kd', 'Qs'),
      street: 'flop' as const,
      opponents: 1,
      chips: 900,
      betThisStreet: 0,
      bigBlind: 20,
      smallBlind: 10,
      style,
    };
    const facingBet = decideBotAction({
      ...base,
      holeCards: cards('7h', '2c'),
      pot: 300,
      toCall: 200,
      currentHighestBet: 200,
      minRaiseTo: 400,
    });
    expect(facingBet.type).toBe('fold');

    for (let i = 0; i < 20; i++) {
      const free = decideBotAction({ ...base, holeCards: cards('7h', '2c'), pot: 100, toCall: 0, currentHighestBet: 0, minRaiseTo: 20 });
      expect(free.type).not.toBe('fold');
    }
  });
});

describe('Bots at the table', () => {
  it('only the host can add bots; bots fill seats and never become host', () => {
    const room = new PokerRoom({ roomCode: '111111', config, onBroadcast: () => {}, botThinkMs: () => 0 });
    const host = room.addPlayer({ name: 'Host', avatarId: 0, isHost: true });
    const guest = room.addPlayer({ name: 'Guest', avatarId: 1 });
    expect(room.addBot(guest.id).ok).toBe(false);
    const added = room.addBot(host.id);
    expect(added.ok).toBe(true);
    expect(room.addBot(host.id, 0).ok).toBe(false); // occupied

    const snap = room.getSnapshotFor(host.id);
    const bot = snap.seats.find((s) => s?.isBot);
    expect(bot).toBeTruthy();
    expect(bot!.chips).toBe(1000);

    // Bots don't count as people keeping the room alive
    expect(room.getPlayerCount()).toBe(2);
    room.leaveRoom(host.id);
    expect(room.getSnapshotFor(guest.id).hostId).toBe(guest.id);
    room.leaveRoom(guest.id);
    expect(room.getPlayerCount()).toBe(0);

    room.destroy();
  });

  it('plays many hands against bots with chips conserved', async () => {
    const room = new PokerRoom({
      roomCode: '222222',
      config,
      onBroadcast: () => {},
      runoutStepMs: 1,
      nextHandDelayMs: 2,
      botThinkMs: () => 0,
    });
    const host = room.addPlayer({ name: 'Host', avatarId: 0, isHost: true });
    for (let i = 0; i < 4; i++) expect(room.addBot(host.id).ok).toBe(true);
    expect(room.startGame(host.id).ok).toBe(true);

    const deadline = Date.now() + 8000;
    while (room.handNumber < 25 && Date.now() < deadline) {
      const snap = room.getSnapshotFor(host.id);
      if (snap.actingSeat === snap.mySeatIndex) {
        const me = snap.seats[snap.mySeatIndex!]!;
        const toCall = snap.currentHighestBet - me.betThisStreet;
        room.handleAction(host.id, { type: toCall > 0 ? 'call' : 'check' });
      }
      await new Promise((r) => setTimeout(r, 1));

      const s = room.getSnapshotFor(host.id);
      const seated = s.seats.filter((p) => p !== null);
      const bought = seated.reduce((a, p) => a + p.totalBuyIn, 0);
      // Mid-hand chips sit in the pot; once settled every chip is back in a stack
      const inPlay = seated.reduce((a, p) => a + p.chips + (s.street === 'showdown' ? 0 : p.totalBetThisHand), 0);
      expect(inPlay).toBe(bought);
    }

    expect(room.handNumber).toBeGreaterThanOrEqual(25);
    room.destroy();
  });

  it('removing an acting bot folds it and the hand moves on', () => {
    const room = new PokerRoom({ roomCode: '333333', config, onBroadcast: () => {}, botThinkMs: () => 60_000 });
    const host = room.addPlayer({ name: 'Host', avatarId: 0, isHost: true });
    room.addBot(host.id);
    room.addBot(host.id);
    room.startGame(host.id);
    // Host is UTG in a 3-handed game: act so a bot is on the clock
    expect(room.handleAction(host.id, { type: 'call' }).ok).toBe(true);
    const snap = room.getSnapshotFor(host.id);
    const acting = snap.seats[snap.actingSeat!]!;
    expect(acting.isBot).toBe(true);
    expect(room.removeBot(host.id, acting.id).ok).toBe(true);
    const after = room.getSnapshotFor(host.id);
    expect(after.seats.some((s) => s?.id === acting.id)).toBe(false);
    expect(after.actingSeat).not.toBe(snap.actingSeat);
    room.destroy();
  });

  it('gives every bot its own style', () => {
    const a = randomBotStyle();
    const b = randomBotStyle();
    expect(a).not.toEqual(b);
  });
});
