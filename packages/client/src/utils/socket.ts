import { io, type Socket } from 'socket.io-client';

let socketInstance: Socket | null = null;

export function getSocket(): Socket {
  if (!socketInstance) {
    socketInstance = io({
      autoConnect: true,
      reconnection: true,
      reconnectionAttempts: Infinity,
      reconnectionDelay: 600,
      reconnectionDelayMax: 3000,
    });
  }
  return socketInstance;
}

export interface StoredSession {
  roomCode: string;
  playerId: string;
  reconnectToken: string;
  playerName: string;
  avatarId: number;
}

const SESSION_KEY = 'royal_holdem_session_v1';
const PROFILE_KEY = 'royal_holdem_profile_v1';

export function saveSession(session: StoredSession): void {
  try {
    localStorage.setItem(SESSION_KEY, JSON.stringify(session));
  } catch {
    // ignore storage errors
  }
}

export function loadSession(): StoredSession | null {
  try {
    const raw = localStorage.getItem(SESSION_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as StoredSession;
  } catch {
    return null;
  }
}

export function clearSession(): void {
  try {
    localStorage.removeItem(SESSION_KEY);
  } catch {
    // ignore
  }
}

export function saveProfile(playerName: string, avatarId: number, characterId = 0): void {
  try {
    localStorage.setItem(PROFILE_KEY, JSON.stringify({ playerName, avatarId, characterId }));
  } catch {
    // ignore
  }
}

export function loadProfile(): { playerName: string; avatarId: number; characterId: number } {
  try {
    const raw = localStorage.getItem(PROFILE_KEY);
    if (raw) {
      const p = JSON.parse(raw) as { playerName?: string; avatarId?: number; characterId?: number };
      return { playerName: p.playerName ?? '', avatarId: p.avatarId ?? 0, characterId: p.characterId ?? 0 };
    }
  } catch {
    // ignore
  }
  return { playerName: '', avatarId: Math.floor(Math.random() * 12), characterId: Math.floor(Math.random() * 5) };
}
