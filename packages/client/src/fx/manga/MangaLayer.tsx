import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useMemo, useState } from 'react';
import { type MangaEntry, type MangaTone, manga } from './bus.js';

const TONES: Record<MangaTone, { fill: string; back: string; line: string }> = {
  gold: { fill: '#ffd97a', back: '#c8102e', line: '#fff1c4' },
  crimson: { fill: '#ff5a6e', back: '#1a0003', line: '#ff8a9a' },
  magenta: { fill: '#ff7aa8', back: '#3a0018', line: '#ff9cc0' },
  cyan: { fill: '#9ff3ff', back: '#08304a', line: '#b8fbff' },
  blood: { fill: '#ff3344', back: '#000000', line: '#ff6a77' },
  white: { fill: '#ffffff', back: '#c8102e', line: '#ffffff' },
};

const DEFAULT_DURATION: Record<MangaEntry['kind'], number> = {
  speedlines: 900,
  sfx: 1500,
  impact: 220,
  stamp: 1600,
  freeze: 2600,
  spot: 1800,
  flash: 260,
  count: 2600,
  ink: 1400,
};

function durationOf(fx: MangaEntry): number {
  if (fx.kind === 'impact') return (fx.frames ?? 3) * 60 + 20;
  return ('duration' in fx && fx.duration) || DEFAULT_DURATION[fx.kind];
}

export function MangaLayer() {
  const [items, setItems] = useState<MangaEntry[]>([]);

  useEffect(
    () =>
      manga.subscribe((fx) => {
        setItems((cur) => [...cur.slice(-24), fx]);
        const life = durationOf(fx);
        setTimeout(() => setItems((cur) => cur.filter((c) => c.id !== fx.id)), life);
      }),
    [],
  );

  return (
    <div className="pointer-events-none fixed inset-0 z-[55] overflow-hidden" aria-hidden>
      <AnimatePresence>
        {items.map((fx) => {
          switch (fx.kind) {
            case 'speedlines':
              return <SpeedLines key={fx.id} fx={fx} />;
            case 'sfx':
              return <Sfx key={fx.id} fx={fx} />;
            case 'impact':
              return <ImpactFrame key={fx.id} fx={fx} />;
            case 'stamp':
              return <Stamp key={fx.id} fx={fx} />;
            case 'freeze':
              return <Freeze key={fx.id} fx={fx} />;
            case 'spot':
              return <Spot key={fx.id} fx={fx} />;
            case 'flash':
              return <Flash key={fx.id} fx={fx} />;
            case 'ink':
              return <Ink key={fx.id} fx={fx} />;
            case 'count':
              return <CountUp key={fx.id} fx={fx} />;
            default:
              return null;
          }
        })}
      </AnimatePresence>
    </div>
  );
}


/* ───────────── Focus / speed lines ───────────── */

function buildLines(w: number, h: number, cx: number, cy: number, density: number, seed: number): string {
  let s = seed;
  const rnd = () => {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
  const R = Math.hypot(w, h);
  const inner = Math.min(w, h) * 0.28;
  const n = Math.round(110 * density);
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 + rnd() * 0.05;
    const spread = 0.004 + rnd() * 0.014;
    const r0 = inner * (0.9 + rnd() * 0.9);
    const tipX = cx + Math.cos(a) * r0;
    const tipY = cy + Math.sin(a) * r0 * 0.8;
    const x1 = cx + Math.cos(a - spread) * R;
    const y1 = cy + Math.sin(a - spread) * R;
    const x2 = cx + Math.cos(a + spread) * R;
    const y2 = cy + Math.sin(a + spread) * R;
    d += `M${tipX.toFixed(1)} ${tipY.toFixed(1)}L${x1.toFixed(1)} ${y1.toFixed(1)}L${x2.toFixed(1)} ${y2.toFixed(1)}Z`;
  }
  return d;
}

