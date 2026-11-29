import { io as createClient, type Socket } from 'socket.io-client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { JoinRoomAck, RoomSnapshot } from '../../shared/src/index.js';
import { createPokerServer } from '../src/index.js';

function waitForState(
  socket: Socket,
  predicate: (snap: RoomSnapshot) => boolean,
  timeoutMs = 3000,
): Promise<RoomSnapshot> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      socket.off('room:state', handler);
      reject(new Error('Timed out waiting for room:state'));
    }, timeoutMs);

    const handler = (snap: RoomSnapshot) => {
      if (predicate(snap)) {
        clearTimeout(timer);
        socket.off('room:state', handler);
        resolve(snap);
      }
    };
    socket.on('room:state', handler);
  });
}

describe('Full Server & Socket.IO Multiplayer Integration', () => {
  let srv: Awaited<ReturnType<typeof createPokerServer>>;
  let baseUrl = '';

  beforeAll(async () => {
    srv = await createPokerServer(0);
    const fastify = await srv.start();
    const addr = fastify.server.address();
    if (!addr || typeof addr === 'string') {
      throw new Error('Unexpected server address');
    }
    baseUrl = `http://127.0.0.1:${addr.port}`;
  });

  afterAll(async () => {
    await srv.close();
  });

  it('serves built client HTML and LAN server-info endpoint', async () => {
    const infoRes = await fetch(`${baseUrl}/api/server-info`);
    expect(infoRes.status).toBe(200);
    const info = (await infoRes.json()) as { urls: string[]; primaryUrl: string };
    expect(info.urls.length).toBeGreaterThan(0);

    const htmlRes = await fetch(`${baseUrl}/`);
    expect(htmlRes.status).toBe(200);
    const html = await htmlRes.text();
    expect(html).toContain('皇家新葡京德普');
  });

  it('supports room creation, room-code join, mid-game chip buy-in, and reconnect', async () => {
    const hostSock = createClient(baseUrl, { transports: ['websocket'] });
    const guestSock = createClient(baseUrl, { transports: ['websocket'] });

    await Promise.all([
      new Promise<void>((res) => hostSock.on('connect', () => res())),
      new Promise<void>((res) => guestSock.on('connect', () => res())),
    ]);

    const createAck = await new Promise<JoinRoomAck>((resolve) => {
      hostSock.emit(
        'room:create',
        {
          playerName: '房主测试',
          avatarId: 0,
          config: {
            maxPlayers: 6,
            initialChips: 3000,
            smallBlind: 10,
            bigBlind: 20,
            ante: 0,
            turnSeconds: 0,
          },
        },
        resolve,
      );
    });

    expect(createAck.ok).toBe(true);
    expect(createAck.roomCode).toMatch(/^\d{6}$/);
    expect(createAck.snapshot?.seats[0]?.chips).toBe(3000);

    const roomCode = createAck.roomCode!;
    const guestJoinPromise = waitForState(
      hostSock,
      (s) => s.seats.filter(Boolean).length === 2,
    );

    const joinAck = await new Promise<JoinRoomAck>((resolve) => {
      guestSock.emit(
        'room:join',
        { roomCode, playerName: '手机玩家2', avatarId: 2 },
        resolve,
      );
    });
    expect(joinAck.ok).toBe(true);
    expect(joinAck.snapshot?.seats[1]?.chips).toBe(3000);
    await guestJoinPromise;

    // Host starts game
    const startAck = await new Promise<{ ok: boolean }>((resolve) => {
      hostSock.emit('room:start', resolve);
    });
    expect(startAck.ok).toBe(true);

    // Guest buys chips mid-hand
    const buyAck = await new Promise<{ ok: boolean }>((resolve) => {
      guestSock.emit('room:buyChips', { amount: 1000 }, resolve);
    });
    expect(buyAck.ok).toBe(true);

    // Host folds -> hand resolves
    const showdownPromise = waitForState(hostSock, (s) => s.street === 'showdown');
    const actAck = await new Promise<{ ok: boolean }>((resolve) => {
      hostSock.emit('game:action', { type: 'fold' }, resolve);
    });
    expect(actAck.ok).toBe(true);
    const showdownSnap = await showdownPromise;
    // Host (SB=10) folded preflop against Guest (BB=20); uncalled 10 returned, won pot = 20
    expect(showdownSnap.showdownResults?.[0]?.potAmount).toBe(20);
    expect(showdownSnap.seats[0]?.chips).toBe(2990);
    expect(showdownSnap.seats[1]?.chips).toBe(3010);

    // Guest reconnects with reconnectToken from a fresh socket
    guestSock.disconnect();
    const guestSock2 = createClient(baseUrl, { transports: ['websocket'] });
    await new Promise<void>((res) => guestSock2.on('connect', () => res()));

    const reconAck = await new Promise<JoinRoomAck>((resolve) => {
      guestSock2.emit(
        'room:reconnect',
        { roomCode, reconnectToken: joinAck.reconnectToken! },
        resolve,
      );
    });
    expect(reconAck.ok).toBe(true);
    expect(reconAck.snapshot?.mySeatIndex).toBe(1);
    expect(reconAck.snapshot?.seats[1]?.totalBuyIn).toBe(4000);

    hostSock.disconnect();
    guestSock2.disconnect();
  });
});
