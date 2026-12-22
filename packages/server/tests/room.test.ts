import { describe, expect, it } from 'vitest';
import type { RoomConfig } from '../../shared/src/index.js';
import { PokerRoom } from '../src/engine/PokerRoom.js';

const baseConfig: RoomConfig = {
  maxPlayers: 6,
  initialChips: 1000,
  smallBlind: 10,
  bigBlind: 20,
  ante: 0,
  turnSeconds: 0,
};

describe('PokerRoom Authoritative Engine', () => {
  it('accepts all eight fighters (莉莎 is 4, 白石 is 5, 浅田美 is 6, 银成文 is 7) and clamps anything else to 0', () => {
    const room = new PokerRoom({ roomCode: '654321', config: baseConfig, onBroadcast: () => {}, runoutStepMs: 10, nextHandDelayMs: 60_000 });
    const p1 = room.addPlayer({ name: 'Seongmun', avatarId: 0, characterId: 7, isHost: true });
    const seatOf = () => room.getSnapshotFor(p1.id).seats.find((s) => s?.id === p1.id)!;
    expect(seatOf().characterId).toBe(7);
    expect(room.setCharacter(p1.id, 8).ok).toBe(true);
    expect(seatOf().characterId).toBe(0);
    expect(room.setCharacter(p1.id, 4).ok).toBe(true);
    expect(seatOf().characterId).toBe(4);
    expect(room.setCharacter(p1.id, 5).ok).toBe(true);
    expect(seatOf().characterId).toBe(5);
    expect(room.setCharacter(p1.id, 6).ok).toBe(true);
    expect(seatOf().characterId).toBe(6);
    expect(room.setCharacter(p1.id, 7).ok).toBe(true);
    expect(seatOf().characterId).toBe(7);
  });

  it('runs a full heads-up hand with correct SB/BB and fold resolution', () => {
    const room = new PokerRoom({
      roomCode: '123456',
      config: baseConfig,
      onBroadcast: () => {},
      runoutStepMs: 10,
      nextHandDelayMs: 60_000,
    });

    const p1 = room.addPlayer({ name: 'Alice', avatarId: 0, isHost: true });
    const p2 = room.addPlayer({ name: 'Bob', avatarId: 1 });

    expect(room.startGame(p1.id).ok).toBe(true);
    const snap1 = room.getSnapshotFor(p1.id);
    expect(snap1.street).toBe('preflop');
    expect(snap1.dealerSeat).toBe(0);
    // In heads-up, Dealer=SB acts first preflop
    expect(snap1.sbSeat).toBe(0);
    expect(snap1.bbSeat).toBe(1);
    expect(snap1.actingSeat).toBe(0);
    // Hole card privacy: p1 sees own cards, not p2's
    expect(snap1.seats[0]?.cards).toHaveLength(2);
    expect(snap1.seats[1]?.cards).toBeNull();

    // Alice raises to 60, Bob folds
    expect(room.handleAction(p1.id, { type: 'raise', raiseTo: 60 }).ok).toBe(true);
    expect(room.handleAction(p2.id, { type: 'fold' }).ok).toBe(true);

    const endSnap = room.getSnapshotFor(p1.id);
    expect(endSnap.street).toBe('showdown');
    // Uncalled 40 returned to Alice, Bob's 20 BB won by Alice => Alice 1020, Bob 980
    expect(endSnap.seats[0]?.chips).toBe(1020);
    expect(endSnap.seats[1]?.chips).toBe(980);
    expect(endSnap.seats[0]?.canShowCards).toBe(true);

    room.destroy();
  });

  it('supports mid-game player join and mid-game chip rebuy cleanly', () => {
    const room = new PokerRoom({
      roomCode: '654321',
      config: baseConfig,
      onBroadcast: () => {},
      runoutStepMs: 10,
      nextHandDelayMs: 60_000,
    });

    const p1 = room.addPlayer({ name: 'Host', avatarId: 0, isHost: true });
    const p2 = room.addPlayer({ name: 'P2', avatarId: 1 });
    room.startGame(p1.id);

    // Mid-hand joiner p3 sits in seat 2 as waiting_next_hand
    const p3 = room.addPlayer({ name: 'LateJoiner', avatarId: 2, buyInAmount: 2500 });
    expect(p3.seatIndex).toBe(2);
    expect(p3.status).toBe('waiting_next_hand');
    expect(p3.chips).toBe(2500);

    // Mid-hand active player p1 buys 500 chips -> queued into pendingRebuy until next hand
    expect(room.buyChips(p1.id, 500).ok).toBe(true);
    expect(p1.pendingRebuy).toBe(500);
    expect(p1.totalBuyIn).toBe(1500);

    // Mid-hand waiting_next_hand player p3 buys 300 chips -> credited immediately
    expect(room.buyChips(p3.id, 300).ok).toBe(true);
    expect(p3.chips).toBe(2800);
    expect(p3.totalBuyIn).toBe(2800);

    // End hand by folding p1
    room.handleAction(p1.id, { type: 'fold' });

    // Start next hand: p1 gets pendingRebuy 500, p3 gets dealt in!
    expect(room.startNextHand()).toBe(true);
    const snap = room.getSnapshotFor(p3.id);
    expect(snap.seats[2]?.status).toBe('active');
    expect(snap.seats[2]?.cards).toHaveLength(2);
    // p1 lost 10 SB in hand 1 (990) + 500 rebuy = 1490 total before posting BB/SB in hand 2
    expect(p1.chips + p1.totalBetThisHand).toBe(1490);

    room.destroy();
  });

  it('plays through Flop, Turn, River and evaluates Showdown deterministically', () => {
    const room = new PokerRoom({
      roomCode: '888888',
      config: baseConfig,
      onBroadcast: () => {},
      runoutStepMs: 10,
      nextHandDelayMs: 60_000,
    });

    const p1 = room.addPlayer({ name: 'A', avatarId: 0, isHost: true });
    const p2 = room.addPlayer({ name: 'B', avatarId: 1 });
    room.startGame(p1.id);

    // Preflop: p1 (SB/D) calls 20, p2 (BB) checks
    expect(room.handleAction(p1.id, { type: 'call' }).ok).toBe(true);
    expect(room.handleAction(p2.id, { type: 'check' }).ok).toBe(true);
    expect(room.street).toBe('flop');
    expect(room.communityCards).toHaveLength(3);

    // Postflop: BB (p2) acts first!
    expect(room.actingSeat).toBe(1);
    expect(room.handleAction(p2.id, { type: 'check' }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'check' }).ok).toBe(true);
    expect(room.street).toBe('turn');
    expect(room.communityCards).toHaveLength(4);

    expect(room.handleAction(p2.id, { type: 'check' }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'check' }).ok).toBe(true);
    expect(room.street).toBe('river');
    expect(room.communityCards).toHaveLength(5);

    expect(room.handleAction(p2.id, { type: 'check' }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'check' }).ok).toBe(true);
    expect(room.street).toBe('showdown');
    expect(room.showdownResults).not.toBeNull();
    expect(p1.chips + p2.chips).toBe(2000);

    room.destroy();
  });

  it('handles 3-way short all-in raise lockout and multi-pot showdown distribution', () => {
    const room = new PokerRoom({
      roomCode: '999999',
      config: { ...baseConfig, initialChips: 1000, smallBlind: 10, bigBlind: 20 },
      onBroadcast: () => {},
      runoutStepMs: 1,
      nextHandDelayMs: 60_000,
    });

    const p1 = room.addPlayer({ name: 'P1', avatarId: 0, buyInAmount: 1000, isHost: true });
    const p2 = room.addPlayer({ name: 'P2', avatarId: 1, buyInAmount: 130 });
    const p3 = room.addPlayer({ name: 'P3', avatarId: 2, buyInAmount: 1000 });

    room.startGame(p1.id);
    // Dealer=0(P1), SB=1(P2), BB=2(P3). Preflop first actor is P1 (UTG/D).
    // P1 raises to 100
    expect(room.handleAction(p1.id, { type: 'raise', raiseTo: 100 }).ok).toBe(true);
    // P2 goes all-in for 130 (short all-in raise: delta 30 < minRaiseIncrement 80!)
    expect(room.handleAction(p2.id, { type: 'allin' }).ok).toBe(true);
    // P3 calls 130
    expect(room.handleAction(p3.id, { type: 'call' }).ok).toBe(true);
    // Now P1 already acted and faces P2's short all-in (+30): P1 CANNOT re-raise!
    const snapForP1 = room.getSnapshotFor(p1.id);
    expect(snapForP1.actingSeat).toBe(0);
    expect(snapForP1.minRaiseTo).toBe(130); // locked out from raising
    expect(room.handleAction(p1.id, { type: 'raise', raiseTo: 300 }).ok).toBe(false);
    // P1 calls the remaining 30
    expect(room.handleAction(p1.id, { type: 'call' }).ok).toBe(true);
    // P1 and P3 are still active -> flop dealt!
    expect(room.street).toBe('flop');
    expect(room.communityCards).toHaveLength(3);

    // P3 bets 200 on flop, P1 calls -> Turn -> River -> Showdown
    expect(room.handleAction(p3.id, { type: 'raise', raiseTo: 200 }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'call' }).ok).toBe(true);
    expect(room.street).toBe('turn');
    expect(room.handleAction(p3.id, { type: 'check' }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'check' }).ok).toBe(true);
    expect(room.street).toBe('river');
    expect(room.handleAction(p3.id, { type: 'check' }).ok).toBe(true);
    expect(room.handleAction(p1.id, { type: 'check' }).ok).toBe(true);

    expect(room.street).toBe('showdown');
    expect(room.showdownResults).toHaveLength(2); // Main pot (390) + Side pot 1 (400)
    expect(p1.chips + p2.chips + p3.chips).toBe(2130);

    room.destroy();
  });
});