function SpeedLines({ fx }: { fx: Extract<MangaEntry, { kind: 'speedlines' }> }) {
  const [frame, setFrame] = useState(0);
  const w = window.innerWidth;
  const h = window.innerHeight;
  const cx = fx.x ?? w / 2;
  const cy = fx.y ?? h / 2;
  const tone = TONES[fx.tone ?? 'white'];
  const paths = useMemo(
    () => [0, 1, 2].map((i) => buildLines(w, h, cx, cy, fx.density ?? 1, fx.id * 97 + i * 31 + 7)),
    [w, h, cx, cy, fx.density, fx.id],
  );

  useEffect(() => {
    const t = setInterval(() => setFrame((f) => (f + 1) % 3), 60);
    return () => clearInterval(t);
  }, []);

  return (
    <motion.svg
      className="absolute inset-0 h-full w-full"
      viewBox={`0 0 ${w} ${h}`}
      initial={{ opacity: 0, scale: 1.12 }}
      animate={{ opacity: 1, scale: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.12 }}
      style={{ mixBlendMode: 'screen' }}
    >
      <path d={paths[frame]} fill={tone.line} opacity={0.55} />
      <path d={paths[(frame + 1) % 3]} fill={tone.line} opacity={0.2} />
    </motion.svg>
  );
}

/* ───────────── Onomatopoeia (ゴゴゴ / ドドド / ドン) ───────────── */

function Sfx({ fx }: { fx: Extract<MangaEntry, { kind: 'sfx' }> }) {
  const tone = TONES[fx.tone ?? 'crimson'];
  const size = fx.size ?? 40;
  const chars = Array.from(fx.text);
  return (
    <motion.div
      className="absolute flex"
      style={{ left: fx.x, top: fx.y, translate: '-50% -50%', rotate: `${fx.rotate ?? 0}deg` }}
      initial={{ opacity: 1 }}
      exit={{ opacity: 0, scale: 1.15, transition: { duration: 0.25 } }}
    >
      {chars.map((c, i) => (
        <motion.span
          key={i}
          className="manga-text jitter inline-block"
          style={{
            fontSize: size * (1 + (i % 3 === 1 ? 0.12 : 0)),
            color: tone.fill,
            lineHeight: 1,
            textShadow: `0.07em 0.09em 0 ${tone.back}, 0.12em 0.16em 0 #000`,
            ['--rot' as string]: `${(i % 2 ? 6 : -5) + i * 2}deg`,
            animationDelay: `${i * 30}ms`,
            marginLeft: i ? -size * 0.06 : 0,
          }}
          initial={{ opacity: 0, scale: 2.4, y: -size * 0.3 }}
          animate={{ opacity: 1, scale: 1, y: 0 }}
          transition={{ type: 'spring', stiffness: 700, damping: 18, delay: i * 0.07 }}
        >
          {c}
        </motion.span>
      ))}
    </motion.div>
  );
}

/* ───────────── Impact frame (color inversion strobe) ───────────── */

function ImpactFrame({ fx }: { fx: Extract<MangaEntry, { kind: 'impact' }> }) {
  const frames = fx.frames ?? 3;
  const [f, setF] = useState(0);
  useEffect(() => {
    const t = setInterval(() => setF((v) => v + 1), 60);
    return () => clearInterval(t);
  }, []);
  if (f >= frames) return null;
  const duo = fx.mode === 'duo' ? f % 2 === 0 : f % 2 === 1;
  // backdrop-filter reads the page behind this fixed layer (mix-blend-mode would be isolated)
  const filter = duo
    ? 'invert(1) sepia(1) saturate(7) hue-rotate(230deg) contrast(1.3)'
    : 'invert(1) hue-rotate(180deg) saturate(1.6) contrast(1.4)';
  return <div className="absolute inset-0" style={{ backdropFilter: filter, WebkitBackdropFilter: filter }} />;
}

/* ───────────── Title stamp ───────────── */

const STAMP_MAX = { m: 76, l: 120, xl: 168 };
const STAMP_VW = { m: 0.075, l: 0.11, xl: 0.14 };

