import type { RoomConfig, ServerInfoResponse } from '@poker/shared';
import { Crown, DoorOpen, QrCode, ShieldCheck, Smartphone, Sparkles, Users } from 'lucide-react';
import { useState } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { AVATARS } from '../utils/avatars.js';
import type { StoredSession } from '../utils/socket.js';

interface LobbyViewProps {
  initialRoomCode: string;
  initialName: string;
  initialAvatar: number;
  recentSession: StoredSession | null;
  serverInfo: ServerInfoResponse | null;
  errorMsg: string | null;
  busy: boolean;
  onCreateRoom: (playerName: string, avatarId: number, config: RoomConfig) => void;
  onJoinRoom: (roomCode: string, playerName: string, avatarId: number) => void;
  onResumeSession: (session: StoredSession) => void;
}

const CHIP_PRESETS = [1000, 2000, 5000, 10000];
const BLIND_PRESETS = [
  { label: '5 / 10', sb: 5, bb: 10 },
  { label: '10 / 20', sb: 10, bb: 20 },
  { label: '25 / 50', sb: 25, bb: 50 },
  { label: '50 / 100', sb: 50, bb: 100 },
];
const TIMER_OPTIONS = [
  { label: '不限时', value: 0 },
  { label: '20 秒', value: 20 },
  { label: '30 秒', value: 30 },
  { label: '45 秒', value: 45 },
  { label: '60 秒', value: 60 },
];

