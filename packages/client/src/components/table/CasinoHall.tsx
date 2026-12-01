import { memo, useEffect, useRef, useState } from 'react';
import { useFxTier } from '../../utils/perf.js';

/**
 * Macau casino floor behind the table, drawn as an American-comic background
 * panel: flat saturated colour, heavy ink outlines, cel-shaded two-tone forms,
 * hard-edged light cones, Ben-Day dot shading and a jagged burst behind the
 * dealer. Sunburst ceiling with downlights, inked slot banks, cream columns,
 * a patterned carpet, silhouetted players at distant tables, comic-lettered
 * signs and a progressive-jackpot board.
 *
 * Perf: every layer is its own compositor layer, rasterised once. There are
 * no blur / glow filters anywhere; the only moving bits (chasing marquee
 * bulbs, sparkles, jackpot ticker) live in their own small SVG.
 */

type Part = 'static' | 'anim';

const W = 1600;
const H = 900;
const VP = { x: 800, y: 260 };
const CEIL = 118;
const WALL = 345;
const INK = '#0b0710';

/** Visible slice of the 1600×900 artboard for the current screen aspect. */
interface Layout {
  L: number;
  R: number;
  vw: number;
  /** element scale for narrow screens */
  s: number;
}

function layoutFor(w: number, h: number): Layout {
  const vw = Math.min(W, H * (w / Math.max(1, h)));
  return { L: W / 2 - vw / 2, R: W / 2 + vw / 2, vw, s: Math.max(0.62, Math.min(1, vw / 1100)) };
}

function useLayout(): Layout {
  const [l, setL] = useState(() => layoutFor(window.innerWidth, window.innerHeight));
  useEffect(() => {
    const on = () => setL(layoutFor(window.innerWidth, window.innerHeight));
    window.addEventListener('resize', on);
    return () => window.removeEventListener('resize', on);
  }, []);
  return l;
}

/** x at fraction f (0 = left edge, 1 = right edge) of the visible slice */
const at = (l: Layout, f: number) => l.L + l.vw * f;

const SCREEN = ['#ff3ad8', '#2de2ff', '#ffe14d', '#ff4d5e', '#9a6aff', '#3dffa8'];

/** Jagged comic burst. */
function burst(cx: number, cy: number, r0: number, r1: number, n: number): string {
  let d = '';
  for (let i = 0; i < n * 2; i++) {
    const a = (i / (n * 2)) * Math.PI * 2 - Math.PI / 2;
    const r = i % 2 ? r0 : r1 * (i % 4 === 0 ? 1 : 0.84);
    d += `${i ? 'L' : 'M'}${(cx + Math.cos(a) * r).toFixed(1)} ${(cy + Math.sin(a) * r).toFixed(1)}`;
  }
  return d + 'Z';
}

/** Four-point comic sparkle. */
const sparkle = (x: number, y: number, r: number) =>
  `M${x} ${y - r} L${x + r * 0.22} ${y - r * 0.22} L${x + r} ${y} L${x + r * 0.22} ${y + r * 0.22} L${x} ${y + r} L${x - r * 0.22} ${y + r * 0.22} L${x - r} ${y} L${x - r * 0.22} ${y - r * 0.22} Z`;

/* ───────────────────────── far layer pieces ───────────────────────── */