/** Font size (px) that keeps the stamp inside ~92% of the viewport width. */
function stampSize(text: string, size: 'm' | 'l' | 'xl'): string {
  const vw = window.innerWidth;
  let em = 0;
  for (const ch of text) em += /[\u3000-\u9fff\uff00-\uffef]/.test(ch) ? 1.02 : ch === '!' || ch === ' ' ? 0.42 : 0.8;
  const fit = (vw * 0.92) / Math.max(1, em + 0.3);
  const want = Math.min(STAMP_MAX[size], Math.max(30, vw * STAMP_VW[size] * (size === 'xl' ? 1.25 : 1)));
  return `${Math.round(Math.min(fit, want))}px`;
}

const CJK = /[\u4e00-\u9fff]/;

function Stamp({ fx }: { fx: Extract<MangaEntry, { kind: 'stamp' }> }) {
  const face = CJK.test(fx.text) ? 'var(--font-brush)' : 'var(--font-display)';
  const tone = TONES[fx.tone ?? 'gold'];
  const size = stampSize(fx.text, fx.size ?? 'l');
  return (
    <motion.div
      className="absolute inset-x-0 flex flex-col items-center justify-center"
      style={{ top: fx.y ?? '42%', translate: '0 -50%' }}
      exit={{ opacity: 0, x: 80, skewX: -20, transition: { duration: 0.22, ease: 'easeIn' } }}
    >
      {/* diagonal band */}
      <motion.div
        className="absolute left-[-10%] h-[1.25em] w-[120%]"
        style={{
          fontSize: size,
          rotate: '-6deg',
          background: `linear-gradient(90deg, transparent 0%, rgba(0,0,0,.82) 12%, rgba(0,0,0,.82) 88%, transparent 100%)`,
          boxShadow: `0 -3px 0 ${tone.back}, 0 3px 0 ${tone.back}`,
        }}
        initial={{ scaleX: 0 }}
        animate={{ scaleX: 1 }}
        transition={{ duration: 0.16, ease: [0.2, 1, 0.3, 1] }}
      >
        <div className="halftone absolute inset-0 opacity-25" style={{ color: tone.back }} />
      </motion.div>
      <motion.div
        className="relative"
        style={{ fontSize: size, rotate: '-6deg' }}
        initial={{ scale: 3.2, opacity: 0 }}
        animate={{ scale: 1, opacity: 1 }}
        transition={{ type: 'spring', stiffness: 900, damping: 26, mass: 0.8 }}
      >
        <span
          className="absolute inset-0 whitespace-nowrap"
          style={{
            fontFamily: face,
            color: tone.back,
            WebkitTextStroke: '0.12em #000',
            transform: 'translate(0.07em, 0.09em)',
            lineHeight: 1,
          }}
        >
          {fx.text}
        </span>
        <span
          className="relative whitespace-nowrap"
          style={{
            fontFamily: face,
            color: tone.fill,
            WebkitTextStroke: '0.035em #000',
            lineHeight: 1,
            filter: `drop-shadow(0 0 0.18em ${tone.fill}66)`,
          }}
        >
          {fx.text}
        </span>
        <span
          className="glint absolute inset-0 whitespace-nowrap text-transparent"
          style={{ fontFamily: face, lineHeight: 1 }}
        >
          {fx.text}
        </span>
      </motion.div>
      {fx.sub && (
        <motion.div
          className="manga-text relative mt-[0.4em] whitespace-nowrap"
          style={{
            fontFamily: 'var(--font-brush)',
            fontSize: `calc(${size} * 0.36)`,
            color: '#fff',
            rotate: '-6deg',
          }}
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 0.12, duration: 0.2 }}
        >
          {fx.sub}
        </motion.div>
      )}
    </motion.div>
  );
}

/* ───────────── Defeat freeze-frame ───────────── */

