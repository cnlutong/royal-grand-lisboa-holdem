import { memo, useEffect, useRef, useState } from 'react';
import { useFxTier } from '../../utils/perf.js';

/**
 * Macau / Las-Vegas style casino floor behind the table: gold coffered ceiling
 * with recessed downlights and crystal chandeliers, cream marble columns,
 * banks of slot machines with lit toppers, a progressive-jackpot LED board,
 * lit table-game signs, a backlit golden arch behind the dealer, distant
 * baccarat tables and a busy casino carpet.
 *
 * The far layer is static and softly blurred (depth of field); the near layer
 * carries the moving bits (chasing marquee bulbs, sparkles, jackpot ticker).
 *
 * Perf: every layer is its own compositor layer. The blur is an SVG filter
 * baked into the far layer's tiles once (a CSS `filter` would be re-run by the
 * GPU on every composited frame), and the animated bits live in a filter-free
 * SVG so their repaints never re-rasterise the neon glows underneath.
 */

type Part = 'static' | 'anim';

const W = 1600;
const H = 900;
const VP = { x: 800, y: 260 };
const CEIL = 118;
const WALL = 345;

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

const SCREEN = ['#ff2fd0', '#29e6ff', '#ffd34d', '#ff4d5e', '#8a5cff', '#3dffa8'];

/* ───────────────────────── far layer pieces ───────────────────────── */

