import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useMemo, useState } from 'react';
import { pickVariant } from '../variants.js';
import { MANGA_VARIANTS, type MangaEntry, type MangaTone, manga } from './bus.js';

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
      manga.subscribe((raw) => {
        // resolve the variant once so re-renders keep the same look
        const fx = (raw.variant == null
          ? { ...raw, variant: pickVariant(`manga:${raw.kind}`, MANGA_VARIANTS[raw.kind]) }
          : raw) as MangaEntry;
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

/** Small deterministic PRNG so shapes are stable across re-renders of one effect. */
function rng(seed: number): () => number {
  let s = Math.max(1, Math.floor(seed) % 2147483646);
  return () => {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
}

/** Jagged crack polylines radiating from (cx, cy); returns one path string. */
function buildCracks(cx: number, cy: number, reach: number, seed: number, rays = 9): string {
  const rnd = rng(seed);
  let d = '';
  for (let i = 0; i < rays; i++) {
    let a = (i / rays) * Math.PI * 2 + (rnd() - 0.5) * 0.5;
    let x = cx;
    let y = cy;
    d += `M${x.toFixed(1)} ${y.toFixed(1)}`;
    const segs = 5 + Math.floor(rnd() * 3);
    for (let k = 0; k < segs; k++) {
      const len = (reach / segs) * (0.7 + rnd() * 0.7);
      a += (rnd() - 0.5) * 0.7;
      x += Math.cos(a) * len;
      y += Math.sin(a) * len;
      d += `L${x.toFixed(1)} ${y.toFixed(1)}`;
      if (rnd() < 0.3) {
        // short branch
        const ba = a + (rnd() < 0.5 ? -1 : 1) * (0.5 + rnd() * 0.6);
        const bl = len * (0.5 + rnd() * 0.6);
        d += `M${x.toFixed(1)} ${y.toFixed(1)}L${(x + Math.cos(ba) * bl).toFixed(1)} ${(y + Math.sin(ba) * bl).toFixed(1)}M${x.toFixed(1)} ${y.toFixed(1)}`;
      }
    }
  }
  return d;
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

type Fx<K extends MangaEntry['kind']> = Extract<MangaEntry, { kind: K }>;

/* 0 radial focus lines · 1 horizontal motion streaks · 2 zoom burst with concentric rings */
function SpeedLines({ fx }: { fx: Fx<'speedlines'> }) {
  if (fx.variant === 1) return <MotionStreaks fx={fx} />;
  if (fx.variant === 2) return <ZoomBurst fx={fx} />;
  return <FocusLines fx={fx} />;
}

function useFrame3(ms = 60): number {
  const [frame, setFrame] = useState(0);
  useEffect(() => {
    const t = setInterval(() => setFrame((f) => (f + 1) % 3), ms);
    return () => clearInterval(t);
  }, [ms]);
  return frame;
}

function FocusLines({ fx }: { fx: Fx<'speedlines'> }) {
  const frame = useFrame3();
  const w = window.innerWidth;
  const h = window.innerHeight;
  const cx = fx.x ?? w / 2;
  const cy = fx.y ?? h / 2;
  const tone = TONES[fx.tone ?? 'white'];
  const paths = useMemo(
    () => [0, 1, 2].map((i) => buildLines(w, h, cx, cy, fx.density ?? 1, fx.id * 97 + i * 31 + 7)),
    [w, h, cx, cy, fx.density, fx.id],
  );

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

/** Horizontal tapered streaks (thin tail on the left, blunt head on the right). */
function buildStreaks(w: number, h: number, cy: number, density: number, seed: number): string {
  const rnd = rng(seed);
  const n = Math.round(54 * density);
  let d = '';
  for (let i = 0; i < n; i++) {
    let y = rnd() * h;
    // keep the focal band mostly clear so the subject stays readable
    if (Math.abs(y - cy) < h * 0.07) y += (y < cy ? -1 : 1) * h * 0.09;
    const len = w * (0.2 + rnd() * 0.55);
    const x0 = -w * 0.4 + rnd() * w * 1.5;
    const t = 1 + rnd() * 5;
    d += `M${x0.toFixed(1)} ${y.toFixed(1)}L${(x0 + len).toFixed(1)} ${(y - t / 2).toFixed(1)}L${(x0 + len).toFixed(1)} ${(y + t / 2).toFixed(1)}Z`;
  }
  return d;
}

function MotionStreaks({ fx }: { fx: Fx<'speedlines'> }) {
  const frame = useFrame3(50);
  const w = window.innerWidth;
  const h = window.innerHeight;
  const cy = fx.y ?? h / 2;
  const tone = TONES[fx.tone ?? 'white'];
  const dur = (fx.duration ?? DEFAULT_DURATION.speedlines) / 1000;
  const flip = fx.id % 2 === 1;
  const paths = useMemo(
    () => [0, 1, 2].map((i) => buildStreaks(w, h, cy, fx.density ?? 1, fx.id * 131 + i * 17 + 3)),
    [w, h, cy, fx.density, fx.id],
  );
  return (
    <motion.svg
      className="absolute inset-0 h-full w-full"
      viewBox={`0 0 ${w} ${h}`}
      initial={{ opacity: 0, x: (flip ? 1 : -1) * w * 0.25 }}
      animate={{ opacity: 1, x: (flip ? -1 : 1) * w * 0.25 }}
      exit={{ opacity: 0, transition: { duration: 0.12 } }}
      transition={{ x: { duration: dur, ease: 'linear' }, opacity: { duration: 0.08 } }}
      style={{ mixBlendMode: 'screen' }}
    >
      <g transform={flip ? `translate(${w} 0) scale(-1 1)` : undefined}>
        <path d={paths[frame]} fill={tone.line} opacity={0.6} />
        <path d={paths[(frame + 1) % 3]} fill={tone.line} opacity={0.22} />
      </g>
    </motion.svg>
  );
}

/** Short wedge dashes in a ring, pointing at the centre. */
function buildBurst(cx: number, cy: number, inner: number, density: number, seed: number): string {
  const rnd = rng(seed);
  const n = Math.round(72 * density);
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 + rnd() * 0.06;
    const r0 = inner * (1 + rnd() * 1.4);
    const r1 = r0 + 30 + rnd() * 110;
    const sp = (3 + rnd() * 7) / r1;
    d += `M${(cx + Math.cos(a) * r0).toFixed(1)} ${(cy + Math.sin(a) * r0).toFixed(1)}`;
    d += `L${(cx + Math.cos(a - sp) * r1).toFixed(1)} ${(cy + Math.sin(a - sp) * r1).toFixed(1)}`;
    d += `L${(cx + Math.cos(a + sp) * r1).toFixed(1)} ${(cy + Math.sin(a + sp) * r1).toFixed(1)}Z`;
  }
  return d;
}

function ZoomBurst({ fx }: { fx: Fx<'speedlines'> }) {
  const w = window.innerWidth;
  const h = window.innerHeight;
  const cx = fx.x ?? w / 2;
  const cy = fx.y ?? h / 2;
  const tone = TONES[fx.tone ?? 'white'];
  const dur = (fx.duration ?? DEFAULT_DURATION.speedlines) / 1000;
  const m = Math.min(w, h);
  const d = useMemo(() => buildBurst(cx, cy, m * 0.12, fx.density ?? 1, fx.id * 53 + 11), [cx, cy, m, fx.density, fx.id]);
  const ring = m * 0.5;
  return (
    <motion.div className="absolute inset-0" exit={{ opacity: 0, transition: { duration: 0.12 } }} style={{ mixBlendMode: 'screen' }}>
      <motion.svg
        className="absolute inset-0 h-full w-full"
        viewBox={`0 0 ${w} ${h}`}
        style={{ transformOrigin: `${cx}px ${cy}px` }}
        initial={{ scale: 0.45, opacity: 0 }}
        animate={{ scale: 1.7, opacity: [0, 0.85, 0.7, 0] }}
        transition={{ duration: dur, ease: [0.1, 0.7, 0.3, 1] }}
      >
        <path d={d} fill={tone.line} />
      </motion.svg>
      {[0, 1, 2].map((i) => (
        <motion.div
          key={i}
          className="absolute rounded-full"
          style={{
            left: cx - ring / 2,
            top: cy - ring / 2,
            width: ring,
            height: ring,
            border: `${Math.max(2, 7 - i * 2)}px solid ${tone.line}`,
          }}
          initial={{ scale: 0.08, opacity: 0.95 }}
          animate={{ scale: 2.8, opacity: 0 }}
          transition={{ duration: dur * 0.65, delay: dur * 0.16 * i, ease: 'easeOut' }}
        />
      ))}
    </motion.div>
  );
}

/* ───────────── Onomatopoeia (ゴゴゴ / ドドド / ドン) ─────────────
 * 0 pop-scale spring + jitter · 1 slam-down with skew and hard shake · 2 stretch-in with outline echo */

function Sfx({ fx }: { fx: Fx<'sfx'> }) {
  const v = fx.variant ?? 0;
  const tone = TONES[fx.tone ?? 'crimson'];
  const size = fx.size ?? 40;
  const chars = Array.from(fx.text);
  const dur = (fx.duration ?? DEFAULT_DURATION.sfx) / 1000;
  const vertical = !!fx.vertical;
  const animate: Record<string, number | number[]> = {};
  const transition: Record<string, object> = {};
  if (fx.rise) {
    animate.y = -fx.rise;
    transition.y = { duration: dur, ease: 'easeOut' };
  }
  if (v === 1) {
    animate.x = [0, -size * 0.22, size * 0.2, -size * 0.14, size * 0.1, -size * 0.05, 0];
    transition.x = { duration: 0.42, delay: chars.length * 0.045, ease: 'linear' };
  }
  const overlap = -size * 0.06;
  return (
    <motion.div
      className={`absolute flex ${vertical ? 'flex-col items-center' : ''}`}
      style={{ left: fx.x, top: fx.y, translate: '-50% -50%', rotate: `${fx.rotate ?? 0}deg` }}
      initial={{ opacity: 1, x: 0, y: 0 }}
      animate={animate}
      transition={transition}
      exit={{ opacity: 0, scale: v === 2 ? 0.8 : 1.15, transition: { duration: 0.25 } }}
    >
      {chars.map((c, i) => {
        const fontSize = size * (1 + (i % 3 === 1 ? 0.12 : 0));
        const gap = i ? (vertical ? { marginTop: overlap * 2 } : { marginLeft: overlap }) : undefined;
        if (v === 1) {
          return (
            <motion.span
              key={i}
              className="inline-block"
              style={gap}
              initial={{ opacity: 0, y: -size * 0.9, skewX: -28, scale: 1.25 }}
              animate={{ opacity: 1, y: 0, skewX: 0, scale: 1 }}
              transition={{ duration: 0.13, ease: 'easeIn', delay: i * 0.045 }}
            >
              <span
                className="manga-text manga-jitter-hard inline-block"
                style={{
                  fontSize,
                  color: tone.fill,
                  lineHeight: 1,
                  WebkitTextStroke: `0.16em ${tone.back}`,
                  textShadow: `0.1em 0.12em 0 #000, -0.04em -0.04em 0 #000`,
                  ['--rot' as string]: `${(i % 2 ? 9 : -7) - i}deg`,
                  animationDelay: `${i * 40}ms`,
                }}
              >
                {c}
              </span>
            </motion.span>
          );
        }
        if (v === 2) {
          return (
            <motion.span
              key={i}
              className="relative inline-block"
              style={gap}
              initial={{ opacity: 0, scaleX: vertical ? 0.3 : 2.8, scaleY: vertical ? 2.6 : 0.25 }}
              animate={{ opacity: 1, scaleX: 1, scaleY: 1 }}
              transition={{ type: 'spring', stiffness: 520, damping: 15, delay: i * 0.06 }}
            >
              <span
                className="manga-echo absolute inset-0 inline-block"
                style={{
                  fontFamily: 'var(--font-display)',
                  fontSize,
                  lineHeight: 1,
                  color: 'transparent',
                  WebkitTextStroke: `0.045em ${tone.line}`,
                  animationDelay: `${120 + i * 90}ms`,
                }}
              >
                {c}
              </span>
              <span
                className="manga-text relative inline-block"
                style={{
                  fontSize,
                  color: tone.fill,
                  lineHeight: 1,
                  textShadow: `0.05em 0.07em 0 ${tone.back}, 0 0 0.3em ${tone.line}88`,
                  transform: `rotate(${i % 2 ? 4 : -3}deg)`,
                }}
              >
                {c}
              </span>
            </motion.span>
          );
        }
        return (
          <motion.span
            key={i}
            className="inline-block"
            style={gap}
            initial={{ opacity: 0, scale: 2.4, y: -size * 0.3 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            transition={{ type: 'spring', stiffness: 700, damping: 18, delay: i * 0.07 }}
          >
            {/* jitter (CSS transform animation) lives on the inner span so it can't override the pop */}
            <span
              className="manga-text jitter inline-block"
              style={{
                fontSize,
                color: tone.fill,
                lineHeight: 1,
                textShadow: `0.07em 0.09em 0 ${tone.back}, 0.12em 0.16em 0 #000`,
                ['--rot' as string]: `${(i % 2 ? 6 : -5) + i * 2}deg`,
                animationDelay: `${i * 30}ms`,
              }}
            >
              {c}
            </span>
          </motion.span>
        );
      })}
    </motion.div>
  );
}

/* ───────────── Impact frame ─────────────
 * 0 colour-inversion strobe (honours mode invert|duo) · 1 white shock with black crack · 2 halftone mono flash */

function ImpactFrame({ fx }: { fx: Fx<'impact'> }) {
  const frames = fx.frames ?? 3;
  const [f, setF] = useState(0);
  useEffect(() => {
    const t = setInterval(() => setF((v) => v + 1), 60);
    return () => clearInterval(t);
  }, []);
  const w = window.innerWidth;
  const h = window.innerHeight;
  const crack = useMemo(
    () => (fx.variant === 1 ? buildCracks(w * (0.35 + (fx.id % 5) * 0.075), h * 0.45, Math.hypot(w, h) * 0.7, fx.id * 37 + 5, 11) : ''),
    [fx.variant, fx.id, w, h],
  );
  if (f >= frames) return null;

  if (fx.variant === 1) {
    const lit = f % 2 === 0;
    const filter = 'grayscale(1) contrast(2.4) brightness(0.55)';
    return (
      <div className="absolute inset-0">
        {lit ? (
          <div className="absolute inset-0" style={{ background: '#fff', opacity: 0.88 }} />
        ) : (
          <div className="absolute inset-0" style={{ backdropFilter: filter, WebkitBackdropFilter: filter }} />
        )}
        <svg className="absolute inset-0 h-full w-full" viewBox={`0 0 ${w} ${h}`}>
          <path d={crack} fill="none" stroke={lit ? '#000' : '#fff'} strokeWidth={lit ? 5 : 3} strokeLinejoin="bevel" />
        </svg>
      </div>
    );
  }

  if (fx.variant === 2) {
    const neg = f % 2 === 1;
    const filter = neg ? 'grayscale(1) invert(1) contrast(3)' : 'grayscale(1) contrast(3) brightness(1.15)';
    return (
      <div className="absolute inset-0" style={{ backdropFilter: filter, WebkitBackdropFilter: filter }}>
        <div
          className="halftone absolute inset-0"
          style={{ color: neg ? '#fff' : '#000', opacity: 0.55, backgroundSize: '9px 9px', transform: neg ? 'scale(1.6)' : undefined }}
        />
      </div>
    );
  }

  const duo = fx.mode === 'duo' ? f % 2 === 0 : f % 2 === 1;
  // backdrop-filter reads the page behind this fixed layer (mix-blend-mode would be isolated)
  const filter = duo
    ? 'invert(1) sepia(1) saturate(7) hue-rotate(230deg) contrast(1.3)'
    : 'invert(1) hue-rotate(180deg) saturate(1.6) contrast(1.4)';
  return <div className="absolute inset-0" style={{ backdropFilter: filter, WebkitBackdropFilter: filter }} />;
}

/* ───────────── Title stamp ─────────────
 * 0 slam-in on a diagonal band · 1 spin-in with skew over a ray burst · 2 slide-in over a brush swipe */

const STAMP_MAX = { m: 76, l: 120, xl: 168 };
const STAMP_VW = { m: 0.075, l: 0.11, xl: 0.14 };

/** Font size (px) that keeps the stamp inside ~92% of the viewport width. */
function stampSize(text: string, size: 'm' | 'l' | 'xl'): string {
  const vw = window.innerWidth;
  let em = 0;
  // widths measured on the display font (SHOWDOWN!! is 8.3em wide); the extra 0.6em covers outline + tilt
  for (const ch of text) em += /[　-鿿＀-￯]/.test(ch) ? 1.02 : ch === '!' ? 0.36 : ch === ' ' ? 0.42 : 0.96;
  const fit = (vw * 0.92) / Math.max(1, em + 0.6);
  const want = Math.min(STAMP_MAX[size], Math.max(30, vw * STAMP_VW[size] * (size === 'xl' ? 1.25 : 1)));
  return `${Math.round(Math.min(fit, want))}px`;
}

const CJK = /[一-鿿]/;

function StampText({ text, face, tone }: { text: string; face: string; tone: (typeof TONES)[MangaTone] }) {
  return (
    <>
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
        {text}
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
        {text}
      </span>
      <span className="glint absolute inset-0 whitespace-nowrap text-transparent" style={{ fontFamily: face, lineHeight: 1 }}>
        {text}
      </span>
    </>
  );
}

function StampSub({ sub, size, rotate, from }: { sub: string; size: string; rotate: string; from: { x?: number | string; y?: number } }) {
  return (
    <motion.div
      className="manga-text relative mt-[0.4em] whitespace-nowrap"
      style={{ fontFamily: 'var(--font-brush)', fontSize: `calc(${size} * 0.36)`, color: '#fff', rotate }}
      initial={{ opacity: 0, ...from }}
      animate={{ opacity: 1, x: 0, y: 0 }}
      transition={{ delay: 0.12, duration: 0.2 }}
    >
      {sub}
    </motion.div>
  );
}

function Stamp({ fx }: { fx: Fx<'stamp'> }) {
  const face = CJK.test(fx.text) ? 'var(--font-brush)' : 'var(--font-display)';
  const tone = TONES[fx.tone ?? 'gold'];
  const size = stampSize(fx.text, fx.size ?? 'l');

  if (fx.variant === 1) {
    return (
      <motion.div
        className="absolute inset-x-0 flex flex-col items-center justify-center"
        style={{ top: fx.y ?? '42%', translate: '0 -50%' }}
        exit={{ opacity: 0, scale: 0.2, rotate: 40, transition: { duration: 0.22, ease: 'easeIn' } }}
      >
        {/* rotating ray burst */}
        <motion.div
          className="absolute"
          style={{ fontSize: size, width: '4.2em', height: '4.2em', left: '50%', top: '50%', marginLeft: '-2.1em', marginTop: '-2.1em' }}
          initial={{ scale: 0, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          transition={{ duration: 0.22, ease: [0.2, 1, 0.3, 1] }}
        >
          <div
            className="manga-burst-spin absolute inset-0 rounded-full"
            style={{
              background: `repeating-conic-gradient(from 0deg, ${tone.back} 0deg 7deg, transparent 7deg 18deg)`,
              WebkitMaskImage: 'radial-gradient(circle, #000 22%, transparent 70%)',
              maskImage: 'radial-gradient(circle, #000 22%, transparent 70%)',
              opacity: 0.85,
            }}
          />
        </motion.div>
        <motion.div
          className="relative"
          style={{ fontSize: size }}
          initial={{ scale: 0.15, rotate: -200, skewX: 35, opacity: 0 }}
          animate={{ scale: 1, rotate: 4, skewX: -8, opacity: 1 }}
          transition={{ type: 'spring', stiffness: 360, damping: 20 }}
        >
          <StampText text={fx.text} face={face} tone={tone} />
        </motion.div>
        {fx.sub && <StampSub sub={fx.sub} size={size} rotate="4deg" from={{ y: -14 }} />}
      </motion.div>
    );
  }

  if (fx.variant === 2) {
    return (
      <motion.div
        className="absolute inset-x-0 flex flex-col items-center justify-center"
        style={{ top: fx.y ?? '42%', translate: '0 -50%' }}
        exit={{ opacity: 0, x: '-40vw', skewX: 25, transition: { duration: 0.22, ease: 'easeIn' } }}
      >
        <BrushSwipe size={size} color={tone.back} seed={fx.id} />
        <motion.div
          className="relative"
          style={{ fontSize: size, rotate: '-2deg' }}
          initial={{ x: '70vw', skewX: -32, opacity: 0 }}
          animate={{ x: 0, skewX: 0, opacity: 1 }}
          transition={{ type: 'spring', stiffness: 520, damping: 30, delay: 0.06 }}
        >
          <StampText text={fx.text} face={face} tone={tone} />
        </motion.div>
        {fx.sub && <StampSub sub={fx.sub} size={size} rotate="-2deg" from={{ x: '-30vw' }} />}
      </motion.div>
    );
  }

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
        <StampText text={fx.text} face={face} tone={tone} />
      </motion.div>
      {fx.sub && <StampSub sub={fx.sub} size={size} rotate="-6deg" from={{ y: 14 }} />}
    </motion.div>
  );
}

/** Ragged dry-brush stroke revealed left→right behind a stamp. */
function BrushSwipe({ size, color, seed }: { size: string; color: string; seed: number }) {
  const { body, dry } = useMemo(() => {
    const rnd = rng(seed * 71 + 9);
    const top: string[] = [];
    const bot: string[] = [];
    for (let x = 0; x <= 1000; x += 40) {
      const taper = x > 860 ? (x - 860) / 140 : 0;
      top.push(`${x} ${(22 + rnd() * 10 + taper * 30).toFixed(1)}`);
      bot.unshift(`${x} ${(100 - rnd() * 10 - taper * 34).toFixed(1)}`);
    }
    const lines = Array.from({ length: 7 }, () => {
      const y = 30 + rnd() * 60;
      const x0 = 300 + rnd() * 500;
      return { y, x0, x1: Math.min(1000, x0 + 120 + rnd() * 260), w: 1 + rnd() * 2.5 };
    });
    return { body: `M${top.join('L')}L${bot.join('L')}Z`, dry: lines };
  }, [seed]);
  return (
    <motion.div
      className="absolute left-[-6%] w-[112%]"
      style={{ fontSize: size, height: '1.6em', rotate: '-2deg' }}
      initial={{ clipPath: 'inset(0 100% 0 0)' }}
      animate={{ clipPath: 'inset(0 0% 0 0)' }}
      transition={{ duration: 0.24, ease: [0.3, 0.9, 0.3, 1] }}
    >
      <svg viewBox="0 0 1000 120" preserveAspectRatio="none" className="h-full w-full" style={{ filter: 'drop-shadow(0.06em 0.08em 0 #000)' }}>
        <path d={body} fill={color} />
        {dry.map((l, i) => (
          <line key={i} x1={l.x0} y1={l.y} x2={l.x1} y2={l.y} stroke="#000" strokeOpacity={0.45} strokeWidth={l.w} />
        ))}
      </svg>
    </motion.div>
  );
}

/* ───────────── Defeat freeze-frame ─────────────
 * 0 sepia wipe + vignette · 1 cracked-glass grey · 2 sepia page torn in two */

function Freeze({ fx }: { fx: Fx<'freeze'> }) {
  if (fx.variant === 1) return <FreezeCracked fx={fx} />;
  if (fx.variant === 2) return <FreezeTorn fx={fx} />;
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
      <ContinueBadge />
    </motion.div>
  );
}

function ContinueBadge() {
  return (
    <motion.div
      className="absolute"
      style={{ left: 'max(16px, 4vw)', bottom: 'calc(max(16px, 5vh) + var(--safe-bottom))' }}
      initial={{ x: '-120%' }}
      animate={{ x: 0 }}
      exit={{ opacity: 0, transition: { duration: 0.25 } }}
      transition={{ type: 'spring', stiffness: 260, damping: 26, delay: 0.35 }}
    >
      <ContinueArrow />
    </motion.div>
  );
}

function FreezeCracked({ fx }: { fx: Fx<'freeze'> }) {
  const w = window.innerWidth;
  const h = window.innerHeight;
  const { rays, rings } = useMemo(() => {
    const cx = w * (0.42 + (fx.id % 4) * 0.05);
    const cy = h * 0.4;
    const reach = Math.hypot(w, h) * 0.75;
    // concentric fracture rings: jagged loops at a few radii
    const rnd = rng(fx.id * 13 + 1);
    let ringD = '';
    for (const rr of [0.07, 0.16, 0.3]) {
      const R = Math.min(w, h) * rr;
      const n = 10;
      for (let k = 0; k <= n; k++) {
        const a = (k / n) * Math.PI * 2;
        const r = R * (0.85 + rnd() * 0.3);
        ringD += `${k ? 'L' : 'M'}${(cx + Math.cos(a) * r).toFixed(1)} ${(cy + Math.sin(a) * r).toFixed(1)}`;
      }
    }
    return { rays: buildCracks(cx, cy, reach, fx.id * 29 + 3, 12), rings: ringD };
  }, [fx.id, w, h]);
  const gray = 'grayscale(1) contrast(1.35) brightness(0.7)';
  return (
    <motion.div className="absolute inset-0" exit={{ opacity: 0, transition: { duration: 0.35 } }}>
      <motion.div
        className="absolute inset-0"
        style={{ backdropFilter: gray, WebkitBackdropFilter: gray }}
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ duration: 0.06 }}
      />
      <div className="absolute inset-0" style={{ background: 'radial-gradient(ellipse at center, transparent 45%, rgba(0,0,0,.7) 100%)' }} />
      <motion.div className="absolute inset-0 bg-white" initial={{ opacity: 0.9 }} animate={{ opacity: 0 }} transition={{ duration: 0.3 }} />
      <svg className="absolute inset-0 h-full w-full" viewBox={`0 0 ${w} ${h}`} fill="none" strokeLinejoin="bevel">
        {[
          { d: rays, s: 'rgba(0,0,0,.55)', sw: 4.5 },
          { d: rays, s: 'rgba(255,255,255,.9)', sw: 1.6 },
          { d: rings, s: 'rgba(0,0,0,.5)', sw: 3.5 },
          { d: rings, s: 'rgba(255,255,255,.75)', sw: 1.2 },
        ].map((p, i) => (
          <motion.path
            key={i}
            d={p.d}
            stroke={p.s}
            strokeWidth={p.sw}
            initial={{ pathLength: 0 }}
            animate={{ pathLength: 1 }}
            transition={{ duration: i < 2 ? 0.28 : 0.35, delay: i < 2 ? 0.02 : 0.18, ease: 'easeOut' }}
          />
        ))}
      </svg>
      <div className="grain absolute inset-0" />
      {fx.text && (
        <motion.div
          className="manga-text absolute inset-x-0 top-[36%] text-center"
          style={{ fontFamily: 'var(--font-brush)', fontSize: 'clamp(48px, 12vw, 130px)', color: '#e6e6e6' }}
          initial={{ opacity: 0, x: 0, scale: 1.2 }}
          animate={{ opacity: 1, scale: 1, x: [0, -14, 12, -8, 6, -3, 0] }}
          transition={{ opacity: { duration: 0.05, delay: 0.22 }, scale: { duration: 0.12, delay: 0.22 }, x: { duration: 0.45, delay: 0.25 } }}
        >
          {fx.text}
        </motion.div>
      )}
      <ContinueBadge />
    </motion.div>
  );
}

function FreezeTorn({ fx }: { fx: Fx<'freeze'> }) {
  const { topClip, botClip, topEdge, botEdge } = useMemo(() => {
    const rnd = rng(fx.id * 17 + 7);
    const pts: Array<[number, number]> = [];
    for (let x = 0; x <= 100; x += 4) pts.push([x, 50 + (rnd() - 0.5) * 7]);
    const gap = 1.1;
    const fmt = (p: Array<[number, number]>, dy: number) => p.map(([x, y]) => `${x}% ${(y + dy).toFixed(2)}%`).join(', ');
    const rev = [...pts].reverse();
    return {
      topClip: `polygon(0 0, 100% 0, ${fmt(rev, 0)})`,
      botClip: `polygon(${fmt(pts, gap)}, 100% 100%, 0 100%)`,
      topEdge: pts.map(([x, y]) => `${x},${y.toFixed(2)}`).join(' '),
      botEdge: pts.map(([x, y]) => `${x},${(y + gap).toFixed(2)}`).join(' '),
    };
  }, [fx.id]);
  const sepia = 'grayscale(1) sepia(1) contrast(1.2) brightness(0.78)';
  const half = (clip: string, edge: string, from: string) => (
    <motion.div
      className="absolute inset-0"
      initial={{ y: from }}
      animate={{ y: '0%' }}
      exit={{ y: from, transition: { duration: 0.35, ease: 'easeIn' } }}
      transition={{ duration: 0.26, ease: [0.25, 1, 0.4, 1] }}
    >
      <div
        className="absolute inset-0"
        style={{ clipPath: clip, WebkitClipPath: clip, backdropFilter: sepia, WebkitBackdropFilter: sepia, background: 'rgba(90,55,15,.18)' }}
      />
      <svg className="absolute inset-0 h-full w-full" viewBox="0 0 100 100" preserveAspectRatio="none">
        <polyline points={edge} fill="none" stroke="#f1e2bd" strokeWidth={3} vectorEffect="non-scaling-stroke" />
      </svg>
    </motion.div>
  );
  return (
    <motion.div className="absolute inset-0" exit={{ opacity: 0, transition: { duration: 0.4 } }}>
      {half(topClip, topEdge, '-100%')}
      {half(botClip, botEdge, '100%')}
      <div className="grain absolute inset-0" />
      {fx.text && (
        <motion.div
          className="absolute inset-x-0 top-[34%] flex justify-center"
          initial={{ opacity: 0, rotate: -14, y: -40 }}
          animate={{ opacity: 1, rotate: -4, y: 0 }}
          transition={{ type: 'spring', stiffness: 420, damping: 18, delay: 0.3 }}
        >
          <span
            className="manga-text px-[0.3em]"
            style={{
              fontFamily: 'var(--font-brush)',
              fontSize: 'clamp(44px, 11vw, 120px)',
              color: '#f1dfb4',
              background: 'rgba(30,15,0,.72)',
              boxShadow: '0 0 0 3px #f1e2bd, 0.1em 0.12em 0 #000',
            }}
          >
            {fx.text}
          </span>
        </motion.div>
      )}
      <ContinueBadge />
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

/* ───────────── Spotlight ─────────────
 * 0 soft circle · 1 diamond iris closing in · 2 two stage beams converging */

function Spot({ fx }: { fx: Fx<'spot'> }) {
  const r = fx.r ?? 140;
  if (fx.variant === 1) return <SpotIris fx={fx} r={r} />;
  if (fx.variant === 2) return <SpotBeams fx={fx} r={r} />;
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

function SpotIris({ fx, r }: { fx: Fx<'spot'>; r: number }) {
  const w = window.innerWidth;
  const h = window.innerHeight;
  const diamond = (k: number) => `M${fx.x} ${fx.y - k}L${fx.x + k} ${fx.y}L${fx.x} ${fx.y + k}L${fx.x - k} ${fx.y}Z`;
  const outer = `M0 0H${w}V${h}H0Z`;
  const big = Math.hypot(w, h);
  const k = r * 1.15;
  const ease = [0.2, 1, 0.3, 1] as const;
  return (
    <motion.svg
      className="absolute inset-0 h-full w-full"
      viewBox={`0 0 ${w} ${h}`}
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0, transition: { duration: 0.4 } }}
      transition={{ duration: 0.12 }}
    >
      <motion.path
        fillRule="evenodd"
        fill="rgba(4,2,10,.8)"
        initial={{ d: outer + diamond(big) }}
        animate={{ d: outer + diamond(k) }}
        transition={{ duration: 0.45, ease }}
      />
      <motion.path
        fill="none"
        stroke="#ffd97a"
        strokeWidth={3}
        initial={{ d: diamond(big) }}
        animate={{ d: diamond(k) }}
        transition={{ duration: 0.45, ease }}
      />
      <motion.path
        fill="none"
        stroke="#c8102e"
        strokeWidth={2}
        initial={{ d: diamond(big * 1.1), opacity: 0 }}
        animate={{ d: diamond(k * 1.12), opacity: 1 }}
        transition={{ duration: 0.5, ease, delay: 0.05 }}
      />
    </motion.svg>
  );
}

function SpotBeams({ fx, r }: { fx: Fx<'spot'>; r: number }) {
  const w = window.innerWidth;
  const sources = [
    { x: w * 0.06, y: -10, swing: -30 },
    { x: w * 0.94, y: -10, swing: 30 },
  ];
  return (
    <motion.div
      className="absolute inset-0"
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0, transition: { duration: 0.4 } }}
      transition={{ duration: 0.2 }}
    >
      <div
        className="absolute inset-0"
        style={{ background: `radial-gradient(circle at ${fx.x}px ${fx.y}px, transparent ${r * 0.45}px, rgba(4,2,10,.72) ${r * 2.2}px)` }}
      />
      {sources.map((s, i) => {
        const dx = fx.x - s.x;
        const dy = fx.y - s.y;
        const len = Math.hypot(dx, dy) * 1.12;
        const ang = (Math.atan2(dy, dx) * 180) / Math.PI;
        const spread = r * 2.2;
        return (
          <motion.div
            key={i}
            className="absolute"
            style={{
              left: s.x,
              top: s.y - spread / 2,
              width: len,
              height: spread,
              transformOrigin: '0 50%',
              clipPath: 'polygon(0 47%, 100% 0, 100% 100%, 0 53%)',
              background: 'linear-gradient(90deg, rgba(255,240,200,.05) 0%, rgba(255,236,180,.3) 85%, rgba(255,236,180,0) 100%)',
              mixBlendMode: 'screen',
            }}
            initial={{ rotate: ang + s.swing }}
            animate={{ rotate: ang }}
            transition={{ duration: 0.5, ease: [0.3, 1.3, 0.4, 1], delay: i * 0.08 }}
          />
        );
      })}
      <motion.div
        className="absolute rounded-full"
        style={{
          left: fx.x - r,
          top: fx.y - r * 0.55,
          width: r * 2,
          height: r * 1.1,
          background: 'radial-gradient(ellipse, rgba(255,240,200,.28) 0%, transparent 70%)',
        }}
        initial={{ opacity: 0, scale: 0.6 }}
        animate={{ opacity: 1, scale: 1 }}
        transition={{ delay: 0.3, duration: 0.25 }}
      />
    </motion.div>
  );
}

/* ───────────── Flash ─────────────
 * 0 plain full-screen fade · 1 radial bloom from the centre · 2 horizontal scanline flash */

function Flash({ fx }: { fx: Fx<'flash'> }) {
  const color = fx.color ?? '#fff';
  const dur = (fx.duration ?? DEFAULT_DURATION.flash) / 1000;
  if (fx.variant === 1) {
    return (
      <motion.div
        className="absolute inset-0"
        style={{ background: `radial-gradient(circle at 50% 50%, ${color} 0%, ${color} 18%, transparent 62%)` }}
        initial={{ opacity: 0.85, scale: 0.35 }}
        animate={{ opacity: 0, scale: 2.2 }}
        transition={{ duration: dur, ease: 'easeOut' }}
      />
    );
  }
  if (fx.variant === 2) {
    return (
      <motion.div
        className="absolute inset-0"
        style={{ background: `repeating-linear-gradient(0deg, ${color} 0px, ${color} 3px, transparent 3px, transparent 7px)` }}
        initial={{ opacity: 0.8, scaleY: 0.03 }}
        animate={{ opacity: 0, scaleY: 1 }}
        transition={{ duration: dur, ease: [0.1, 0.8, 0.3, 1] }}
      />
    );
  }
  return (
    <motion.div
      className="absolute inset-0"
      style={{ background: color }}
      initial={{ opacity: 0.55 }}
      animate={{ opacity: 0 }}
      transition={{ duration: dur }}
    />
  );
}

/* ───────────── Win amount ─────────────
 * 0 gold count-up roll · 1 slot-machine reels landing left→right · 2 punch-in steps with shake over a ray burst */

function CountUp({ fx }: { fx: Fx<'count'> }) {
  const size = fx.size ?? Math.min(150, Math.max(54, window.innerWidth * 0.11));
  const label = fx.label && (
    <span className="brush-gold mb-1" style={{ fontSize: size * 0.4 }}>
      {fx.label}
    </span>
  );
  const pos = { left: fx.x ?? '50%', top: fx.y ?? '46%', translate: '-50% -50%' };
  if (fx.variant === 1) {
    return (
      <motion.div
        className="absolute flex flex-col items-center"
        style={pos}
        initial={{ y: 40, opacity: 0 }}
        animate={{ y: 0, opacity: 1 }}
        exit={{ y: -30, opacity: 0, transition: { duration: 0.3 } }}
        transition={{ duration: 0.2, ease: 'easeOut' }}
      >
        {label}
        <SlotNumber amount={fx.amount} size={size} total={fx.duration ?? DEFAULT_DURATION.count} />
      </motion.div>
    );
  }
  if (fx.variant === 2) {
    return (
      <motion.div
        className="absolute flex flex-col items-center"
        style={pos}
        exit={{ scale: 0.6, opacity: 0, rotate: -10, transition: { duration: 0.25 } }}
      >
        {label}
        <PunchNumber amount={fx.amount} size={size} total={fx.duration ?? DEFAULT_DURATION.count} />
      </motion.div>
    );
  }
  return (
    <motion.div
      className="absolute flex flex-col items-center"
      style={pos}
      initial={{ scale: 0.3, opacity: 0 }}
      animate={{ scale: 1, opacity: 1 }}
      exit={{ scale: 1.4, opacity: 0, transition: { duration: 0.3 } }}
      transition={{ type: 'spring', stiffness: 520, damping: 18 }}
    >
      {label}
      <RollNumber amount={fx.amount} size={size} total={fx.duration ?? DEFAULT_DURATION.count} />
    </motion.div>
  );
}

const GOLD_TEXT = {
  background: 'linear-gradient(180deg, #fff6cf 0%, #ffd75a 40%, #e09a1c 65%, #ffe28a 100%)',
  WebkitBackgroundClip: 'text',
  backgroundClip: 'text',
  color: 'transparent',
} as const;

function RollNumber({ amount, size, total }: { amount: number; size: number; total: number }) {
  const [v, setV] = useState(0);
  useEffect(() => {
    const start = performance.now();
    const roll = Math.min(1300, total * 0.5);
    let raf = 0;
    const tick = (now: number) => {
      const k = Math.min(1, (now - start) / roll);
      setV(Math.round(amount * (1 - Math.pow(1 - k, 3))));
      if (k < 1) raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [amount, total]);
  return (
    <span className="relative leading-none" style={{ fontFamily: 'var(--font-num)', fontSize: size }}>
      <span
        className="absolute inset-0"
        style={{ color: '#ff2fd0', WebkitTextStroke: '0.1em #000', transform: 'translate(0.05em, 0.07em)' }}
      >
        +{v.toLocaleString('en-US')}
      </span>
      <span className="relative" style={{ ...GOLD_TEXT, filter: 'drop-shadow(0 0 0.2em rgba(255,211,77,.6))' }}>
        +{v.toLocaleString('en-US')}
      </span>
    </span>
  );
}

function SlotNumber({ amount, size, total }: { amount: number; size: number; total: number }) {
  const chars = Array.from(`+${amount.toLocaleString('en-US')}`);
  const nDigits = chars.filter((c) => /\d/.test(c)).length;
  const roll = Math.min(1500, total * 0.55) / 1000;
  let order = 0;
  return (
    <span
      className="flex items-center leading-none"
      style={{ fontFamily: 'var(--font-num)', fontSize: size, filter: 'drop-shadow(0.05em 0.07em 0 #000)' }}
    >
      {chars.map((c, i) => {
        if (!/\d/.test(c)) {
          return (
            <span key={i} style={{ ...GOLD_TEXT, margin: '0 0.02em' }}>
              {c}
            </span>
          );
        }
        const o = order++;
        const d = Number(c);
        const cycles = 2 + o;
        const reel = Array.from({ length: cycles * 10 + d + 1 }, (_, k) => k % 10);
        return (
          <span
            key={i}
            className="relative inline-block overflow-hidden tabular-nums"
            style={{
              height: '1.1em',
              margin: '0 0.03em',
              padding: '0 0.06em',
              background: 'linear-gradient(180deg, #1a0003 0%, #3a0a10 50%, #1a0003 100%)',
              border: '0.04em solid #ffd75a',
              borderRadius: '0.1em',
            }}
          >
            <motion.span
              className="flex flex-col"
              initial={{ y: '0em' }}
              animate={{ y: `${-(reel.length - 1) * 1.1}em` }}
              transition={{ duration: roll * (0.5 + (0.5 * (o + 1)) / Math.max(1, nDigits)), ease: [0.2, 0.6, 0.25, 1.04] }}
            >
              {reel.map((n, k) => (
                <span key={k} style={{ ...GOLD_TEXT, height: '1.1em', lineHeight: '1.1em', display: 'block', textAlign: 'center' }}>
                  {n}
                </span>
              ))}
            </motion.span>
          </span>
        );
      })}
    </span>
  );
}

function PunchNumber({ amount, size, total }: { amount: number; size: number; total: number }) {
  const [step, setStep] = useState(0);
  const fractions = [0.18, 0.42, 0.7, 1];
  useEffect(() => {
    const roll = Math.min(1300, total * 0.5);
    const ts = fractions.map((_, i) => window.setTimeout(() => setStep(i + 1), (roll * i) / (fractions.length - 1) + 40));
    return () => ts.forEach(clearTimeout);
  }, [total]);
  const v = step ? Math.round(amount * fractions[step - 1]) : 0;
  const last = step === fractions.length;
  return (
    <span className="relative flex items-center justify-center leading-none" style={{ fontFamily: 'var(--font-num)', fontSize: size }}>
      <span
        className="manga-burst-spin absolute rounded-full"
        style={{
          width: '3.4em',
          height: '3.4em',
          left: '50%',
          top: '50%',
          marginLeft: '-1.7em',
          marginTop: '-1.7em',
          background: 'repeating-conic-gradient(from 0deg, rgba(255,215,90,.55) 0deg 6deg, transparent 6deg 15deg)',
          WebkitMaskImage: 'radial-gradient(circle, #000 25%, transparent 68%)',
          maskImage: 'radial-gradient(circle, #000 25%, transparent 68%)',
        }}
      />
      {step > 0 && (
        <motion.span
          key={step}
          className="relative"
          initial={{ scale: last ? 2 : 1.5, rotate: step % 2 ? -8 : 7, x: 0 }}
          animate={{ scale: 1, rotate: last ? -4 : 0, x: [0, -size * 0.12, size * 0.1, -size * 0.06, 0] }}
          transition={{ scale: { type: 'spring', stiffness: 900, damping: 22 }, rotate: { duration: 0.15 }, x: { duration: 0.28 } }}
          style={{
            color: last ? '#fff6cf' : '#ffffff',
            WebkitTextStroke: '0.07em #c8102e',
            paintOrder: 'stroke fill',
            textShadow: '0.06em 0.08em 0 #000, 0 0 0.3em rgba(255,60,80,.55)',
          }}
        >
          +{v.toLocaleString('en-US')}
        </motion.span>
      )}
    </span>
  );
}

/* ───────────── Ink ─────────────
 * 0 round splat with streaks · 1 calligraphic brush swipe drawn on · 2 blot with drips running down */

function Ink({ fx }: { fx: Fx<'ink'> }) {
  const size = fx.size ?? 220;
  const color = fx.color ?? '#0a0506';
  const box = { left: fx.x - size / 2, top: fx.y - size / 2, width: size, height: size };
  if (fx.variant === 1) return <InkSwipe fx={fx} box={box} color={color} />;
  if (fx.variant === 2) return <InkDrip fx={fx} box={box} color={color} />;
  return <InkSplat fx={fx} box={box} color={color} />;
}

type InkProps = { fx: Fx<'ink'>; box: { left: number; top: number; width: number; height: number }; color: string };

function InkSplat({ fx, box, color }: InkProps) {
  const blots = useMemo(() => {
    const rnd = rng(fx.id * 7919 + 13);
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
  return (
    <motion.svg
      className="absolute"
      viewBox="0 0 200 200"
      style={box}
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

function InkSwipe({ fx, box, color }: InkProps) {
  const strokes = useMemo(() => {
    const rnd = rng(fx.id * 4271 + 3);
    const bend = 30 + rnd() * 50;
    const path = (dy: number) =>
      `M${14 + rnd() * 8} ${128 + dy}C${60} ${128 - bend + dy} ${120} ${70 + dy + rnd() * 10} ${186 - rnd() * 10} ${84 + dy * 0.6}`;
    const list = [{ d: path(0), w: 30, end: 1, delay: 0 }];
    for (let i = 0; i < 9; i++) {
      const dy = (rnd() - 0.5) * 34;
      list.push({ d: path(dy), w: 2 + rnd() * 6, end: 0.75 + rnd() * 0.25, delay: rnd() * 0.05 });
    }
    const drops = Array.from({ length: 5 }, () => ({ cx: 170 + rnd() * 26, cy: 60 + rnd() * 40, r: 1.5 + rnd() * 3.5 }));
    return { list, drops };
  }, [fx.id]);
  return (
    <motion.svg
      className="absolute"
      viewBox="0 0 200 200"
      style={{ ...box, rotate: `${(fx.id % 5) * 18 - 36}deg` }}
      initial={{ opacity: 0.95 }}
      animate={{ opacity: 0.92 }}
      exit={{ opacity: 0, transition: { duration: 0.5 } }}
      fill="none"
      strokeLinecap="round"
    >
      {strokes.list.map((s, i) => (
        <motion.path
          key={i}
          d={s.d}
          stroke={color}
          strokeWidth={s.w}
          initial={{ pathLength: 0 }}
          animate={{ pathLength: s.end }}
          transition={{ duration: 0.22, delay: s.delay, ease: [0.3, 0.8, 0.4, 1] }}
        />
      ))}
      {strokes.drops.map((d, i) => (
        <motion.circle
          key={`d${i}`}
          cx={d.cx}
          cy={d.cy}
          r={d.r}
          fill={color}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          transition={{ delay: 0.2 + i * 0.02, duration: 0.05 }}
        />
      ))}
    </motion.svg>
  );
}

function InkDrip({ fx, box, color }: InkProps) {
  const shape = useMemo(() => {
    const rnd = rng(fx.id * 389 + 17);
    const blobs: Array<{ cx: number; cy: number; rx: number; ry: number }> = [{ cx: 100, cy: 62, rx: 46, ry: 26 }];
    for (let i = 0; i < 12; i++) {
      const a = rnd() * Math.PI * 2;
      const d = 30 + rnd() * 40;
      const r = 3 + rnd() * 10;
      blobs.push({ cx: 100 + Math.cos(a) * d * 1.3, cy: 62 + Math.sin(a) * d * 0.6, rx: r, ry: r * 0.8 });
    }
    const drips = Array.from({ length: 7 }, (_, i) => {
      const x = 62 + i * 12.5 + (rnd() - 0.5) * 6;
      const w = 3 + rnd() * 7;
      return { x, y0: 70 + rnd() * 10, y1: 110 + rnd() * 78, w, delay: 0.08 + rnd() * 0.2, dur: 0.45 + rnd() * 0.5 };
    });
    return { blobs, drips };
  }, [fx.id]);
  return (
    <motion.svg
      className="absolute"
      viewBox="0 0 200 200"
      style={box}
      initial={{ scale: 0.4, opacity: 0.95 }}
      animate={{ scale: 1, opacity: 0.92 }}
      exit={{ opacity: 0, transition: { duration: 0.5 } }}
      transition={{ scale: { type: 'spring', stiffness: 800, damping: 24 } }}
    >
      {shape.blobs.map((b, i) => (
        <ellipse key={i} cx={b.cx} cy={b.cy} rx={b.rx} ry={b.ry} fill={color} />
      ))}
      {shape.drips.map((d, i) => (
        <g key={`d${i}`}>
          <motion.path
            d={`M${d.x.toFixed(1)} ${d.y0.toFixed(1)}L${d.x.toFixed(1)} ${d.y1.toFixed(1)}`}
            stroke={color}
            strokeWidth={d.w}
            strokeLinecap="round"
            fill="none"
            initial={{ pathLength: 0 }}
            animate={{ pathLength: 1 }}
            transition={{ duration: d.dur, delay: d.delay, ease: 'easeIn' }}
          />
          <motion.circle
            cx={d.x}
            cy={d.y1 + d.w * 0.4}
            r={d.w * 0.75}
            fill={color}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            transition={{ delay: d.delay + d.dur, duration: 0.05 }}
          />
        </g>
      ))}
    </motion.svg>
  );
}