function SlotBank({ cx, y, n, k }: { cx: number; y: number; n: number; k: number }) {
  const w = 36 * k;
  const gap = 42 * k;
  const x0 = cx - ((n - 1) * gap) / 2;
  return (
    <g stroke={INK} strokeLinejoin="round">
      {Array.from({ length: n }, (_, i) => {
        const x = x0 + i * gap - w / 2;
        const c = SCREEN[(i * 2 + Math.round(cx / 97)) % SCREEN.length];
        const wheel = i % 3 === 1;
        return (
          <g key={i}>
            {/* topper */}
            <rect x={x - 2 * k} y={y - 30 * k} width={w + 4 * k} height={26 * k} rx={10 * k} fill={c} strokeWidth={2.5} />
            <rect x={x + 4 * k} y={y - 27 * k} width={w - 14 * k} height={5 * k} rx={2 * k} fill="#fff" stroke="none" opacity={0.7} />
            {wheel ? (
              <circle cx={x + w / 2} cy={y - 17 * k} r={10 * k} fill="#fff6c0" strokeWidth={2} />
            ) : (
              <rect x={x + 6 * k} y={y - 22 * k} width={w - 12 * k} height={11 * k} rx={2 * k} fill="#fff6c0" strokeWidth={1.6} />
            )}
            {/* cabinet: two-tone cel shading */}
            <rect x={x} y={y} width={w} height={84 * k} rx={4 * k} fill="#3a2a6a" strokeWidth={2.5} />
            <rect x={x + w * 0.62} y={y + 2} width={w * 0.38 - 2} height={84 * k - 4} fill="#22164a" stroke="none" />
            <rect x={x + 4 * k} y={y + 6 * k} width={w - 8 * k} height={30 * k} rx={3 * k} fill={c} strokeWidth={2} />
            <path d={`M${x + 7 * k} ${y + 30 * k} L${x + 16 * k} ${y + 10 * k}`} stroke="#fff" strokeWidth={2.5} opacity={0.8} />
            <rect x={x + 4 * k} y={y + 40 * k} width={w - 8 * k} height={18 * k} rx={2 * k} fill="#120a24" strokeWidth={1.6} />
            <rect x={x + 6 * k} y={y + 62 * k} width={w - 12 * k} height={6 * k} rx={2 * k} fill="#ffd23a" strokeWidth={1.4} />
            {/* stool */}
            <ellipse cx={x + w / 2} cy={y + 96 * k} rx={12 * k} ry={4.5 * k} fill="#e8102e" strokeWidth={2} />
          </g>
        );
      })}
    </g>
  );
}

function DistantTable({ cx, cy, s = 1 }: { cx: number; cy: number; s?: number }) {
  const heads = [-52, -24, 6, 34, 58];
  return (
    <g>
      {/* hard-edged light cone */}
      <path d={`M${cx - 18 * s} ${CEIL + 40} L${cx + 18 * s} ${CEIL + 40} L${cx + 98 * s} ${cy} L${cx - 98 * s} ${cy} Z`} fill="#fff1a0" opacity={0.14} />
      <rect x={cx - 30 * s} y={CEIL + 32} width={60 * s} height={10} rx={3} fill="#ffd23a" stroke={INK} strokeWidth={2.5} />
      {/* players as solid ink silhouettes */}
      {heads.map((dx, i) => (
        <g key={i} fill={INK}>
          <ellipse cx={cx + dx * s} cy={cy - 30 * s + (i % 2) * 3} rx={9 * s} ry={10.5 * s} />
          <path d={`M${cx + (dx - 19) * s} ${cy - 2 * s} Q${cx + dx * s} ${cy - 30 * s} ${cx + (dx + 19) * s} ${cy - 2 * s} Z`} />
        </g>
      ))}
      <ellipse cx={cx} cy={cy + 3 * s} rx={90 * s} ry={22 * s} fill={INK} />
      <ellipse cx={cx} cy={cy} rx={88 * s} ry={20 * s} fill="#0f9a5a" stroke={INK} strokeWidth={3} />
      <ellipse cx={cx - 10 * s} cy={cy - 3 * s} rx={56 * s} ry={10 * s} fill="#3be08a" />
      <ellipse cx={cx} cy={cy} rx={88 * s} ry={20 * s} fill="none" stroke="#ffd23a" strokeWidth={2} />
    </g>
  );
}

function Column({ x, k }: { x: number; k: number }) {
  const w = 46 * k;
  const top = CEIL + 16;
  const bot = WALL - 24;
  return (
    <g stroke={INK} strokeLinejoin="round">
      <rect x={x - w / 2} y={top} width={w} height={bot - top} fill="#f6e7c8" strokeWidth={3} />
      {/* cel shade + black spot on the side away from the light */}
      <rect x={x + w * 0.12} y={top + 2} width={w * 0.38 - 1.5} height={bot - top - 4} fill="#c8a878" stroke="none" />
      <rect x={x + w * 0.36} y={top + 2} width={w * 0.14 - 1.5} height={bot - top - 4} fill={INK} stroke="none" />
      <line x1={x - w * 0.22} y1={top + 24} x2={x - w * 0.22} y2={bot - 10} strokeWidth={1.6} opacity={0.5} />
      <line x1={x - w * 0.02} y1={top + 24} x2={x - w * 0.02} y2={bot - 10} strokeWidth={1.6} opacity={0.5} />
      {/* gold capital & base */}
      <path d={`M${x - w * 0.78} ${CEIL + 12} L${x + w * 0.78} ${CEIL + 12} L${x + w * 0.56} ${CEIL + 34} L${x - w * 0.56} ${CEIL + 34} Z`} fill="#ffd23a" strokeWidth={3} />
      <path d={`M${x + w * 0.2} ${CEIL + 14} L${x + w * 0.74} ${CEIL + 14} L${x + w * 0.54} ${CEIL + 32} L${x + w * 0.16} ${CEIL + 32} Z`} fill="#d88a10" stroke="none" />
      <rect x={x - w * 0.72} y={bot} width={w * 1.44} height={24} fill="#ffd23a" strokeWidth={3} />
      <rect x={x + w * 0.2} y={bot + 2} width={w * 0.5} height={20} fill="#d88a10" stroke="none" />
    </g>
  );
}