function Freeze({ fx }: { fx: Extract<MangaEntry, { kind: 'freeze' }> }) {
  return (
    <motion.div className="absolute inset-0" initial="hide" animate="show" exit="out">
      <motion.div
        className="absolute inset-0"
        variants={{
          hide: { clipPath: 'inset(0 100% 0 0)' },
          show: { clipPath: 'inset(0 0% 0 0)', transition: { duration: 0.18, ease: 'easeOut' } },
          out: { clipPath: 'inset(0 0% 0 100%)', transition: { duration: 0.35, ease: 'easeIn' } },
        }}
        style={{
          backdropFilter: 'grayscale(1) sepia(0.9) contrast(1.15) brightness(0.8)',
          WebkitBackdropFilter: 'grayscale(1) sepia(0.9) contrast(1.15) brightness(0.8)',
        }}
      />
      <div
        className="absolute inset-0"
        style={{ background: 'radial-gradient(ellipse at center, transparent 40%, rgba(20,10,0,.75) 100%)' }}
      />
      <div className="grain absolute inset-0" />
      {fx.text && (
        <motion.div
          className="manga-text absolute inset-x-0 top-[36%] text-center"
          style={{ fontFamily: 'var(--font-brush)', fontSize: 'clamp(48px, 12vw, 130px)', color: '#e9d6ae' }}
          initial={{ scale: 1.6, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          transition={{ type: 'spring', stiffness: 600, damping: 24, delay: 0.25 }}
        >
          {fx.text}
        </motion.div>
      )}
      <motion.div
        className="absolute"
        style={{ left: 'max(16px, 4vw)', bottom: 'calc(max(16px, 5vh) + var(--safe-bottom))' }}
        initial={{ x: '-120%' }}
        animate={{ x: 0 }}
        transition={{ type: 'spring', stiffness: 260, damping: 26, delay: 0.35 }}
      >
        <ContinueArrow />
      </motion.div>
    </motion.div>
  );
}

function ContinueArrow() {
  return (
    <svg viewBox="0 0 520 96" className="h-auto w-[min(70vw,460px)] drop-shadow-[4px_5px_0_rgba(0,0,0,.6)]">
      <path d="M8 22 H420 V6 L512 48 L420 90 V74 H8 Z" fill="#c9b27a" stroke="#2b1d05" strokeWidth="6" strokeLinejoin="round" />
      <path d="M20 30 H428 V20 L496 48 L428 76 V66 H20 Z" fill="none" stroke="#6b5523" strokeWidth="2" />
      <text
        x="214"
        y="60"
        textAnchor="middle"
        fontFamily="Dela Gothic One, sans-serif"
        fontSize="34"
        fill="#3a2a0a"
        letterSpacing="2"
      >
        TO BE CONTINUED
      </text>
    </svg>
  );
}

/* ───────────── Spotlight ───────────── */

function Spot({ fx }: { fx: Extract<MangaEntry, { kind: 'spot' }> }) {
  const r = fx.r ?? 140;
  return (
    <motion.div
      className="absolute inset-0"
      style={{
        background: `radial-gradient(circle at ${fx.x}px ${fx.y}px, transparent ${r * 0.6}px, rgba(4,2,10,.78) ${r * 1.5}px)`,
      }}
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0, transition: { duration: 0.4 } }}
      transition={{ duration: 0.25 }}
    />
  );
}

function Flash({ fx }: { fx: Extract<MangaEntry, { kind: 'flash' }> }) {
  return (
    <motion.div
      className="absolute inset-0"
      style={{ background: fx.color ?? '#fff' }}
      initial={{ opacity: 0.55 }}
      animate={{ opacity: 0 }}
      transition={{ duration: (fx.duration ?? 260) / 1000 }}
    />
  );
}

/* ───────────── Win amount roll-up ───────────── */