function SlotBank({ cx, y, n, k }: { cx: number; y: number; n: number; k: number }) {
  const w = 34 * k;
  const gap = 40 * k;
  const x0 = cx - ((n - 1) * gap) / 2;
  return (
    <g>
      {Array.from({ length: n }, (_, i) => {
        const x = x0 + i * gap - w / 2;
        const c = SCREEN[(i * 2 + Math.round(cx / 97)) % SCREEN.length];
        const wheel = i % 3 === 1;
        return (
          <g key={i}>
            {/* lit topper */}
            <rect x={x - 2 * k} y={y - 30 * k} width={w + 4 * k} height={26 * k} rx={10 * k} fill={c} opacity={0.9} />
            {wheel ? (
              <circle cx={x + w / 2} cy={y - 17 * k} r={11 * k} fill="#fff4cf" stroke="#b8862e" strokeWidth={2 * k} />
            ) : (
              <rect x={x + 4 * k} y={y - 25 * k} width={w - 8 * k} height={14 * k} rx={3 * k} fill="#fff4cf" opacity={0.85} />
            )}
            {/* cabinet */}
            <rect x={x} y={y} width={w} height={84 * k} rx={4 * k} fill="#120a12" stroke="#c9a24a" strokeWidth={1.4} />
            <rect x={x + 4 * k} y={y + 6 * k} width={w - 8 * k} height={30 * k} rx={3 * k} fill={c} opacity={0.85} />
            <rect x={x + 4 * k} y={y + 40 * k} width={w - 8 * k} height={18 * k} rx={2 * k} fill="#2a1f3a" />
            <rect x={x + 6 * k} y={y + 62 * k} width={w - 12 * k} height={5 * k} rx={2 * k} fill="#e8b84a" opacity={0.8} />
            {/* stool */}
            <ellipse cx={x + w / 2} cy={y + 96 * k} rx={11 * k} ry={4 * k} fill="#6a0c18" />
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
      <path d={`M${cx - 18 * s} ${CEIL + 40} L${cx + 18 * s} ${CEIL + 40} L${cx + 95 * s} ${cy} L${cx - 95 * s} ${cy} Z`} fill="url(#cone)" opacity={0.5} />
      <rect x={cx - 30 * s} y={CEIL + 32} width={60 * s} height={9} rx={3} fill="#c9a24a" />
      {heads.map((dx, i) => (
        <g key={i} fill="#08040a">
          <ellipse cx={cx + dx * s} cy={cy - 30 * s + (i % 2) * 3} rx={9 * s} ry={10.5 * s} />
          <path d={`M${cx + (dx - 19) * s} ${cy - 2 * s} Q${cx + dx * s} ${cy - 30 * s} ${cx + (dx + 19) * s} ${cy - 2 * s} Z`} />
        </g>
      ))}
      <ellipse cx={cx} cy={cy} rx={88 * s} ry={20 * s} fill="#0d5a3a" stroke="#c9a24a" strokeWidth={2.5} />
      <ellipse cx={cx} cy={cy - 2} rx={70 * s} ry={13 * s} fill="none" stroke="#e8d08a" strokeWidth={0.8} opacity={0.5} />
      <ellipse cx={cx} cy={cy + 20 * s} rx={92 * s} ry={8 * s} fill="#000" opacity={0.45} />
    </g>
  );
}

function MarbleColumn({ x, k }: { x: number; k: number }) {
  const w = 46 * k;
  return (
    <g>
      <rect x={x - w / 2} y={CEIL + 16} width={w} height={WALL - CEIL - 16} fill="url(#marble)" />
      {[-0.28, -0.09, 0.09, 0.28].map((f) => (
        <line key={f} x1={x + f * w} y1={CEIL + 34} x2={x + f * w} y2={WALL - 24} stroke="#8a7a68" strokeWidth={1.2} opacity={0.45} />
      ))}
      {/* Corinthian-ish gold capital & base */}
      <path d={`M${x - w * 0.75} ${CEIL + 14} L${x + w * 0.75} ${CEIL + 14} L${x + w * 0.55} ${CEIL + 34} L${x - w * 0.55} ${CEIL + 34} Z`} fill="url(#gold)" />
      <circle cx={x - w * 0.42} cy={CEIL + 22} r={5 * k} fill="#fff0b0" opacity={0.8} />
      <circle cx={x + w * 0.42} cy={CEIL + 22} r={5 * k} fill="#fff0b0" opacity={0.8} />
      <rect x={x - w * 0.7} y={WALL - 24} width={w * 1.4} height={24} fill="url(#gold)" />
    </g>
  );
}

function Far({ l }: { l: Layout }) {
  const k = l.s;
  const rays = Array.from({ length: 17 }, (_, i) => i - 8);
  const beams = [14, 38, 59, 77, 92, 104, 113];
  const ncol = Math.max(4, Math.round(l.vw / 230));
  const cols = Array.from({ length: ncol + 1 }, (_, i) => at(l, i / ncol)).filter((x) => Math.abs(x - 800) > 190 * k);
  // downlights at beam/ray crossings
  const lights: Array<[number, number, number]> = [];
  beams.forEach((y, bi) => {
    if (bi % 2) return;
    const t = y / CEIL;
    rays.forEach((r) => {
      const x = VP.x + r * (130 - 60 * t);
      lights.push([x, y + 4, 1 - t * 0.5]);
    });
  });
  // carpet rows in perspective
  const rows = Array.from({ length: 10 }, (_, r) => {
    const kk = (r + 1) / 10;
    const y = WALL + (H - WALL) * Math.pow(kk, 1.3);
    const sc = 0.3 + kk * 1.35;
    const step = 110 * sc;
    const n = Math.ceil(W / step) + 2;
    const off = (r % 2) * step * 0.5;
    return { y, sc, items: Array.from({ length: n }, (_, i) => -step + off + i * step) };
  });
  const bank = l.vw > 900 ? 5 : 3;
  return (
    <svg className="absolute inset-0 h-full w-full" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="xMidYMid slice" aria-hidden>
      <defs>
        <linearGradient id="ceil" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#0b0607" />
          <stop offset="1" stopColor="#261612" />
        </linearGradient>
        <linearGradient id="wall" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#2c1714" />
          <stop offset="1" stopColor="#140a0b" />
        </linearGradient>
        <linearGradient id="carpet" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#2a0a1e" />
          <stop offset="1" stopColor="#12040c" />
        </linearGradient>
        <linearGradient id="marble" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#6e6356" />
          <stop offset="0.3" stopColor="#e9e0cf" />
          <stop offset="0.55" stopColor="#fff8ea" />
          <stop offset="1" stopColor="#7a6d5e" />
        </linearGradient>
        <linearGradient id="gold" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fff0b0" />
          <stop offset="0.45" stopColor="#e8b84a" />
          <stop offset="1" stopColor="#7a4e12" />
        </linearGradient>
        <radialGradient id="archGlow" cx="0.5" cy="0.75" r="0.75">
          <stop offset="0" stopColor="#fff3c8" />
          <stop offset="0.45" stopColor="#f2c25a" />
          <stop offset="1" stopColor="#7a4a10" />
        </radialGradient>
        <radialGradient id="halo">
          <stop offset="0" stopColor="#ffd77a" stopOpacity="0.45" />
          <stop offset="1" stopColor="#ffd77a" stopOpacity="0" />
        </radialGradient>
        <radialGradient id="downlight">
          <stop offset="0" stopColor="#fff6dc" stopOpacity="1" />
          <stop offset="0.3" stopColor="#ffe3a0" stopOpacity="0.55" />
          <stop offset="1" stopColor="#ffd27a" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="cone" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fff1c8" stopOpacity="0.5" />
          <stop offset="1" stopColor="#fff1c8" stopOpacity="0.02" />
        </linearGradient>
        <filter id="dof" x="0" y="0" width="100%" height="100%" colorInterpolationFilters="sRGB">
          <feGaussianBlur stdDeviation="1.8" edgeMode="duplicate" />
          <feColorMatrix type="saturate" values="1.08" />
        </filter>
        <pattern id="panel" width="120" height="110" patternUnits="userSpaceOnUse">
          <rect x="10" y="12" width="100" height="86" rx="4" fill="none" stroke="#c9a24a" strokeWidth="1.2" opacity="0.22" />
          <rect x="18" y="20" width="84" height="70" rx="3" fill="#ffffff" opacity="0.02" />
        </pattern>
      </defs>
      <g filter="url(#dof)">

      {/* ceiling: gold coffers + recessed downlights */}
      <rect width={W} height={CEIL} fill="url(#ceil)" />
      {rays.map((r) => (
        <line key={r} x1={VP.x + r * 130} y1={0} x2={VP.x + r * 70} y2={CEIL} stroke="#c9a24a" strokeWidth={2} opacity={0.32} />
      ))}
      {beams.map((y, i) => (
        <line key={y} x1={0} y1={y} x2={W} y2={y} stroke="#c9a24a" strokeWidth={2.4 - i * 0.22} opacity={0.38 - i * 0.03} />
      ))}
      {lights.map(([x, y, s], i) => (
        <circle key={i} cx={x} cy={y} r={16 * s} fill="url(#downlight)" />
      ))}
      <rect y={CEIL - 2} width={W} height={10} fill="url(#gold)" />

      {/* wall: warm wood panels with gold trim */}
      <rect y={CEIL + 8} width={W} height={WALL - CEIL - 8} fill="url(#wall)" />
      <rect y={CEIL + 8} width={W} height={WALL - CEIL - 8} fill="url(#panel)" />

      {/* backlit golden arch behind the dealer */}
      <circle cx={800} cy={210} r={190} fill="url(#halo)" />
      <path d="M690 345 L690 200 A110 110 0 0 1 910 200 L910 345 Z" fill="url(#archGlow)" opacity={0.92} />
      {[-70, -35, 0, 35, 70].map((dx) => (
        <line key={dx} x1={800 + dx} y1={345} x2={800 + dx * 0.9} y2={110 + Math.abs(dx) * 0.9} stroke="#8a5a14" strokeWidth={2} opacity={0.55} />
      ))}
      <path d="M690 200 A110 110 0 0 1 910 200" fill="none" stroke="#fff0b0" strokeWidth={6} />
      <path d="M676 345 L676 200 A124 124 0 0 1 924 200 L924 345" fill="none" stroke="url(#gold)" strokeWidth={10} />

      {/* slot banks along the walls */}
      <SlotBank cx={at(l, 0.13)} y={CEIL + 150} n={bank} k={k} />
      <SlotBank cx={at(l, 0.87)} y={CEIL + 150} n={bank} k={k} />

      {cols.map((x) => (
        <MarbleColumn key={x} x={x} k={k} />
      ))}

      {/* floor: busy casino carpet */}
      <rect y={WALL} width={W} height={H - WALL} fill="url(#carpet)" />
      <rect y={WALL} width={W} height={5} fill="url(#gold)" opacity={0.8} />
      {rows.map((row, r) => (
        <g key={r} opacity={0.16 + row.sc * 0.1}>
          {row.items.map((x, i) => (
            <g key={i} transform={`translate(${x} ${row.y}) scale(${row.sc} ${row.sc * 0.36})`}>
              <path d="M-34 0 C-34 -24 -6 -30 0 -12 C6 -30 34 -24 34 0 C34 24 6 30 0 12 C-6 30 -34 24 -34 0 Z" fill="none" stroke="#e8b84a" strokeWidth={3} />
              <path d="M-50 -30 C-30 -40 -20 -20 -40 -8" fill="none" stroke="#29b7c8" strokeWidth={4} />
              <path d="M50 30 C30 40 20 20 40 8" fill="none" stroke="#8a3cc8" strokeWidth={4} />
              <circle r={7} fill="#e8243f" />
              <circle cx={-46} cy={22} r={5} fill="#e8b84a" />
              <circle cx={46} cy={-22} r={5} fill="#29b7c8" />
            </g>
          ))}
        </g>
      ))}

      <DistantTable cx={at(l, 0.08)} cy={WALL + 70} s={0.9 * k} />
      <DistantTable cx={at(l, 0.92)} cy={WALL + 70} s={0.9 * k} />
      </g>
    </svg>
  );
}

/* ───────────────────────── near layer pieces ───────────────────────── */

function Chandelier({ cx, s = 1, part }: { cx: number; s?: number; part: Part }) {
  const tiers = [
    { y: 30, w: 170, n: 17 },
    { y: 62, w: 130, n: 13 },
    { y: 92, w: 88, n: 9 },
    { y: 118, w: 44, n: 5 },
  ];
  const sparkles: Array<[number, number, number]> = [];
  // building the crystals fills `sparkles`, so this runs for both parts
  const crystals = (
    <g transform={`translate(${cx} 0) scale(${s})`}>
      <ellipse cx={0} cy={70} rx={250} ry={150} fill="url(#chandGlow)" />
      <line x1={0} y1={0} x2={0} y2={24} stroke="#c9a24a" strokeWidth={3} />
      {tiers.map((t, ti) => (
        <g key={ti}>
          <path d={`M${-t.w / 2} ${t.y} Q0 ${t.y + 16} ${t.w / 2} ${t.y}`} stroke="#e8b84a" strokeWidth={2.5} fill="none" />
          {Array.from({ length: t.n }, (_, i) => {
            const x = -t.w / 2 + (t.w * i) / Math.max(1, t.n - 1);
            const y = t.y + 16 * (1 - ((2 * i) / Math.max(1, t.n - 1) - 1) ** 2) * 0.5;
            const len = 18 + ((i * 7 + ti * 3) % 10);
            if ((i + ti) % 3 === 0) sparkles.push([x, y + len, (i * 0.37 + ti * 0.9) % 2.6]);
            return (
              <g key={i}>
                <line x1={x} y1={y} x2={x} y2={y + len} stroke="#fff4d8" strokeWidth={1} opacity={0.75} />
                <path d={`M${x} ${y + len - 2} l3 5 l-3 6 l-3 -6 Z`} fill="#fffaf0" />
              </g>
            );
          })}
        </g>
      ))}
    </g>
  );
  if (part === 'static') return crystals;
  return (
    <g transform={`translate(${cx} 0) scale(${s})`}>
      {sparkles.map(([x, y, dl], i) => (
        <path
          key={i}
          className="hall-twinkle"
          style={{ animationDelay: `${dl}s` }}
          d={`M${x} ${y - 9} L${x + 1.6} ${y - 1.6} L${x + 9} ${y} L${x + 1.6} ${y + 1.6} L${x} ${y + 9} L${x - 1.6} ${y + 1.6} L${x - 9} ${y} L${x - 1.6} ${y - 1.6} Z`}
          fill="#ffffff"
        />
      ))}
    </g>
  );
}

/** Lit box sign with a chasing-bulb marquee border. */
function MarqueeSign({ cx, cy, w, h, text, sub, color, k, part }: { cx: number; cy: number; w: number; h: number; text: string; sub?: string; color: string; k: number; part: Part }) {
  const x = cx - w / 2;
  const y = cy - h / 2;
  if (part === 'anim') {
    return <rect className="hall-chase" x={x - 3 * k} y={y - 3 * k} width={w + 6 * k} height={h + 6 * k} rx={6 * k} fill="none" stroke="#fff2b0" strokeWidth={5 * k} strokeLinecap="round" strokeDasharray={`0 ${12 * k}`} />;
  }
  return (
    <g>
      <rect x={x - 10 * k} y={y - 10 * k} width={w + 20 * k} height={h + 20 * k} rx={10 * k} fill="#0c0610" stroke="#c9a24a" strokeWidth={3 * k} />
      {/* soft glow under the chasing bulbs (static, so the filter is rasterised once) */}
      <rect x={x - 3 * k} y={y - 3 * k} width={w + 6 * k} height={h + 6 * k} rx={6 * k} fill="none" stroke="#fff2b0" strokeWidth={5 * k} opacity={0.35} filter="url(#bulbGlow)" />
      <g filter="url(#neonGlow)">
        <text x={cx} y={cy + (sub ? -2 : 8) * k} textAnchor="middle" fontSize={30 * k} fontFamily="Anton, sans-serif" letterSpacing={4 * k} fill={color}>
          {text}
        </text>
      </g>
      {sub && (
        <text x={cx} y={cy + 22 * k} textAnchor="middle" fontSize={13 * k} fontFamily="var(--font-ui)" fontWeight={800} letterSpacing={6 * k} fill="#f6e7c0" opacity={0.85}>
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
    // glow via a fat translucent stroke painted under the fill: no filter to re-run per tick
    <text ref={ref} x={cx} y={cy + 24 * k} textAnchor="middle" fontSize={30 * k} fontFamily="Anton, sans-serif" letterSpacing={2 * k} fill="#ffe14d" stroke="rgba(255,225,77,.28)" strokeWidth={6 * k} strokeLinejoin="round" paintOrder="stroke" style={{ fontVariantNumeric: 'tabular-nums' }}>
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
        <rect className="hall-chase" x={cx - w / 2} y={cy - h / 2} width={w} height={h} rx={8 * k} fill="none" stroke="#ffd34d" strokeWidth={5 * k} strokeLinecap="round" strokeDasharray={`0 ${11 * k}`} />
        <JackpotTicker cx={cx} cy={cy} k={k} />
      </g>
    );
  }
  return (
    <g>
      <rect x={cx - w / 2 - 8 * k} y={cy - h / 2 - 8 * k} width={w + 16 * k} height={h + 16 * k} rx={12 * k} fill="#0a0408" stroke="url(#goldNear)" strokeWidth={4 * k} />
      <rect x={cx - w / 2} y={cy - h / 2} width={w} height={h} rx={8 * k} fill="none" stroke="#ffd34d" strokeWidth={5 * k} opacity={0.35} filter="url(#bulbGlow)" />
      <text x={cx} y={cy - 8 * k} textAnchor="middle" fontSize={18 * k} fontFamily="Anton, sans-serif" letterSpacing={6 * k} fill="#ff4d5e" filter="url(#neonGlow)">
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
      {part === 'static' && <defs>
        <radialGradient id="chandGlow">
          <stop offset="0" stopColor="#ffe9b0" stopOpacity="0.34" />
          <stop offset="0.5" stopColor="#ffd27a" stopOpacity="0.1" />
          <stop offset="1" stopColor="#ffd27a" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="goldNear" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#fff0b0" />
          <stop offset="0.5" stopColor="#e8b84a" />
          <stop offset="1" stopColor="#7a4e12" />
        </linearGradient>
        <filter id="neonGlow" x="-30%" y="-60%" width="160%" height="220%">
          <feGaussianBlur stdDeviation="4" result="b" />
          <feMerge>
            <feMergeNode in="b" />
            <feMergeNode in="b" />
            <feMergeNode in="SourceGraphic" />
          </feMerge>
        </filter>
        <filter id="bulbGlow" x="-10%" y="-10%" width="120%" height="120%">
          <feGaussianBlur stdDeviation="2" result="b" />
          <feMerge>
            <feMergeNode in="b" />
            <feMergeNode in="SourceGraphic" />
          </feMerge>
        </filter>
      </defs>}
      {/* on phones the HUD sits where the chandeliers would hang */}
      {!narrow && <Chandelier cx={at(l, 0.2)} s={0.7 * k} part={part} />}
      {!narrow && <Chandelier cx={at(l, 0.8)} s={0.7 * k} part={part} />}
      <JackpotBoard cx={at(l, narrow ? 0.22 : 0.33)} cy={CEIL + 62} k={narrow ? k * 0.8 : k} part={part} />
      <MarqueeSign cx={at(l, narrow ? 0.78 : 0.67)} cy={CEIL + 62} w={(narrow ? 150 : 210) * k} h={58 * k} text="BACCARAT" sub="百家乐" color="#ff7ae0" k={narrow ? k * 0.85 : k} part={part} />
      {!narrow && <MarqueeSign cx={at(l, 0.07)} cy={CEIL + 60} w={150 * k} h={44 * k} text="SLOTS" color="#29e6ff" k={k * 0.8} part={part} />}
      {!narrow && <MarqueeSign cx={at(l, 0.93)} cy={CEIL + 60} w={170 * k} h={44 * k} text="BLACKJACK" color="#ffd34d" k={k * 0.8} part={part} />}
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
      {/* depth & focus: darken toward the table and the screen edges */}
      <div className="hall-shade absolute inset-0" />
    </div>
  );
});