function Far({ l }: { l: Layout }) {
  const k = l.s;
  const rays = Array.from({ length: 24 }, (_, i) => i);
  const ncol = Math.max(4, Math.round(l.vw / 230));
  const cols = Array.from({ length: ncol + 1 }, (_, i) => at(l, i / ncol)).filter((x) => Math.abs(x - 800) > 200 * k);
  const lights = Array.from({ length: 9 }, (_, i) => at(l, (i + 0.5) / 9)).filter((x) => Math.abs(x - 800) > 140);
  // carpet rows in perspective
  const rows = Array.from({ length: 9 }, (_, r) => {
    const kk = (r + 1) / 9;
    const y = WALL + (H - WALL) * Math.pow(kk, 1.3);
    const sc = 0.3 + kk * 1.35;
    const step = 120 * sc;
    const n = Math.ceil(W / step) + 2;
    const off = (r % 2) * step * 0.5;
    return { y, sc, items: Array.from({ length: n }, (_, i) => -step + off + i * step) };
  });
  const bank = l.vw > 900 ? 5 : 3;
  // ceiling sunburst wedges from the vanishing point
  const wedge = (i: number) => {
    const a0 = Math.PI + (i / rays.length) * Math.PI;
    const a1 = Math.PI + ((i + 0.5) / rays.length) * Math.PI;
    const R = 1400;
    return `M${VP.x} ${VP.y} L${VP.x + Math.cos(a0) * R} ${VP.y + Math.sin(a0) * R} L${VP.x + Math.cos(a1) * R} ${VP.y + Math.sin(a1) * R} Z`;
  };
  return (
    <svg className="absolute inset-0 h-full w-full" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMidYMid slice" aria-hidden>
      <defs>
        <pattern id="hall-dots" width="12" height="12" patternUnits="userSpaceOnUse" patternTransform="rotate(30)">
          <circle cx="6" cy="6" r="2.4" fill={INK} />
        </pattern>
        <pattern id="hall-dots-s" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(30)">
          <circle cx="4" cy="4" r="1.5" fill={INK} />
        </pattern>
        <linearGradient id="fadeDown" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fff" stopOpacity="0" />
          <stop offset="1" stopColor="#fff" stopOpacity="1" />
        </linearGradient>
        <mask id="wallDotsMask">
          <rect y={CEIL} width={W} height={WALL - CEIL} fill="url(#fadeDown)" />
        </mask>
        <clipPath id="ceilClip">
          <rect width={W} height={CEIL} />
        </clipPath>
      </defs>

      {/* ceiling: comic sunburst + downlights */}
      <rect width={W} height={CEIL} fill="#1c0f3a" />
      <g clipPath="url(#ceilClip)">
        {rays.map((i) => (
          <path key={i} d={wedge(i)} fill="#2e1a5e" />
        ))}
        <rect width={W} height={CEIL} fill="url(#hall-dots-s)" opacity={0.35} />
      </g>
      {lights.map((x, i) => (
        <g key={i}>
          <path d={`M${x - 10} ${CEIL - 8} L${x + 10} ${CEIL - 8} L${x + 70} ${WALL} L${x - 70} ${WALL} Z`} fill="#fff1a0" opacity={0.1} />
          <ellipse cx={x} cy={CEIL - 14} rx={14} ry={6} fill="#fff6c0" stroke={INK} strokeWidth={2.5} />
        </g>
      ))}
      <rect y={CEIL - 3} width={W} height={12} fill="#ffd23a" stroke={INK} strokeWidth={3} />
      <rect y={CEIL + 4} width={W} height={4} fill="#d88a10" />

      {/* wall: crimson panels, inked, Ben-Day dots deepening toward the floor */}
      <rect y={CEIL + 9} width={W} height={WALL - CEIL - 9} fill="#a8143a" />
      {Array.from({ length: Math.ceil(W / 120) }, (_, i) => (
        <g key={i}>
          <rect x={i * 120 + 12} y={CEIL + 24} width={96} height={WALL - CEIL - 46} rx={5} fill="#86102e" stroke={INK} strokeWidth={2.5} />
          <path d={`M${i * 120 + 16} ${WALL - 26} L${i * 120 + 16} ${CEIL + 28} L${i * 120 + 104} ${CEIL + 28}`} fill="none" stroke="#e8406a" strokeWidth={2.5} />
        </g>
      ))}
      <rect y={CEIL + 9} width={W} height={WALL - CEIL - 9} fill="url(#hall-dots)" opacity={0.4} mask="url(#wallDotsMask)" />

      {/* jagged burst + golden arch behind the dealer */}
      <path d={burst(800, 230, 150, 250, 18)} fill={INK} />
      <path d={burst(800, 230, 138, 232, 18)} fill="#ffe14d" />
      <path d={burst(800, 230, 100, 160, 18)} fill="#fff6c0" />
      <path d="M684 345 L684 200 A116 116 0 0 1 916 200 L916 345 Z" fill="#ffd23a" stroke={INK} strokeWidth={5} />
      <path d="M800 84 A116 116 0 0 1 916 200 L916 345 L840 345 L840 200 A60 80 0 0 0 800 120 Z" fill="#d88a10" />
      <path d="M704 345 L704 206 A96 96 0 0 1 896 206 L896 345 Z" fill="#fff1b0" stroke={INK} strokeWidth={3} />
      {[-64, -32, 0, 32, 64].map((dx) => (
        <line key={dx} x1={800 + dx} y1={345} x2={800 + dx * 0.9} y2={124 + Math.abs(dx) * 0.9} stroke="#d88a10" strokeWidth={3} />
      ))}

      {/* slot banks along the walls */}
      <SlotBank cx={at(l, 0.13)} y={CEIL + 150} n={bank} k={k} />
      <SlotBank cx={at(l, 0.87)} y={CEIL + 150} n={bank} k={k} />

      {cols.map((x) => (
        <Column key={x} x={x} k={k} />
      ))}

      {/* floor: bold comic carpet */}
      <rect y={WALL} width={W} height={H - WALL} fill="#4a1060" />
      <rect y={WALL} width={W} height={H - WALL} fill="url(#hall-dots)" opacity={0.3} />
      <rect y={WALL - 2} width={W} height={9} fill="#ffd23a" stroke={INK} strokeWidth={3} />
      {rows.map((row, r) => (
        <g key={r} opacity={0.35 + row.sc * 0.18}>
          {row.items.map((x, i) => (
            <g key={i} transform={`translate(${x} ${row.y}) scale(${row.sc} ${row.sc * 0.38})`} stroke={INK} strokeWidth={4} strokeLinejoin="round">
              <path d={sparkle(0, 0, 26)} fill="#ffe14d" />
              <path d="M-58 -26 C-36 -42 -22 -18 -44 -6" fill="none" stroke="#2de2ff" strokeWidth={7} />
              <path d="M58 26 C36 42 22 18 44 6" fill="none" stroke="#ff3ad8" strokeWidth={7} />
              <circle cx={-50} cy={24} r={7} fill="#e8102e" />
              <circle cx={50} cy={-24} r={7} fill="#2de2ff" />
            </g>
          ))}
        </g>
      ))}

      <DistantTable cx={at(l, 0.08)} cy={WALL + 70} s={0.9 * k} />
      <DistantTable cx={at(l, 0.92)} cy={WALL + 70} s={0.9 * k} />
    </svg>
  );
}