function CountUp({ fx }: { fx: Extract<MangaEntry, { kind: 'count' }> }) {
  const [v, setV] = useState(0);
  const total = fx.duration ?? 2600;
  useEffect(() => {
    const start = performance.now();
    const roll = Math.min(1300, total * 0.5);
    let raf = 0;
    const tick = (now: number) => {
      const k = Math.min(1, (now - start) / roll);
      setV(Math.round(fx.amount * (1 - Math.pow(1 - k, 3))));
      if (k < 1) raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [fx.amount, total]);
  const size = fx.size ?? Math.min(150, Math.max(54, window.innerWidth * 0.11));
  return (
    <motion.div
      className="absolute flex flex-col items-center"
      style={{ left: fx.x ?? '50%', top: fx.y ?? '46%', translate: '-50% -50%' }}
      initial={{ scale: 0.3, opacity: 0 }}
      animate={{ scale: 1, opacity: 1 }}
      exit={{ scale: 1.4, opacity: 0, transition: { duration: 0.3 } }}
      transition={{ type: 'spring', stiffness: 520, damping: 18 }}
    >
      {fx.label && (
        <span className="brush-gold mb-1" style={{ fontSize: size * 0.4 }}>
          {fx.label}
        </span>
      )}
      <span className="relative leading-none" style={{ fontFamily: 'var(--font-num)', fontSize: size }}>
        <span
          className="absolute inset-0"
          style={{ color: '#ff2fd0', WebkitTextStroke: '0.1em #000', transform: 'translate(0.05em, 0.07em)' }}
        >
          +{v.toLocaleString('en-US')}
        </span>
        <span
          className="relative"
          style={{
            background: 'linear-gradient(180deg, #fff6cf 0%, #ffd75a 40%, #e09a1c 65%, #ffe28a 100%)',
            WebkitBackgroundClip: 'text',
            backgroundClip: 'text',
            color: 'transparent',
            filter: 'drop-shadow(0 0 0.2em rgba(255,211,77,.6))',
          }}
        >
          +{v.toLocaleString('en-US')}
        </span>
      </span>
    </motion.div>
  );
}

/* ───────────── Ink splatter ───────────── */

function Ink({ fx }: { fx: Extract<MangaEntry, { kind: 'ink' }> }) {
  const size = fx.size ?? 220;
  const blots = useMemo(() => {
    let seed = fx.id * 7919 + 13;
    const rnd = () => {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    };
    const list: Array<{ cx: number; cy: number; r: number }> = [{ cx: 100, cy: 100, r: 34 }];
    for (let i = 0; i < 26; i++) {
      const a = rnd() * Math.PI * 2;
      const d = 30 + rnd() * 70;
      list.push({ cx: 100 + Math.cos(a) * d, cy: 100 + Math.sin(a) * d, r: 2 + rnd() * (d < 60 ? 16 : 7) });
    }
    const streaks = Array.from({ length: 7 }, () => {
      const a = rnd() * Math.PI * 2;
      const l = 60 + rnd() * 40;
      return { x2: 100 + Math.cos(a) * l, y2: 100 + Math.sin(a) * l, w: 3 + rnd() * 6 };
    });
    return { list, streaks };
  }, [fx.id]);
  const color = fx.color ?? '#0a0506';
  return (
    <motion.svg
      className="absolute"
      viewBox="0 0 200 200"
      style={{ left: fx.x - size / 2, top: fx.y - size / 2, width: size, height: size }}
      initial={{ scale: 0.2, opacity: 0.95, rotate: (fx.id % 7) * 40 }}
      animate={{ scale: 1, opacity: 0.9 }}
      exit={{ opacity: 0, transition: { duration: 0.5 } }}
      transition={{ type: 'spring', stiffness: 900, damping: 28 }}
    >
      {blots.streaks.map((st, i) => (
        <line key={`s${i}`} x1="100" y1="100" x2={st.x2} y2={st.y2} stroke={color} strokeWidth={st.w} strokeLinecap="round" />
      ))}
      {blots.list.map((b, i) => (
        <circle key={i} cx={b.cx} cy={b.cy} r={b.r} fill={color} />
      ))}
    </motion.svg>
  );
}
