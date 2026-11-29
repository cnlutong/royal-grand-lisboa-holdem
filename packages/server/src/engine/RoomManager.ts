import crypto from 'node:crypto';
import type { RoomConfig } from '@poker/shared';
import { PokerRoom } from './PokerRoom.js';

export class RoomManager {
  private rooms = new Map<string, PokerRoom>();
  private cleanupInterval: ReturnType<typeof setInterval>;

  constructor(private readonly broadcastRoom: (room: PokerRoom) => void) {
    // Periodically clean up completely empty/disconnected rooms after 30 minutes
    this.cleanupInterval = setInterval(() => {
      for (const [code, room] of this.rooms.entries()) {
        if (room.getPlayerCount() === 0) {
          room.destroy();
          this.rooms.delete(code);
        }
      }
    }, 60_000);
  }

  public destroy(): void {
    clearInterval(this.cleanupInterval);
    for (const room of this.rooms.values()) {
      room.destroy();
    }
    this.rooms.clear();
  }

  private generateRoomCode(): string {
    for (let attempt = 0; attempt < 50; attempt++) {
      const code = String(crypto.randomInt(100000, 1000000));
      if (!this.rooms.has(code)) {
        return code;
      }
    }
    throw new Error('Failed to generate unique room code');
  }

  public createRoom(config: RoomConfig): PokerRoom {
    const roomCode = this.generateRoomCode();
    const room = new PokerRoom({
      roomCode,
      config,
      onBroadcast: () => this.broadcastRoom(room),
    });
    this.rooms.set(roomCode, room);
    return room;
  }

  public getRoom(roomCode: string): PokerRoom | undefined {
    return this.rooms.get(roomCode.trim());
  }

  public deleteRoomIfEmpty(roomCode: string): void {
    const room = this.rooms.get(roomCode);
    if (room && room.getPlayerCount() === 0) {
      room.destroy();
      this.rooms.delete(roomCode);
    }
  }
}