/* ───────────────────────── near layer pieces ───────────────────────── */

function Chandelier({ cx, s = 1, part }: { cx: number; s?: number; part: Part }) {
  const tiers = [
    { y: 30, w: 170, n: 13 },
    { y: 62, w: 128, n: 10 },
    { y: 92, w: 86, n: 7 },
    { y: 118, w: 42, n: 4 },
  ];
  const sparkles: Array<[number, number, number]> = [];
  // building the crystals fills `sparkles`, so this runs for both parts
  const crystals = (
    <g transform={`translate(${cx} 0) scale(${s})`} stroke={INK} strokeLinejoin="round">
      <line x1={0} y1={0} x2={0} y2={26} strokeWidth={5} />
      {tiers.map((t, ti) => (
        <g key={ti}>
          {Array.from({ length: t.n }, (_, i) => {
            const x = -t.w / 2 + (t.w * i) / Math.max(1, t.n - 1);
            const y = t.y + 16 * (1 - ((2 * i) / Math.max(1, t.n - 1) - 1) ** 2) * 0.5;
            const len = 18 + ((i * 7 + ti * 3) % 10);
            if ((i + ti) % 3 === 0) sparkles.push([x, y + len, (i * 0.37 + ti * 0.9) % 2.6]);
            return (
              <g key={i}>
                <line x1={x} y1={y} x2={x} y2={y + len} strokeWidth={1.6} />
                <path d={`M${x} ${y + len - 3} l4 6 l-4 8 l-4 -8 Z`} fill="#e8fbff" strokeWidth={1.6} />
              </g>
            );
          })}
          <path d={`M${-t.w / 2} ${t.y} Q0 ${t.y + 16} ${t.w / 2} ${t.y}`} stroke={INK} strokeWidth={8} fill="none" />
          <path d={`M${-t.w / 2} ${t.y} Q0 ${t.y + 16} ${t.w / 2} ${t.y}`} stroke="#ffd23a" strokeWidth={4} fill="none" />
        </g>
      ))}
    </g>
  );
  if (part === 'static') return crystals;
  return (
    <g transform={`translate(${cx} 0) scale(${s})`}>
      {sparkles.map(([x, y, dl], i) => (
        <path key={i} className="hall-twinkle" style={{ animationDelay: `${dl}s` }} d={sparkle(x, y, 10)} fill="#ffffff" stroke={INK} strokeWidth={1.5} />
      ))}
    </g>
  );
}

