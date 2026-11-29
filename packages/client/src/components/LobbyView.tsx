import type { RoomConfig, ServerInfoResponse } from '@poker/shared';
import { ArrowRight, DoorOpen, Pencil, QrCode, RotateCcw, Sparkles } from 'lucide-react';
import { motion } from 'motion/react';
import QRCode from 'qrcode';
import { useEffect, useRef, useState } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { AVATARS } from '../utils/avatars.js';
import { fmt } from '../utils/format.js';
import type { StoredSession } from '../utils/socket.js';
import { Avatar } from './ui/Avatar.js';
import { Field, Segmented } from './ui/Segmented.js';
import { Sheet } from './ui/Sheet.js';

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
  recentSession,
  serverInfo,
  errorMsg,
  busy,
  onCreateRoom,
  onJoinRoom,
  onResumeSession,
}: LobbyViewProps) {
  const { w, h } = useWindowSize();
  const wide = w > h * 1.15 && h < 640;
  const [name, setName] = useState(initialName || '');
  const [avatarId, setAvatarId] = useState(initialAvatar);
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

  const playerName = () => name.trim() || `牌手${Math.floor(Math.random() * 900 + 100)}`;

  const create = () => {
    soundEngine.unlock();
    soundEngine.playStamp();
    const b = BLINDS[blindIdx];
    onCreateRoom(playerName(), avatarId, {
      maxPlayers: seats,
      initialChips: Math.max(b.bb * 5, chips),
      smallBlind: b.sb,
      bigBlind: b.bb,
      ante,
      turnSeconds: timer,
    });
  };

  const join = (c: string) => {
    soundEngine.unlock();
    soundEngine.playStamp();
    onJoinRoom(c, playerName(), avatarId);
  };

  return (
    <div className="scene-bg relative h-[100dvh] w-full overflow-hidden" onPointerDown={() => soundEngine.unlock()}>
      <Backdrop />

      <div
        className={`relative z-10 mx-auto flex h-full w-full max-w-5xl items-center justify-center gap-6 px-5 ${
          wide ? 'flex-row' : 'flex-col'
        }`}
        style={{ paddingTop: 'calc(var(--safe-top) + 12px)', paddingBottom: 'calc(var(--safe-bottom) + 12px)' }}
      >
        <Logo compact={wide || h < 700} />

        <motion.div
          initial={{ opacity: 0, y: 30 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.35, type: 'spring', stiffness: 260, damping: 26 }}
          className={`flex w-full flex-col gap-3 ${wide ? 'max-w-[380px]' : 'max-w-[420px]'}`}
        >
          {/* Profile */}
          <div className="panel panel-hard flex items-center gap-3 rounded-2xl p-2.5">
            <button
              type="button"
              aria-label="更换头像"
              onClick={() => setSheet('avatar')}
              className="relative shrink-0 rounded-full transition active:scale-95"
            >
              <Avatar id={avatarId} size={54} />
              <span className="absolute -right-1 -bottom-1 flex h-6 w-6 items-center justify-center rounded-full border-2 border-ink bg-gold text-ink">
                <Pencil className="h-3 w-3" strokeWidth={3} />
              </span>
            </button>
            <input
              value={name}
              maxLength={16}
              onChange={(e) => setName(e.target.value)}
              placeholder="昵称"
              className="h-12 min-w-0 flex-1 rounded-xl border-2 border-ink bg-black/40 px-4 font-cn text-xl text-bone outline-none placeholder:text-mute/60 focus:border-gold"
            />
          </div>

          {recentSession && (
            <button
              type="button"
              disabled={busy}
              onClick={() => onResumeSession(recentSession)}
              className="btn btn-jade btn-skew h-14 w-full text-xl"
            >
              <span className="flex items-center gap-2">
                <RotateCcw className="h-5 w-5" strokeWidth={2.6} />
                回到牌桌 <span className="num tracking-widest">#{recentSession.roomCode}</span>
              </span>
            </button>
          )}

          <button type="button" disabled={busy} onClick={() => setSheet('create')} className="btn btn-gold btn-skew h-16 w-full text-2xl">
            <span className="flex items-center gap-2">
              <Sparkles className="h-6 w-6" strokeWidth={2.4} /> 创建牌桌
            </span>
          </button>
          <button type="button" disabled={busy} onClick={() => setSheet('join')} className="btn btn-violet btn-skew h-16 w-full text-2xl">
            <span className="flex items-center gap-2">
              <DoorOpen className="h-6 w-6" strokeWidth={2.4} /> 加入牌桌
            </span>
          </button>

          {errorMsg && !sheet && (
            <motion.div
              initial={{ opacity: 0, y: -6 }}
              animate={{ opacity: 1, y: 0 }}
              className="rounded-xl border-2 border-ink bg-blood/90 px-4 py-2 text-center font-cn text-[15px] text-white"
            >
              {errorMsg}
            </motion.div>
          )}

          {serverInfo && (
            <button
              type="button"
              onClick={() => setSheet('lan')}
              className="mx-auto mt-1 flex items-center gap-2 rounded-full px-3 py-1.5 text-[13px] text-mute transition hover:text-bone"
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
          className="btn btn-violet btn-skew mt-5 h-14 w-full text-xl"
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
  const size = compact ? 'clamp(40px, 9vw, 64px)' : 'clamp(48px, 13vw, 96px)';
  return (
    <motion.div
      className="relative flex shrink-0 flex-col items-center select-none"
      initial={{ scale: 2.4, opacity: 0, rotate: -8 }}
      animate={{ scale: 1, opacity: 1, rotate: -4 }}
      transition={{ type: 'spring', stiffness: 520, damping: 22 }}
    >
      <div className="relative leading-none" style={{ fontSize: size }}>
        <span
          className="absolute inset-0 whitespace-nowrap"
          style={{ fontFamily: 'var(--font-cn)', color: '#ff2fd0', WebkitTextStroke: '0.12em #000', transform: 'translate(0.06em,0.08em)' }}
        >
          皇家新葡京
        </span>
        <span
          className="relative whitespace-nowrap"
          style={{ fontFamily: 'var(--font-cn)', color: '#ffe14d', WebkitTextStroke: '0.035em #000' }}
        >
          皇家新葡京
        </span>
        <span className="glint absolute inset-0 whitespace-nowrap text-transparent" style={{ fontFamily: 'var(--font-cn)' }}>
          皇家新葡京
        </span>
      </div>
      <div className="mt-[0.18em] flex items-center gap-3" style={{ fontSize: `calc(${size} * 0.52)` }}>
        <span className="manga-text whitespace-nowrap text-white" style={{ fontFamily: 'var(--font-cn)' }}>
          德州扑克
        </span>
      </div>
      <div className="num mt-2 tracking-[0.42em] text-gold/70" style={{ fontSize: `calc(${size} * 0.17)` }}>
        ROYAL GRAND LISBOA HOLD&apos;EM
      </div>
      <span
        className="manga-text jitter pointer-events-none absolute -top-[0.7em] -right-[1.1em] text-violet"
        style={{ fontSize: `calc(${size} * 0.5)`, ['--rot' as string]: '14deg', color: '#c49bff' }}
      >
        ゴゴ
      </span>
      <span
        className="manga-text jitter pointer-events-none absolute -bottom-[0.2em] -left-[0.9em] text-violet"
        style={{ fontSize: `calc(${size} * 0.42)`, ['--rot' as string]: '-12deg', color: '#c49bff', animationDelay: '80ms' }}
      >
        ゴゴ
      </span>
    </motion.div>
  );
}

function Backdrop() {
  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden">
      <div
        className="spin-slow absolute top-1/2 left-1/2 h-[220vmax] w-[220vmax] -translate-x-1/2 -translate-y-1/2 opacity-[0.13]"
        style={{
          background: 'repeating-conic-gradient(from 0deg, #f6c544 0deg 6deg, transparent 6deg 18deg)',
          maskImage: 'radial-gradient(circle, #000 0%, transparent 55%)',
          WebkitMaskImage: 'radial-gradient(circle, #000 0%, transparent 55%)',
        }}
      />
      <div className="halftone halftone-fade absolute inset-0 text-violet/40" />
      <div className="grain absolute inset-0" />
      <FloatingCards />
    </div>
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
          className="card-face card-back absolute opacity-40"
          style={{ left: c.l, top: c.t, width: 70 * c.s, height: 98 * c.s, transform: 'none', rotate: `${c.r}deg` }}
          animate={{ y: [0, -14, 0], rotate: [c.r, c.r + 4, c.r] }}
          transition={{ duration: 6 + i, repeat: Infinity, ease: 'easeInOut', delay: c.d }}
        />
      ))}
    </>
  );
}
