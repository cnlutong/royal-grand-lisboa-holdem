/** How well a bot plays: reads its hand, sizes bets, uses position. */
export type BotLevel = 'easy' | 'normal' | 'hard';

/** How a bot likes to play. 'random' only exists as a pick; it resolves to a real style. */
export type BotStyleId = 'solid' | 'aggressive' | 'rock' | 'station' | 'maniac';
export type BotStylePick = BotStyleId | 'random';

export interface BotProfile {
  level: BotLevel;
  style: BotStyleId;
}

export const BOT_LEVELS: ReadonlyArray<{ id: BotLevel; label: string; desc: string }> = [
  { id: 'easy', label: '新手', desc: '看不准牌力，乱下注，常犯错' },
  { id: 'normal', label: '普通', desc: '按胜率和底池赔率打，偶尔失误' },
  { id: 'hard', label: '高手', desc: '算得更准，懂位置、读下注、会慢打和诈唬' },
];

export const BOT_STYLES: ReadonlyArray<{ id: BotStylePick; label: string; desc: string }> = [
  { id: 'random', label: '随机', desc: '每个机器人随机一种风格' },
  { id: 'solid', label: '稳健', desc: '入池挑牌，有牌就打' },
  { id: 'aggressive', label: '激进', desc: '玩得多，爱加注施压' },
  { id: 'rock', label: '保守', desc: '只玩强牌，很少主动下注' },
  { id: 'station', label: '跟注站', desc: '什么都跟，很难被吓走' },
  { id: 'maniac', label: '疯子', desc: '疯狂加注和诈唬' },
];

export const BOT_STYLE_IDS: readonly BotStyleId[] = ['solid', 'aggressive', 'rock', 'station', 'maniac'];

export const DEFAULT_BOT_PROFILE: { level: BotLevel; style: BotStylePick } = { level: 'normal', style: 'random' };

export function botLevelLabel(level: BotLevel): string {
  return BOT_LEVELS.find((l) => l.id === level)?.label ?? level;
}

export function botStyleLabel(style: BotStylePick): string {
  return BOT_STYLES.find((s) => s.id === style)?.label ?? style;
}

export function isBotLevel(v: unknown): v is BotLevel {
  return v === 'easy' || v === 'normal' || v === 'hard';
}

export function isBotStylePick(v: unknown): v is BotStylePick {
  return v === 'random' || (BOT_STYLE_IDS as readonly unknown[]).includes(v);
}