/** Comic-lettered box sign with a chasing-bulb marquee border. */
function MarqueeSign({ cx, cy, w, h, text, sub, color, bg, k, part }: { cx: number; cy: number; w: number; h: number; text: string; sub?: string; color: string; bg: string; k: number; part: Part }) {
  const x = cx - w / 2;
  const y = cy - h / 2;
  if (part === 'anim') {
    return <rect className="hall-chase" x={x - 3 * k} y={y - 3 * k} width={w + 6 * k} height={h + 6 * k} rx={6 * k} fill="none" stroke="#fff6c0" strokeWidth={5 * k} strokeLinecap="round" strokeDasharray={`0 ${12 * k}`} />;
  }
  return (
    <g>
      {/* hard offset shadow, then the inked box */}
      <rect x={x - 10 * k + 7 * k} y={y - 10 * k + 8 * k} width={w + 20 * k} height={h + 20 * k} rx={10 * k} fill={INK} />
      <rect x={x - 10 * k} y={y - 10 * k} width={w + 20 * k} height={h + 20 * k} rx={10 * k} fill={bg} stroke={INK} strokeWidth={4 * k} />
      <rect x={x - 3 * k} y={y - 3 * k} width={w + 6 * k} height={h + 6 * k} rx={6 * k} fill="none" stroke={INK} strokeWidth={8 * k} opacity={0.5} />
      <text x={cx} y={cy + (sub ? 2 : 11) * k} textAnchor="middle" fontSize={34 * k} fontFamily="Bangers, Anton, sans-serif" letterSpacing={3 * k} fill={color} stroke={INK} strokeWidth={5 * k} strokeLinejoin="round" paintOrder="stroke">
        {text}
      </text>
      {sub && (
        <text x={cx} y={cy + 24 * k} textAnchor="middle" fontSize={13 * k} fontFamily="var(--font-ui)" fontWeight={900} letterSpacing={6 * k} fill="#fff6c0" stroke={INK} strokeWidth={3 * k} paintOrder="stroke">
          {sub}
        </text>
      )}
    </g>
  );
}

/** Progressive jackpot LED board with a live ticking amount. */
function JackpotTicker({ cx, cy, k }: { cx: number; cy: number; k: number }) {
  const ref = useRef<SVGTextElement | null>(null);
  const tier = useFxTier();
  useEffect(() => {
    let v = 8_888_000 + Math.floor(Math.random() * 600_000);
    const fmt = (n: number) => `$${n.toLocaleString('en-US')}`;
    if (ref.current) ref.current.textContent = fmt(v);
    // each tick repaints the text: a few per second reads as "live" just as well
    const ms = tier === 'high' ? 450 : 1600;
    const id = window.setInterval(() => {
      if (document.hidden) return;
      v += Math.floor((1 + Math.random() * 37) * (ms / 140));
      if (ref.current) ref.current.textContent = fmt(v);
    }, ms);
    return () => window.clearInterval(id);
  }, [tier]);
  return (
    <text ref={ref} x={cx} y={cy + 26 * k} textAnchor="middle" fontSize={34 * k} fontFamily="Bangers, Anton, sans-serif" letterSpacing={2 * k} fill="#ffe14d" stroke={INK} strokeWidth={5 * k} strokeLinejoin="round" paintOrder="stroke" style={{ fontVariantNumeric: 'tabular-nums' }}>
      $8,888,888
    </text>
  );
}

