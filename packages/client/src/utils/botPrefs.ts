import { type BotLevel, type BotStylePick, DEFAULT_BOT_PROFILE, isBotLevel, isBotStylePick } from '@poker/shared';

export interface BotPick {
  level: BotLevel;
  style: BotStylePick;
}

const KEY = 'royal_holdem_bot_pick_v1';

/** Last level/style the host chose, so adding several bots in a row is one tap each. */
export function loadBotPick(): BotPick {
  try {
    const raw = localStorage.getItem(KEY);
    if (raw) {
      const p = JSON.parse(raw) as Partial<BotPick>;
      return {
        level: isBotLevel(p.level) ? p.level : DEFAULT_BOT_PROFILE.level,
        style: isBotStylePick(p.style) ? p.style : DEFAULT_BOT_PROFILE.style,
      };
    }
  } catch {
    // storage unavailable
  }
  return { ...DEFAULT_BOT_PROFILE };
}

export function saveBotPick(pick: BotPick): void {
  try {
    localStorage.setItem(KEY, JSON.stringify(pick));
  } catch {
    // storage unavailable
  }
}

/** Badge colour per level, shared by the seat badge and the ledger tag */
export const LEVEL_TONE: Record<BotLevel, string> = {
  easy: 'bg-jade text-ink',
  normal: 'bg-cyan text-ink',
  hard: 'bg-blood text-white',
};
