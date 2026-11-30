import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import cors from '@fastify/cors';
import fastifyStatic from '@fastify/static';
import type {
  ActionAck,
  AddBotPayload,
  ConfigureBotPayload,
  BuyChipsPayload,
  CreateRoomPayload,
  JoinRoomAck,
  JoinRoomPayload,
  PlayerActionPayload,
  ReconnectPayload,
  RemoveBotPayload,
  ServerInfoResponse,
  SetCharacterPayload,
  SitDownPayload,
} from '@poker/shared';
import Fastify from 'fastify';
import QRCode from 'qrcode';
import { Server, type Socket } from 'socket.io';
import type { PokerRoom } from './engine/PokerRoom.js';
import { RoomManager } from './engine/RoomManager.js';
import { buildLanUrls } from './network.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT ?? 3000);

interface SocketSession {
  roomCode: string;
  playerId: string;
}

export async function createPokerServer(port = PORT) {
  const fastify = Fastify({ logger: false });
  await fastify.register(cors, { origin: true });

  const clientDistDir = path.resolve(__dirname, '../../client/dist');
  const hasBuiltClient = fs.existsSync(path.join(clientDistDir, 'index.html'));

  if (hasBuiltClient) {
    await fastify.register(fastifyStatic, {
      root: clientDistDir,
      prefix: '/',
    });
  }

  fastify.get('/api/health', async () => ({ ok: true }));

  fastify.get('/api/server-info', async (request): Promise<ServerInfoResponse> => {
    const { urls, primaryUrl } = buildLanUrls(port);
    // If client accessed via a specific host header (like LAN IP), prefer that when non-localhost
    const hostHeader = request.headers.host;
    let effectivePrimary = primaryUrl;
    if (hostHeader && !hostHeader.startsWith('localhost') && !hostHeader.startsWith('127.0.0.1')) {
      effectivePrimary = `http://${hostHeader}`;
    }
    return {
      port,
      urls,
      primaryUrl: effectivePrimary,
    };
  });

  if (hasBuiltClient) {
    fastify.setNotFoundHandler(async (_request, reply) => {
      return reply.sendFile('index.html');
    });
  }

  const io = new Server(fastify.server, {
    cors: { origin: '*' },
    pingInterval: 10000,
    pingTimeout: 20000,
  });

  const socketSessions = new Map<string, SocketSession>();
  const playerSockets = new Map<string, Socket>();

  const broadcastRoom = (room: PokerRoom) => {
    for (const [socketId, session] of socketSessions.entries()) {
      if (session.roomCode !== room.roomCode) continue;
      const sock = io.sockets.sockets.get(socketId);
      if (!sock) continue;
      sock.emit('room:state', room.getSnapshotFor(session.playerId));
    }
  };

  const roomManager = new RoomManager(broadcastRoom);

  const bindSocketToPlayer = (socket: Socket, roomCode: string, playerId: string) => {
    // Disconnect previous socket for same player if reconnecting from refreshed tab
    const prevSocket = playerSockets.get(playerId);
    if (prevSocket && prevSocket.id !== socket.id) {
      socketSessions.delete(prevSocket.id);
      prevSocket.leave(roomCode);
    }
    socketSessions.set(socket.id, { roomCode, playerId });
    playerSockets.set(playerId, socket);
    socket.join(roomCode);
  };

  io.on('connection', (socket) => {
    socket.on('room:create', (payload: CreateRoomPayload, ack?: (res: JoinRoomAck) => void) => {
      try {
        const room = roomManager.createRoom(payload.config);
        const host = room.addPlayer({
          name: payload.playerName,
          avatarId: payload.avatarId,
          characterId: payload.characterId,
          seatIndex: 0,
          buyInAmount: room.config.initialChips,
          isHost: true,
        });
        const botCount = Math.max(0, Math.min(room.config.maxPlayers - 1, Math.floor(Number(payload.bots) || 0)));
        const profile = { level: payload.botLevel, style: payload.botStyle };
        for (let i = 0; i < botCount; i++) room.addBot(host.id, undefined, profile);
        bindSocketToPlayer(socket, room.roomCode, host.id);
        ack?.({
          ok: true,
          roomCode: room.roomCode,
          playerId: host.id,
          reconnectToken: host.reconnectToken,
          snapshot: room.getSnapshotFor(host.id),
        });
      } catch (err) {
        ack?.({ ok: false, error: err instanceof Error ? err.message : '创建房间失败' });
      }
    });

    socket.on('room:join', (payload: JoinRoomPayload, ack?: (res: JoinRoomAck) => void) => {
      const room = roomManager.getRoom(payload.roomCode);
      if (!room) {
        ack?.({ ok: false, error: '房间号不存在或已关闭' });
        return;
      }

      if (payload.reconnectToken) {
        const existing = room.reconnectPlayer(payload.reconnectToken);
        if (existing) {
          bindSocketToPlayer(socket, room.roomCode, existing.id);
          ack?.({
            ok: true,
            roomCode: room.roomCode,
            playerId: existing.id,
            reconnectToken: existing.reconnectToken,
            snapshot: room.getSnapshotFor(existing.id),
          });
          return;
        }
      }

      const player = room.addPlayer({
        name: payload.playerName,
        avatarId: payload.avatarId,
        characterId: payload.characterId,
        seatIndex: payload.seatIndex,
        buyInAmount: payload.buyInAmount ?? room.config.initialChips,
      });

      bindSocketToPlayer(socket, room.roomCode, player.id);
      ack?.({
        ok: true,
        roomCode: room.roomCode,
        playerId: player.id,
        reconnectToken: player.reconnectToken,
        snapshot: room.getSnapshotFor(player.id),
      });
    });

    socket.on('room:reconnect', (payload: ReconnectPayload, ack?: (res: JoinRoomAck) => void) => {
      const room = roomManager.getRoom(payload.roomCode);
      if (!room) {
        ack?.({ ok: false, error: '房间不存在' });
        return;
      }
      const existing = room.reconnectPlayer(payload.reconnectToken);
      if (!existing) {
        ack?.({ ok: false, error: '重连凭证已失效' });
        return;
      }
      bindSocketToPlayer(socket, room.roomCode, existing.id);
      ack?.({
        ok: true,
        roomCode: room.roomCode,
        playerId: existing.id,
        reconnectToken: existing.reconnectToken,
        snapshot: room.getSnapshotFor(existing.id),
      });
    });

    socket.on('room:start', (ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.startGame(session.playerId));
    });

    socket.on('room:sit', (payload: SitDownPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.sitDown(session.playerId, payload.seatIndex, payload.buyInAmount));
    });

    socket.on('room:stand', (ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.standUp(session.playerId));
    });

    socket.on('room:buyChips', (payload: BuyChipsPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.buyChips(session.playerId, payload.amount));
    });

    socket.on('room:setCharacter', (payload: SetCharacterPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.setCharacter(session.playerId, payload?.characterId));
    });

    socket.on('room:addBot', (payload: AddBotPayload | undefined, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      const seat = payload?.seatIndex;
      const { ok, error } = room.addBot(session.playerId, typeof seat === 'number' ? seat : undefined, {
        level: payload?.level,
        style: payload?.style,
      });
      ack?.({ ok, error });
    });

    socket.on('room:configureBot', (payload: ConfigureBotPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.configureBot(session.playerId, String(payload?.playerId ?? ''), payload ?? {}));
    });

    socket.on('room:removeBot', (payload: RemoveBotPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.removeBot(session.playerId, String(payload?.playerId ?? '')));
    });

    socket.on('room:showCards', (ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.showCards(session.playerId));
    });

    socket.on('room:leave', (ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: true });
      const room = roomManager.getRoom(session.roomCode);
      if (room) {
        room.leaveRoom(session.playerId);
        roomManager.deleteRoomIfEmpty(session.roomCode);
      }
      socketSessions.delete(socket.id);
      playerSockets.delete(session.playerId);
      socket.leave(session.roomCode);
      ack?.({ ok: true });
    });

    socket.on('game:action', (payload: PlayerActionPayload, ack?: (res: ActionAck) => void) => {
      const session = socketSessions.get(socket.id);
      if (!session) return ack?.({ ok: false, error: '未加入房间' });
      const room = roomManager.getRoom(session.roomCode);
      if (!room) return ack?.({ ok: false, error: '房间不存在' });
      ack?.(room.handleAction(session.playerId, payload));
    });

    socket.on('disconnect', () => {
      const session = socketSessions.get(socket.id);
      if (!session) return;
      socketSessions.delete(socket.id);
      if (playerSockets.get(session.playerId)?.id === socket.id) {
        playerSockets.delete(session.playerId);
      }
      const room = roomManager.getRoom(session.roomCode);
      if (room) {
        room.setPlayerDisconnected(session.playerId);
      }
    });
  });

  return {
    fastify,
    io,
    roomManager,
    start: async () => {
      await fastify.listen({ port, host: '0.0.0.0' });
      return fastify;
    },
    close: async () => {
      roomManager.destroy();
      io.close();
      await fastify.close();
    },
  };
}

// Run directly when executed as entrypoint
const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  createPokerServer(PORT).then(async (srv) => {
    await srv.start();
    const { urls, primaryUrl } = buildLanUrls(PORT);
    console.log('\n======================================================');
    console.log('  ♠ ♥  皇家新葡京德普已启动 (LAN Texas Hold\'em)  ♦ ♣');
    console.log('======================================================');
    console.log(`  本机访问:   http://localhost:${PORT}`);
    for (const url of urls) {
      console.log(`  局域网直连: ${url}`);
    }
    console.log('------------------------------------------------------');
    try {
      const asciiQr = await QRCode.toString(primaryUrl, { type: 'terminal', small: true });
      console.log('  手机扫描下方二维码即可直接进入游戏:');
      console.log(asciiQr);
    } catch {
      // ignore QR terminal print errors
    }
    console.log('======================================================\n');
  });
}