function JackpotBoard({ cx, cy, k, part }: { cx: number; cy: number; k: number; part: Part }) {
  const w = 300 * k;
  const h = 78 * k;
  if (part === 'anim') {
    return (
      <g>
        <rect className="hall-chase" x={cx - w / 2} y={cy - h / 2} width={w} height={h} rx={8 * k} fill="none" stroke="#ffe14d" strokeWidth={5 * k} strokeLinecap="round" strokeDasharray={`0 ${11 * k}`} />
        <JackpotTicker cx={cx} cy={cy} k={k} />
      </g>
    );
  }
  return (
    <g>
      <rect x={cx - w / 2 - 8 * k + 7 * k} y={cy - h / 2 - 8 * k + 8 * k} width={w + 16 * k} height={h + 16 * k} rx={12 * k} fill={INK} />
      <rect x={cx - w / 2 - 8 * k} y={cy - h / 2 - 8 * k} width={w + 16 * k} height={h + 16 * k} rx={12 * k} fill="#1d1450" stroke={INK} strokeWidth={4 * k} />
      <rect x={cx - w / 2 - 2 * k} y={cy - h / 2 - 2 * k} width={w + 4 * k} height={h + 4 * k} rx={9 * k} fill="none" stroke="#ffd23a" strokeWidth={3 * k} />
      <text x={cx} y={cy - 6 * k} textAnchor="middle" fontSize={22 * k} fontFamily="Bangers, Anton, sans-serif" letterSpacing={5 * k} fill="#ff3a4e" stroke={INK} strokeWidth={4 * k} strokeLinejoin="round" paintOrder="stroke">
        MEGA JACKPOT
      </text>
    </g>
  );
}

function Near({ l, part }: { l: Layout; part: Part }) {
  const k = l.s;
  const narrow = l.vw < 900;
  return (
    <svg className={`hall-layer absolute inset-0 h-full w-full${part === 'anim' ? ' hall-anim' : ''}`} viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMidYMid slice" aria-hidden>
      {/* on phones the HUD sits where the chandeliers would hang */}
      {!narrow && <Chandelier cx={at(l, 0.2)} s={0.7 * k} part={part} />}
      {!narrow && <Chandelier cx={at(l, 0.8)} s={0.7 * k} part={part} />}
      <JackpotBoard cx={at(l, narrow ? 0.22 : 0.33)} cy={CEIL + 62} k={narrow ? k * 0.8 : k} part={part} />
      <MarqueeSign cx={at(l, narrow ? 0.78 : 0.67)} cy={CEIL + 62} w={(narrow ? 150 : 210) * k} h={58 * k} text="BACCARAT" sub="百家乐" color="#ff7ae0" bg="#3a0a4a" k={narrow ? k * 0.85 : k} part={part} />
      {!narrow && <MarqueeSign cx={at(l, 0.07)} cy={CEIL + 60} w={150 * k} h={44 * k} text="SLOTS" color="#2de2ff" bg="#0a2a6a" k={k * 0.8} part={part} />}
      {!narrow && <MarqueeSign cx={at(l, 0.93)} cy={CEIL + 60} w={170 * k} h={44 * k} text="BLACKJACK" color="#ffe14d" bg="#0a4a2a" k={k * 0.8} part={part} />}
    </svg>
  );
}

export const CasinoHall = memo(function CasinoHall() {
  const l = useLayout();
  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden" aria-hidden>
      <div className="hall-far absolute inset-0">
        <Far l={l} />
      </div>
      <Near l={l} part="static" />
      <Near l={l} part="anim" />
      {/* focus: knock the busy backdrop back behind the table, Ben-Day dots at the edges */}
      <div className="hall-shade absolute inset-0" />
      <div className="hall-dots absolute inset-0" />
    </div>
  );
});
