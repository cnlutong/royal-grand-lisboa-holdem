import type { RoomConfig, ServerInfoResponse } from '@poker/shared';
import { ArrowRight, DoorOpen, Pencil, QrCode, RotateCcw, Sparkles } from 'lucide-react';
import { motion } from 'motion/react';
import QRCode from 'qrcode';
import { useEffect, useRef, useState } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { AVATARS } from '../utils/avatars.js';
import { fmt } from '../utils/format.js';
import type { StoredSession } from '../utils/socket.js';
import { FighterSelect } from './FighterSelect.js';
import { Avatar } from './ui/Avatar.js';
import { Field, Segmented } from './ui/Segmented.js';
import { BotPicker } from './BotSheet.js';
import { type BotPick, loadBotPick, saveBotPick } from '../utils/botPrefs.js';
import { Sheet } from './ui/Sheet.js';

interface LobbyViewProps {
  initialRoomCode: string;
  initialName: string;
  initialAvatar: number;
  initialCharacter: number;
  recentSession: StoredSession | null;
  serverInfo: ServerInfoResponse | null;
  errorMsg: string | null;
  busy: boolean;
  onCreateRoom: (
    playerName: string,
    avatarId: number,
    characterId: number,
    config: RoomConfig,
    bots: number,
    botPick: BotPick,
  ) => void;
  onJoinRoom: (roomCode: string, playerName: string, avatarId: number, characterId: number) => void;
  onResumeSession: (session: StoredSession) => void;
}

const CHIPS = [1000, 2000, 5000, 10000];
const BLINDS = [
  { sb: 5, bb: 10 },
  { sb: 10, bb: 20 },
  { sb: 25, bb: 50 },
  { sb: 50, bb: 100 },
];
const ANTES = [0, 5, 10, 20];
const SEATS = [2, 6, 8, 9];
const TIMERS = [0, 20, 30, 45, 60];
const BOTS = [0, 1, 2, 3, 5, 8];

function useWindowSize() {
  const [s, setS] = useState({ w: window.innerWidth, h: window.innerHeight });
  useEffect(() => {
    const on = () => setS({ w: window.innerWidth, h: window.innerHeight });
    window.addEventListener('resize', on);
    return () => window.removeEventListener('resize', on);
  }, []);
  return s;
}