export function LobbyView({
  initialRoomCode,
  initialName,
  initialAvatar,
  recentSession,
  serverInfo,
  errorMsg,
  busy,
  onCreateRoom,
  onJoinRoom,
  onResumeSession,
}: LobbyViewProps) {
  const [tab, setTab] = useState<'join' | 'create'>(initialRoomCode ? 'join' : 'create');
  const [playerName, setPlayerName] = useState(initialName || '玩家');
  const [avatarId, setAvatarId] = useState(initialAvatar);
  const [roomCode, setRoomCode] = useState(initialRoomCode);

  const [initialChips, setInitialChips] = useState(2000);
  const [blindIdx, setBlindIdx] = useState(1);
  const [ante, setAnte] = useState(0);
  const [maxPlayers, setMaxPlayers] = useState(9);
  const [turnSeconds, setTurnSeconds] = useState(30);

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    soundEngine.unlock();
    soundEngine.playChips(2);
    if (tab === 'create') {
      const blinds = BLIND_PRESETS[blindIdx] ?? BLIND_PRESETS[1];
      onCreateRoom(playerName.trim() || '房主', avatarId, {
        maxPlayers,
        initialChips: Math.max(blinds.bb * 5, initialChips),
        smallBlind: blinds.sb,
        bigBlind: blinds.bb,
        ante,
        turnSeconds,
      });
    } else {
      onJoinRoom(roomCode.trim(), playerName.trim() || '玩家', avatarId);
    }
  };

  return (
    <div className="casino-ambient relative flex h-[100dvh] w-full flex-col overflow-y-auto px-4 py-5 sm:px-8 sm:py-8">
      {/* Subtle Ambient Glow */}
      <div className="pointer-events-none fixed inset-0 overflow-hidden">
        <div className="absolute -top-24 left-1/2 h-72 w-[540px] -translate-x-1/2 rounded-full bg-emerald-600/15 blur-[120px]" />
        <div className="absolute right-0 bottom-0 h-64 w-64 rounded-full bg-amber-500/10 blur-[100px]" />
      </div>

      <div className="relative z-10 mx-auto my-auto flex w-full max-w-4xl flex-col py-2">
        {/* Hero Header */}
        <div className="mb-5 text-center sm:mb-7">
          <div className="mb-2 inline-flex items-center gap-1.5 rounded-full border border-amber-400/30 bg-amber-500/10 px-3 py-1 text-[11px] font-bold tracking-widest text-amber-300">
            <Sparkles className="h-3.5 w-3.5" /> 局域网私人扑克沙龙 · 手机/平板直连
          </div>
          <h1 className="gold-gradient-text text-3xl font-black tracking-tight sm:text-5xl">
            皇家新葡京德普 · ROYAL GRAND LISBOA HOLD&apos;EM
          </h1>
          <p className="mt-1.5 text-xs text-slate-400 sm:text-sm">
            同 Wi-Fi 局域网 IP 直连 · 权威密码学洗牌 · 完整边池与断线重连体验
          </p>
        </div>

        {/* Resume Previous Session Banner */}
        {recentSession && (
          <div className="mb-4 flex items-center justify-between gap-3 rounded-2xl border border-emerald-400/40 bg-emerald-950/50 px-4 py-3 shadow-lg">
            <div className="text-xs sm:text-sm">
              <span className="font-bold text-emerald-300">检测到未离开的牌局：</span>
              <span className="text-slate-200">
                房间 {recentSession.roomCode}（{recentSession.playerName}）
              </span>
            </div>
            <button
              type="button"
              onClick={() => onResumeSession(recentSession)}
              className="emerald-btn min-h-[38px] shrink-0 rounded-xl px-4 text-xs font-bold"
            >
              回到牌桌
            </button>
          </div>
        )}

        <div className="grid gap-4 lg:grid-cols-[320px_1fr]">
          {/* Left: Player Identity Card */}
          <div className="glass-panel flex flex-col justify-between rounded-3xl border border-white/10 p-5 shadow-2xl">
            <div>
              <div className="mb-3 flex items-center gap-2 text-sm font-bold text-amber-200">
                <Crown className="h-4 w-4 text-amber-400" /> 您的牌手身份
              </div>

              <label className="mb-4 block">
                <span className="mb-1.5 block text-xs text-slate-400">昵称（最多 16 字）</span>
                <input
                  type="text"
                  maxLength={16}
                  value={playerName}
                  onChange={(e) => setPlayerName(e.target.value)}
                  placeholder="输入您的游戏昵称"
                  className="w-full rounded-xl border border-white/15 bg-black/50 px-3.5 py-2.5 text-sm font-bold text-white outline-none transition focus:border-amber-400"
                />
              </label>

              <div>
                <span className="mb-2 block text-xs text-slate-400">选择徽章头像</span>
                <div className="grid grid-cols-6 gap-2">
                  {AVATARS.map((av) => (
                    <button
                      key={av.id}
                      type="button"
                      onClick={() => setAvatarId(av.id)}
                      className={`flex h-10 w-10 items-center justify-center rounded-full bg-gradient-to-br text-base transition ${av.gradient} ${
                        avatarId === av.id
                          ? 'scale-110 ring-2 ring-amber-300 shadow-[0_0_14px_rgba(245,196,81,0.7)]'
                          : 'opacity-65 hover:opacity-100'
                      }`}
                    >
                      {av.symbol}
                    </button>
                  ))}
                </div>
              </div>
            </div>

            {serverInfo && (
              <div className="mt-5 rounded-2xl border border-amber-400/20 bg-black/40 p-3 text-[11px] text-slate-300">
                <div className="mb-1 flex items-center gap-1.5 font-bold text-amber-300">
                  <Smartphone className="h-3.5 w-3.5" /> 局域网访问地址
                </div>
                <div className="tabular-nums break-all font-mono text-xs text-white">
                  {serverInfo.primaryUrl}
                </div>
                <div className="mt-1 text-[10px] text-slate-400">
                  其他手机连接同一 Wi-Fi 后，在浏览器输入上方地址即可加入
                </div>
              </div>
            )}
          </div>

          {/* Right: Create or Join Room Card */}
          <form
            onSubmit={handleSubmit}
            className="glass-panel flex flex-col justify-between rounded-3xl border border-amber-400/20 p-5 shadow-2xl"
          >
            <div>
              {/* Mode Switch Tabs */}
              <div className="mb-5 grid grid-cols-2 gap-2 rounded-2xl bg-black/50 p-1">
                <button
                  type="button"
                  onClick={() => setTab('create')}
                  className={`flex min-h-[44px] items-center justify-center gap-2 rounded-xl text-sm font-extrabold transition ${
                    tab === 'create'
                      ? 'gold-btn'
                      : 'text-slate-300 hover:bg-white/5'
                  }`}
                >
                  <Crown className="h-4 w-4" /> 创建房间
                </button>
                <button
                  type="button"
                  onClick={() => setTab('join')}
                  className={`flex min-h-[44px] items-center justify-center gap-2 rounded-xl text-sm font-extrabold transition ${
                    tab === 'join'
                      ? 'gold-btn'
                      : 'text-slate-300 hover:bg-white/5'
                  }`}
                >
                  <DoorOpen className="h-4 w-4" /> 输入房间号加入
                </button>
              </div>

              {tab === 'create' ? (
                <div className="space-y-4">
                  {/* Initial Chips */}
                  <div>
                    <div className="mb-1.5 flex items-center justify-between text-xs">
                      <span className="text-slate-300">每人初始筹码</span>
                      <span className="tabular-nums font-bold text-amber-300">
                        {initialChips.toLocaleString()}
                      </span>
                    </div>
                    <div className="mb-2 grid grid-cols-4 gap-2">
                      {CHIP_PRESETS.map((val) => (
                        <button
                          key={val}
                          type="button"
                          onClick={() => setInitialChips(val)}
                          className={`tabular-nums min-h-[40px] rounded-xl border text-xs font-bold transition ${
                            initialChips === val
                              ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                              : 'border-white/10 bg-white/5 text-slate-300'
                          }`}
                        >
                          {val.toLocaleString()}
                        </button>
                      ))}
                    </div>
                    <input
                      type="number"
                      min={100}
                      step={100}
                      value={initialChips}
                      onChange={(e) => setInitialChips(Math.max(100, Number(e.target.value)))}
                      className="tabular-nums w-full rounded-xl border border-white/12 bg-black/45 px-3 py-2 text-xs font-bold text-amber-200 outline-none focus:border-amber-400"
                    />
                  </div>

                  {/* Blinds */}
                  <div className="grid gap-3 sm:grid-cols-2">
                    <div>
                      <span className="mb-1.5 block text-xs text-slate-300">盲注级别 (SB / BB)</span>
                      <div className="grid grid-cols-2 gap-1.5">
                        {BLIND_PRESETS.map((b, idx) => (
                          <button
                            key={b.label}
                            type="button"
                            onClick={() => setBlindIdx(idx)}
                            className={`tabular-nums min-h-[38px] rounded-xl border text-xs font-bold transition ${
                              blindIdx === idx
                                ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                                : 'border-white/10 bg-white/5 text-slate-300'
                            }`}
                          >
                            {b.label}
                          </button>
                        ))}
                      </div>
                    </div>

                    <div>
                      <span className="mb-1.5 block text-xs text-slate-300">前注 (Ante)</span>
                      <div className="grid grid-cols-4 gap-1.5">
                        {[0, 5, 10, 20].map((v) => (
                          <button
                            key={v}
                            type="button"
                            onClick={() => setAnte(v)}
                            className={`tabular-nums min-h-[38px] rounded-xl border text-xs font-bold transition ${
                              ante === v
                                ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                                : 'border-white/10 bg-white/5 text-slate-300'
                            }`}
                          >
                            {v === 0 ? '无' : v}
                          </button>
                        ))}
                      </div>
                    </div>
                  </div>

                  {/* Max Seats & Turn Timer */}
                  <div className="grid gap-3 sm:grid-cols-2">
                    <div>
                      <div className="mb-1.5 flex items-center justify-between text-xs">
                        <span className="flex items-center gap-1 text-slate-300">
                          <Users className="h-3.5 w-3.5" /> 牌桌人数上限
                        </span>
                        <span className="font-bold text-amber-300">{maxPlayers} 人桌</span>
                      </div>
                      <div className="grid grid-cols-4 gap-1.5">
                        {[2, 6, 8, 9].map((cnt) => (
                          <button
                            key={cnt}
                            type="button"
                            onClick={() => setMaxPlayers(cnt)}
                            className={`min-h-[38px] rounded-xl border text-xs font-bold transition ${
                              maxPlayers === cnt
                                ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                                : 'border-white/10 bg-white/5 text-slate-300'
                            }`}
                          >
                            {cnt} 人
                          </button>
                        ))}
                      </div>
                    </div>

                    <div>
                      <span className="mb-1.5 block text-xs text-slate-300">单步思考时间</span>
                      <div className="grid grid-cols-5 gap-1">
                        {TIMER_OPTIONS.map((opt) => (
                          <button
                            key={opt.value}
                            type="button"
                            onClick={() => setTurnSeconds(opt.value)}
                            className={`min-h-[38px] rounded-xl border text-[11px] font-bold transition ${
                              turnSeconds === opt.value
                                ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                                : 'border-white/10 bg-white/5 text-slate-300'
                            }`}
                          >
                            {opt.label}
                          </button>
                        ))}
                      </div>
                    </div>
                  </div>
                </div>
              ) : (
                <div className="py-4">
                  <label className="block">
                    <span className="mb-2 flex items-center gap-1.5 text-xs text-slate-300">
                      <QrCode className="h-3.5 w-3.5 text-amber-400" /> 请输入 6 位房间号
                    </span>
                    <input
                      type="tel"
                      inputMode="numeric"
                      maxLength={6}
                      value={roomCode}
                      onChange={(e) => setRoomCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
                      placeholder="例如 123456"
                      className="tabular-nums w-full rounded-2xl border border-amber-400/35 bg-black/55 px-4 py-4 text-center text-3xl font-black tracking-[0.35em] text-amber-300 outline-none placeholder:text-base placeholder:tracking-normal placeholder:text-slate-600 focus:border-amber-300"
                    />
                  </label>
                  <p className="mt-3 text-center text-xs text-slate-400">
                    支持中途加入牌桌，将携带房间默认初始筹码自动入座，也可自由补充购买筹码
                  </p>
                </div>
              )}
            </div>

            <div className="mt-5">
              {errorMsg && (
                <div className="mb-3 rounded-xl border border-rose-500/40 bg-rose-950/60 px-3 py-2 text-xs text-rose-200">
                  {errorMsg}
                </div>
              )}

              <button
                type="submit"
                disabled={busy || (tab === 'join' && roomCode.trim().length < 6)}
                className="gold-btn flex min-h-[50px] w-full items-center justify-center gap-2 rounded-2xl text-base font-black tracking-wide transition disabled:opacity-40"
              >
                <ShieldCheck className="h-5 w-5" />
                {busy
                  ? '连接牌桌中...'
                  : tab === 'create'
                    ? '立即创建私人牌桌'
                    : '进入牌桌'}
              </button>
            </div>
          </form>
        </div>
      </div>
    </div>
  );
}
