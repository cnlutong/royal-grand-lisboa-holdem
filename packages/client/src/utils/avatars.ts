export interface AvatarPreset {
  id: number;
  label: string;
  symbol: string;
  gradient: string;
  ring: string;
}

export const AVATARS: AvatarPreset[] = [
  { id: 0, label: '黑桃皇冠', symbol: '♛', gradient: 'from-amber-400 via-yellow-600 to-amber-900', ring: 'ring-amber-400/60' },
  { id: 1, label: '翡翠爵士', symbol: '♠', gradient: 'from-emerald-400 via-teal-700 to-slate-900', ring: 'ring-emerald-400/60' },
  { id: 2, label: '绯红骑士', symbol: '♥', gradient: 'from-rose-400 via-red-700 to-rose-950', ring: 'ring-rose-400/60' },
  { id: 3, label: '深蓝宝石', symbol: '♦', gradient: 'from-sky-400 via-blue-700 to-indigo-950', ring: 'ring-sky-400/60' },
  { id: 4, label: '幸运四叶', symbol: '♣', gradient: 'from-lime-400 via-green-700 to-emerald-950', ring: 'ring-lime-400/60' },
  { id: 5, label: '紫金伯爵', symbol: '✦', gradient: 'from-purple-400 via-violet-700 to-slate-950', ring: 'ring-purple-400/60' },
  { id: 6, label: '烈焰狮王', symbol: '🦁', gradient: 'from-orange-400 via-amber-700 to-stone-900', ring: 'ring-orange-400/60' },
  { id: 7, label: '夜枭智者', symbol: '🦉', gradient: 'from-indigo-400 via-slate-700 to-zinc-950', ring: 'ring-indigo-400/60' },
  { id: 8, label: '银月天狼', symbol: '🐺', gradient: 'from-slate-300 via-slate-600 to-slate-950', ring: 'ring-slate-300/60' },
  { id: 9, label: '黄金巨龙', symbol: '🐉', gradient: 'from-yellow-300 via-amber-600 to-red-950', ring: 'ring-yellow-400/60' },
  { id: 10, label: '皇家猎鹰', symbol: '🦅', gradient: 'from-cyan-400 via-cyan-800 to-slate-950', ring: 'ring-cyan-400/60' },
  { id: 11, label: '白金筹码', symbol: '◈', gradient: 'from-zinc-200 via-zinc-500 to-zinc-900', ring: 'ring-zinc-300/60' },
];

export function getAvatar(id: number): AvatarPreset {
  return AVATARS[id] ?? AVATARS[0];
}