export function LobbyView({
  initialRoomCode,
  initialName,
  initialAvatar,
  initialCharacter,
  recentSession,
  serverInfo,
  errorMsg,
  busy,
  onCreateRoom,
  onJoinRoom,
  onResumeSession,
}: LobbyViewProps) {
  const { w, h } = useWindowSize();
  const wide = w > h * 1.1;
  const short = h < 560;
  const [name, setName] = useState(initialName || '');
  const [avatarId, setAvatarId] = useState(initialAvatar);
  const [characterId, setCharacterId] = useState(initialCharacter);
  const [sheet, setSheet] = useState<'create' | 'join' | 'avatar' | 'lan' | null>(initialRoomCode ? 'join' : null);
  const [code, setCode] = useState(initialRoomCode);
  const [avatarReturn, setAvatarReturn] = useState<'join' | null>(null);
  const [staleError, setStaleError] = useState<string | null>(null);
  useEffect(() => {
    if (sheet === 'create' || sheet === 'join') setStaleError(errorMsg);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sheet]);
  const sheetError = errorMsg && errorMsg !== staleError ? errorMsg : null;

  const [chips, setChips] = useState(2000);
  const [blindIdx, setBlindIdx] = useState(1);
  const [ante, setAnte] = useState(0);
  const [seats, setSeats] = useState(9);
  const [timer, setTimer] = useState(30);
  const [bots, setBots] = useState(0);
  const [botPick, setBotPick] = useState<BotPick>(() => loadBotPick());
  const botOptions = BOTS.filter((v) => v < seats);
  // Shrinking the table clamps the bot pick to the largest option that still fits
  const botCount = botOptions.filter((v) => v <= bots).pop() ?? 0;

  const playerName = () => name.trim() || `牌手${Math.floor(Math.random() * 900 + 100)}`;

  const create = () => {
    soundEngine.unlock();
    soundEngine.playStamp();
    const b = BLINDS[blindIdx];
    onCreateRoom(playerName(), avatarId, characterId, {
      maxPlayers: seats,
      initialChips: Math.max(b.bb * 5, chips),
      smallBlind: b.sb,
      bigBlind: b.bb,
      ante,
      turnSeconds: timer,
    }, botCount, botPick);
    if (botCount > 0) saveBotPick(botPick);
  };

  const join = (c: string) => {
    soundEngine.unlock();
    soundEngine.playStamp();
    onJoinRoom(c, playerName(), avatarId, characterId);
  };

  return (
    <div className="scene-bg relative h-[100dvh] w-full overflow-hidden" onPointerDown={() => soundEngine.unlock()}>
      <Backdrop />

      <div
        className={`relative z-10 mx-auto flex h-full w-full max-w-6xl items-center justify-center px-4 sm:px-6 ${
          wide ? 'flex-row gap-8' : 'flex-col gap-3'
        }`}
        style={{ paddingTop: 'calc(var(--safe-top) + 10px)', paddingBottom: 'calc(var(--safe-bottom) + 10px)' }}
      >
        {!wide && <Logo compact />}

        {wide && (
          <motion.div
            className="order-2 flex min-w-0 flex-1 justify-center"
            initial={{ opacity: 0, x: 40 }}
            animate={{ opacity: 1, x: 0 }}
            transition={{ delay: 0.25, type: 'spring', stiffness: 220, damping: 26 }}
          >
            <FighterSelect
              value={characterId}
              onChange={setCharacterId}
              stageHeight={Math.min(h - 120, 620)}
              className="w-full max-w-[560px]"
            />
          </motion.div>
        )}

        <motion.div
          initial={{ opacity: 0, y: 30 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.35, type: 'spring', stiffness: 260, damping: 26 }}
          className={`flex w-full min-w-0 flex-col ${short ? 'gap-2' : 'gap-3'} ${wide ? 'order-1 max-w-[400px]' : 'max-w-[440px]'}`}
        >
          {wide && <Logo compact={short || h < 760} />}

          {!wide && (
            <FighterSelect value={characterId} onChange={setCharacterId} stageHeight={Math.max(180, Math.min(h * 0.34, 340))} />
          )}

          {/* Profile */}
          <div className="panel panel-hard flex items-center gap-3 rounded-2xl p-2">
            <button
              type="button"
              aria-label="更换头像"
              onClick={() => setSheet('avatar')}
              className="relative shrink-0 rounded-full transition active:scale-95"
            >
              <Avatar id={avatarId} size={short ? 40 : 48} />
              <span className="absolute -right-1 -bottom-1 flex h-5 w-5 items-center justify-center rounded-full border-2 border-ink bg-gold text-ink">
                <Pencil className="h-2.5 w-2.5" strokeWidth={3} />
              </span>
            </button>
            <input
              value={name}
              maxLength={16}
              onChange={(e) => setName(e.target.value)}
              placeholder="昵称"
              className={`${short ? 'h-10' : 'h-12'} min-w-0 flex-1 rounded-xl border-2 border-ink bg-black/40 px-4 text-lg font-bold text-bone outline-none placeholder:text-mute/60 focus:border-gold`}
            />
          </div>

          {recentSession && (
            <button
              type="button"
              disabled={busy}
              onClick={() => onResumeSession(recentSession)}
              className={`btn btn-jade btn-skew w-full text-lg ${short ? 'h-11' : 'h-13'}`}
            >
              <span className="flex items-center gap-2">
                <RotateCcw className="h-5 w-5" strokeWidth={2.6} />
                回到牌桌 <span className="num tracking-widest">#{recentSession.roomCode}</span>
              </span>
            </button>
          )}

          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              disabled={busy}
              onClick={() => setSheet('create')}
              className={`btn btn-gold btn-skew w-full text-xl ${short ? 'h-12' : 'h-16'}`}
            >
              <span className="flex items-center gap-2">
                <Sparkles className="h-5 w-5" strokeWidth={2.4} /> 创建
              </span>
            </button>
            <button
              type="button"
              disabled={busy}
              onClick={() => setSheet('join')}
              className={`btn btn-crimson btn-skew w-full text-xl ${short ? 'h-12' : 'h-16'}`}
            >
              <span className="flex items-center gap-2">
                <DoorOpen className="h-5 w-5" strokeWidth={2.4} /> 加入
              </span>
            </button>
          </div>

          {errorMsg && !sheet && (
            <motion.div
              initial={{ opacity: 0, y: -6 }}
              animate={{ opacity: 1, y: 0 }}
              className="rounded-xl border-2 border-ink bg-blood/90 px-4 py-2 text-center text-[15px] font-bold text-white"
            >
              {errorMsg}
            </motion.div>
          )}

          {serverInfo && (
            <button
              type="button"
              onClick={() => setSheet('lan')}
              className="mx-auto flex items-center gap-2 rounded-full px-3 py-1 text-[13px] text-mute transition hover:text-bone"
            >
              <QrCode className="h-4 w-4" />
              <span className="num tracking-wider">{serverInfo.primaryUrl.replace(/^https?:\/\//, '')}</span>
            </button>
          )}
        </motion.div>
      </div>

      {/* Create */}
      <Sheet open={sheet === 'create'} onClose={() => setSheet(null)} title="创建牌桌">
        <div className="space-y-5">
          <Field label="初始筹码" value={fmt(chips)}>
            <Segmented value={chips} onChange={setChips} options={CHIPS.map((v) => ({ value: v, label: v >= 1000 ? `${v / 1000}K` : String(v) }))} />
          </Field>
          <Field label="盲注">
            <Segmented value={blindIdx} onChange={setBlindIdx} options={BLINDS.map((b, i) => ({ value: i, label: `${b.sb}/${b.bb}` }))} />
          </Field>
          <Field label="前注">
            <Segmented value={ante} onChange={setAnte} options={ANTES.map((v) => ({ value: v, label: v === 0 ? '—' : String(v) }))} />
          </Field>
          <Field label="人数">
            <Segmented value={seats} onChange={setSeats} options={SEATS.map((v) => ({ value: v, label: String(v) }))} />
          </Field>
          <Field label="机器人" value={botCount > 0 ? `${botCount} 名电脑玩家` : undefined}>
            <Segmented
              value={botCount}
              onChange={setBots}
              options={botOptions.map((v) => ({ value: v, label: v === 0 ? '—' : String(v) }))}
            />
          </Field>
          {botCount > 0 && (
            <div className="rounded-xl border-2 border-ink bg-black/30 p-3">
              <BotPicker
                compact
                level={botPick.level}
                style={botPick.style}
                onLevel={(level) => setBotPick((p) => ({ ...p, level }))}
                onStyle={(style) => setBotPick((p) => ({ ...p, style }))}
              />
            </div>
          )}
          <Field label="思考时间">
            <Segmented value={timer} onChange={setTimer} options={TIMERS.map((v) => ({ value: v, label: v === 0 ? '∞' : `${v}s` }))} />
          </Field>
          {sheetError && <div className="rounded-lg bg-blood/20 px-3 py-2 text-center text-[14px] text-blood">{sheetError}</div>}
          <button type="button" disabled={busy} onClick={create} className="btn btn-gold btn-skew h-14 w-full text-xl">
            <span className="flex items-center gap-2">
              开桌 <ArrowRight className="h-5 w-5" strokeWidth={3} />
            </span>
          </button>
        </div>
      </Sheet>

      {/* Join */}
      <Sheet open={sheet === 'join'} onClose={() => setSheet(null)} title="加入牌桌">
        <div className="mb-4 flex items-center gap-3">
          <button
            type="button"
            aria-label="更换头像"
            onClick={() => {
              setAvatarReturn('join');
              setSheet('avatar');
            }}
            className="shrink-0 rounded-full active:scale-95"
          >
            <Avatar id={avatarId} size={44} />
          </button>
          <input
            value={name}
            maxLength={16}
            onChange={(e) => setName(e.target.value)}
            placeholder="昵称"
            className="h-11 min-w-0 flex-1 rounded-xl border-2 border-ink bg-black/40 px-4 font-cn text-lg text-bone outline-none placeholder:text-mute/60 focus:border-gold"
          />
        </div>
        <CodeInput
          value={code}
          onChange={(v) => {
            setCode(v);
            if (v.length === 6 && !busy) join(v);
          }}
        />
        {sheetError && <div className="mt-3 rounded-lg bg-blood/20 px-3 py-2 text-center text-[14px] text-blood">{sheetError}</div>}
        <button
          type="button"
          disabled={busy || code.length < 6}
          onClick={() => join(code)}
          className="btn btn-crimson btn-skew mt-5 h-14 w-full text-xl"
        >
          <span className="flex items-center gap-2">
            {busy ? '连接中' : '进入'} <ArrowRight className="h-5 w-5" strokeWidth={3} />
          </span>
        </button>
      </Sheet>

      {/* Avatar */}
      <Sheet
        open={sheet === 'avatar'}
        onClose={() => {
          setSheet(avatarReturn);
          setAvatarReturn(null);
        }}
        title="头像"
      >
        <div className="grid grid-cols-4 gap-3 sm:grid-cols-6">
          {AVATARS.map((a) => (
            <button
              key={a.id}
              type="button"
              onClick={() => {
                setAvatarId(a.id);
                soundEngine.playChips(1);
                setSheet(avatarReturn);
                setAvatarReturn(null);
              }}
              className={`flex items-center justify-center rounded-full p-1 transition active:scale-90 ${
                a.id === avatarId ? 'bg-gold shadow-[0_0_18px_rgba(246,197,68,.7)]' : ''
              }`}
            >
              <Avatar id={a.id} size={60} />
            </button>
          ))}
        </div>
      </Sheet>

      {/* LAN */}
      <Sheet open={sheet === 'lan'} onClose={() => setSheet(null)} title="局域网">
        {serverInfo && <LanQr url={serverInfo.primaryUrl} others={serverInfo.urls} />}
      </Sheet>
    </div>
  );
}

function CodeInput({ value, onChange }: { value: string; onChange: (v: string) => void }) {
  const ref = useRef<HTMLInputElement | null>(null);
  useEffect(() => {
    const t = setTimeout(() => ref.current?.focus(), 250);
    return () => clearTimeout(t);
  }, []);
  return (
    <label className="relative block cursor-text">
      <input
        ref={ref}
        type="tel"
        inputMode="numeric"
        autoComplete="off"
        value={value}
        maxLength={6}
        onChange={(e) => onChange(e.target.value.replace(/\D/g, '').slice(0, 6))}
        className="absolute inset-0 opacity-0"
        aria-label="房间号"
      />
      <div className="grid grid-cols-6 gap-2">
        {Array.from({ length: 6 }).map((_, i) => {
          const ch = value[i];
          const active = i === Math.min(value.length, 5);
          return (
            <div
              key={i}
              className={`flex aspect-[3/4] items-center justify-center rounded-xl border-2 transition ${
                ch ? 'border-ink bg-gold text-ink shadow-[0_4px_0_#6b4106]' : active ? 'border-gold bg-black/50' : 'border-white/10 bg-black/40'
              }`}
            >
              <motion.span key={ch ?? 'e'} initial={{ scale: 1.6, opacity: 0 }} animate={{ scale: 1, opacity: 1 }} className="num text-4xl">
                {ch ?? ''}
              </motion.span>
            </div>
          );
        })}
      </div>
    </label>
  );
}

function LanQr({ url, others }: { url: string; others: string[] }) {
  const [qr, setQr] = useState('');
  useEffect(() => {
    QRCode.toDataURL(url, { width: 320, margin: 1, color: { dark: '#0b0712', light: '#fffaf0' } })
      .then(setQr)
      .catch(() => {});
  }, [url]);
  return (
    <div className="flex flex-col items-center gap-4">
      <div className="rounded-2xl border-[3px] border-ink bg-[#fffaf0] p-2 shadow-[6px_6px_0_#000]">
        {qr ? <img src={qr} alt="" className="h-52 w-52" /> : <div className="h-52 w-52" />}
      </div>
      <div className="space-y-1 text-center">
        {[url, ...others.filter((u) => u !== url)].map((u) => (
          <div key={u} className="num text-[15px] tracking-wider text-bone/80">
            {u.replace(/^https?:\/\//, '')}
          </div>
        ))}
      </div>
    </div>
  );
}

function Logo({ compact }: { compact: boolean }) {
  const size = compact ? 'clamp(54px, 13vw, 92px)' : 'clamp(64px, 15vw, 120px)';
  return (
    <motion.div
      className="relative flex shrink-0 flex-col items-center select-none"
      initial={{ scale: 2.2, opacity: 0, rotate: -6 }}
      animate={{ scale: 1, opacity: 1, rotate: -3 }}
      transition={{ type: 'spring', stiffness: 480, damping: 22 }}
    >
      <div className="neon-red flicker num mb-1 tracking-[0.6em]" style={{ fontSize: `calc(${size} * 0.24)` }}>
        MACAU · 澳門
      </div>
      <div className="brush-gold relative leading-none whitespace-nowrap" style={{ fontSize: size }}>
        皇家新葡京
        <span
          className="glint absolute inset-0 text-transparent"
          style={{ fontFamily: 'var(--font-brush)', textShadow: 'none', WebkitTextStroke: '0.035em transparent' }}
        >
          皇家新葡京
        </span>
      </div>
      <div className="mt-1 flex items-center gap-3" style={{ fontSize: `calc(${size} * 0.36)` }}>
        <span className="h-[2px] w-[1.6em] bg-gradient-to-r from-transparent to-gold" />
        <span className="brush text-bone" style={{ textShadow: '0.06em 0.08em 0 #000' }}>
          德州扑克
        </span>
        <span className="h-[2px] w-[1.6em] bg-gradient-to-l from-transparent to-gold" />
      </div>
      <span
        className="manga-text jitter pointer-events-none absolute -top-[0.5em] -right-[1.1em] text-crimson"
        style={{ fontSize: `calc(${size} * 0.42)`, ['--rot' as string]: '14deg', color: '#ff5a6e' }}
      >
        KA-CHING!
      </span>
    </motion.div>
  );
}

function Backdrop() {
  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden">
      <div
        className="spin-slow absolute top-1/2 left-1/2 h-[220vmax] w-[220vmax] -translate-x-1/2 -translate-y-1/2 opacity-[0.1]"
        style={{
          background: 'repeating-conic-gradient(from 0deg, #c8102e 0deg 6deg, transparent 6deg 18deg)',
          maskImage: 'radial-gradient(circle, #000 0%, transparent 55%)',
          WebkitMaskImage: 'radial-gradient(circle, #000 0%, transparent 55%)',
        }}
      />
      <Skyline />
      <div className="smoke" />
      <div className="halftone halftone-fade absolute inset-0 text-crimson/30" />
      <div className="grain absolute inset-0" />
      <FloatingCards />
    </div>
  );
}

/** Neon-lit Macau night skyline silhouette along the bottom edge. */
function Skyline() {
  const towers = [
    { x: 0, w: 60, h: 120 },
    { x: 55, w: 40, h: 190 },
    { x: 92, w: 70, h: 140 },
    { x: 160, w: 34, h: 240 },
    { x: 192, w: 80, h: 170 },
    { x: 270, w: 46, h: 300 },
    { x: 314, w: 90, h: 150 },
    { x: 400, w: 52, h: 220 },
    { x: 450, w: 70, h: 130 },
    { x: 518, w: 40, h: 260 },
    { x: 556, w: 84, h: 160 },
    { x: 638, w: 48, h: 210 },
    { x: 684, w: 116, h: 120 },
  ];
  return (
    <svg className="absolute bottom-0 left-0 h-[34vh] w-full" viewBox="0 0 800 320" preserveAspectRatio="none">
      <defs>
        <linearGradient id="sky-glow" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#c8102e" stopOpacity="0" />
          <stop offset="1" stopColor="#c8102e" stopOpacity="0.35" />
        </linearGradient>
      </defs>
      <rect x="0" y="0" width="800" height="320" fill="url(#sky-glow)" />
      {towers.map((t, i) => (
        <g key={i}>
          <rect x={t.x} y={320 - t.h} width={t.w} height={t.h} fill="#0a0405" />
          {Array.from({ length: Math.floor(t.h / 22) }).map((_, r) =>
            Array.from({ length: Math.max(1, Math.floor(t.w / 14)) }).map((__, c) =>
              (r * 7 + c * 3 + i) % 4 === 0 ? (
                <rect
                  key={`${r}-${c}`}
                  x={t.x + 5 + c * 14}
                  y={320 - t.h + 10 + r * 22}
                  width="5"
                  height="8"
                  fill={(r + i) % 3 === 0 ? '#ff4d6d' : '#ffd36b'}
                  opacity="0.55"
                />
              ) : null,
            ),
          )}
        </g>
      ))}
      {/* lotus-crown tower */}
      <path d="M352 320 V120 Q372 60 392 120 V320 Z" fill="#0a0405" />
      <path d="M340 128 Q372 40 404 128" stroke="#e8b84a" strokeWidth="2" fill="none" opacity="0.8" />
      <path d="M346 112 Q372 20 398 112" stroke="#ff4d6d" strokeWidth="1.5" fill="none" opacity="0.7" />
    </svg>
  );
}

function FloatingCards() {
  const cards = [
    { l: '8%', t: '18%', r: -18, s: 1, d: 0 },
    { l: '84%', t: '14%', r: 14, s: 0.85, d: 1.2 },
    { l: '12%', t: '78%', r: 10, s: 0.75, d: 0.6 },
    { l: '88%', t: '72%', r: -12, s: 1.05, d: 1.8 },
  ];
  return (
    <>
      {cards.map((c, i) => (
        <motion.div
          key={i}
          className="card-face card-back absolute opacity-35"
          style={{ left: c.l, top: c.t, width: 70 * c.s, height: 98 * c.s, transform: 'none', rotate: `${c.r}deg` }}
          animate={{ y: [0, -14, 0], rotate: [c.r, c.r + 4, c.r] }}
          transition={{ duration: 6 + i, repeat: Infinity, ease: 'easeInOut', delay: c.d }}
        />
      ))}
    </>
  );
}
