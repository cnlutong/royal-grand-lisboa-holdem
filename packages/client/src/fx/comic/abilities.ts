/**
 * Signature moves for the 2D comic cut-ins, drawn on two Canvas2D layers
 * (one behind the figure, one in front) plus a few DOM onomatopoeia. Each
 * ability is driven by `update(t, dt)` (seconds since it started) and frees
 * everything in `dispose()`.
 */
import { sfx } from '../../audio/sfxKit.js';

export interface AbilityCtx {
  W: number;
  H: number;
  back: CanvasRenderingContext2D;
  front: CanvasRenderingContext2D;
  tier: 1 | 2 | 3 | 4;
  kind: 'allin' | 'win' | 'dealer';
  /** particle quantity factor (quality / reduced motion) */
  q: number;
  /** ability window in seconds */
  dur: number;
  variant: number;
  /** screen side of the hero: -1 left, 1 right, 0 centre */
  side: -1 | 0 | 1;
  accent: string;
  color: string;
  /** live screen positions on the figure */
  hand(which: 'a' | 'b', reach?: number): { x: number; y: number };
  chest(): { x: number; y: number };
  head(): { x: number; y: number };
  shake(strength: 1 | 2): void;
  flash(color: string, ms?: number): void;
  invert(frames: number): void;
  split(angleDeg: number): void;
  sfx(text: string, x: number, y: number, size: number, rot: number, color: string): void;
}

export interface Ability {
  update(t: number, dt: number): void;
  dispose(): void;
}

const INK = '#0b0710';
const GOLD = '#ffcf3a';
const TAU = Math.PI * 2;
const rand = (a: number, b: number) => a + Math.random() * (b - a);
const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const easeOutCubic = (x: number) => 1 - Math.pow(1 - x, 3);
const pick = <T,>(a: T[]): T => a[Math.floor(Math.random() * a.length)];

function count(ctx: AbilityCtx, base: [number, number, number, number, number]): number {
  const n = ctx.kind !== 'win' ? base[0] : base[ctx.tier];
  return Math.max(2, Math.round(n * ctx.q));
}

/** The empty half of the frame (where the titles are not). */
function heroHalf(ctx: AbilityCtx): { x0: number; x1: number; cx: number } {
  if (ctx.side === 0) return { x0: 0, x1: ctx.W, cx: ctx.W / 2 };
  return ctx.side < 0 ? { x0: 0, x1: ctx.W * 0.58, cx: ctx.W * 0.3 } : { x0: ctx.W * 0.42, x1: ctx.W, cx: ctx.W * 0.7 };
}

/* ───────────────────────── drawing primitives ───────────────────────── */

function inked(c: CanvasRenderingContext2D, fill: string, lw = 3): void {
  c.fillStyle = fill;
  c.fill();
  c.lineWidth = lw;
  c.strokeStyle = INK;
  c.stroke();
}

function starburst(c: CanvasRenderingContext2D, x: number, y: number, r0: number, r1: number, n: number, rot: number, fill: string, lw = 4): void {
  c.beginPath();
  for (let i = 0; i < n * 2; i++) {
    const a = rot + (i / (n * 2)) * TAU;
    const r = i % 2 ? r0 : r1 * (i % 4 === 0 ? 1 : 0.78);
    const px = x + Math.cos(a) * r;
    const py = y + Math.sin(a) * r;
    if (i) c.lineTo(px, py);
    else c.moveTo(px, py);
  }
  c.closePath();
  inked(c, fill, lw);
}

function chipShape(c: CanvasRenderingContext2D, x: number, y: number, r: number, rot: number, squash: number, color: string): void {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.scale(1, Math.max(0.15, Math.abs(squash)));
  c.beginPath();
  c.arc(0, 0, r, 0, TAU);
  inked(c, color, 2.5 / Math.max(0.3, Math.abs(squash)));
  c.fillStyle = '#fff';
  for (let i = 0; i < 6; i++) {
    c.save();
    c.rotate((i / 6) * TAU);
    c.fillRect(r * 0.62, -r * 0.12, r * 0.34, r * 0.24);
    c.restore();
  }
  c.beginPath();
  c.arc(0, 0, r * 0.5, 0, TAU);
  c.strokeStyle = 'rgba(255,255,255,.8)';
  c.lineWidth = 1.5;
  c.stroke();
  c.restore();
}

function coinShape(c: CanvasRenderingContext2D, x: number, y: number, r: number, spin: number): void {
  c.save();
  c.translate(x, y);
  c.scale(Math.max(0.12, Math.abs(Math.cos(spin))), 1);
  c.beginPath();
  c.arc(0, 0, r, 0, TAU);
  inked(c, GOLD, 2.5);
  c.beginPath();
  c.arc(-r * 0.15, -r * 0.15, r * 0.55, Math.PI, Math.PI * 1.5);
  c.strokeStyle = '#fff6c0';
  c.lineWidth = 2;
  c.stroke();
  c.restore();
}

function cardShape(c: CanvasRenderingContext2D, x: number, y: number, w: number, rot: number, flipX: number, face: string | null, red = true): void {
  const h = w * 1.4;
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.scale(flipX, 1);
  c.beginPath();
  c.roundRect(-w / 2, -h / 2, w, h, w * 0.1);
  if (face === null || flipX < 0) {
    inked(c, '#8a0a1a', 3);
    c.strokeStyle = GOLD;
    c.lineWidth = 1.5;
    c.strokeRect(-w * 0.36, -h * 0.38, w * 0.72, h * 0.76);
  } else {
    inked(c, '#fffaf0', 3);
    c.fillStyle = red ? '#d8102e' : INK;
    c.font = `${Math.round(w * 0.42)}px Bangers, Anton, sans-serif`;
    c.textAlign = 'left';
    c.textBaseline = 'top';
    c.fillText(face, -w * 0.42, -h * 0.47);
    heart(c, 0, h * 0.06, w * 0.34, red ? '#d8102e' : INK);
  }
  c.restore();
}

function heart(c: CanvasRenderingContext2D, x: number, y: number, s: number, fill: string, lw = 0): void {
  c.beginPath();
  c.moveTo(x, y + s * 0.6);
  c.bezierCurveTo(x - s * 1.1, y - s * 0.1, x - s * 0.5, y - s * 0.9, x, y - s * 0.35);
  c.bezierCurveTo(x + s * 0.5, y - s * 0.9, x + s * 1.1, y - s * 0.1, x, y + s * 0.6);
  c.closePath();
  if (lw) inked(c, fill, lw);
  else {
    c.fillStyle = fill;
    c.fill();
  }
}

function butterflyShape(c: CanvasRenderingContext2D, x: number, y: number, s: number, flap: number, rot: number, color: string): void {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  for (const sx of [-1, 1]) {
    c.save();
    c.scale(sx * Math.max(0.1, flap), 1);
    c.beginPath();
    c.moveTo(0, 0);
    c.bezierCurveTo(s * 0.3, -s * 1.1, s * 1.2, -s * 1.0, s * 1.05, -s * 0.2);
    c.bezierCurveTo(s, s * 0.2, s * 0.4, s * 0.1, 0, 0);
    c.moveTo(0, 0);
    c.bezierCurveTo(s * 0.3, s * 0.3, s * 0.8, s * 0.9, s * 0.45, s * 0.9);
    c.bezierCurveTo(s * 0.2, s * 0.9, 0, s * 0.4, 0, 0);
    inked(c, color, 2);
    c.beginPath();
    c.arc(s * 0.62, -s * 0.45, s * 0.14, 0, TAU);
    c.fillStyle = INK;
    c.fill();
    c.restore();
  }
  c.fillStyle = INK;
  c.fillRect(-s * 0.06, -s * 0.4, s * 0.12, s * 0.9);
  c.restore();
}

/** Brush stroke from a to b, drawn on to progress p (0..1), with ragged edges. */
function brushStroke(c: CanvasRenderingContext2D, a: [number, number], b: [number, number], w: number, p: number, fill: string, seed: number, edge?: string): void {
  if (p <= 0) return;
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const l = Math.hypot(dx, dy) || 1;
  const nx = -dy / l;
  const ny = dx / l;
  const N = 28;
  const top: [number, number][] = [];
  const bot: [number, number][] = [];
  let s = seed;
  const r = () => {
    s = (s * 9301 + 49297) % 233280;
    return s / 233280;
  };
  for (let i = 0; i <= N; i++) {
    const k = (i / N) * p;
    const x = a[0] + dx * k;
    const y = a[1] + dy * k;
    const ww = w * (0.35 + 0.65 * Math.sin(Math.PI * Math.min(1, (i / N) * 1.05))) * (0.85 + r() * 0.3);
    top.push([x + nx * ww * 0.5, y + ny * ww * 0.5]);
    bot.push([x - nx * ww * (0.25 + r() * 0.3), y - ny * ww * (0.25 + r() * 0.3)]);
  }
  c.beginPath();
  top.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  for (let i = bot.length - 1; i >= 0; i--) c.lineTo(bot[i][0], bot[i][1]);
  c.closePath();
  c.fillStyle = fill;
  c.fill();
  if (edge) {
    c.beginPath();
    top.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
    c.strokeStyle = edge;
    c.lineWidth = 3;
    c.stroke();
  }
}

/* ───────────────────────── shared particles ───────────────────────── */

interface Pt {
  x: number;
  y: number;
  vx: number;
  vy: number;
  rot: number;
  vr: number;
  age: number;
  life: number;
  size: number;
  color: string;
  k: number;
}

const CHIP_COLORS = ['#c8102e', GOLD, '#141018', '#1d4fd0', '#f4efe4', '#0f8a4e'];

class Particles {
  list: Pt[] = [];
  constructor(private gravity = 1400) {}
  burst(x: number, y: number, n: number, speed: [number, number], opts: Partial<Pt> & { spread?: number; dir?: number; colors?: string[] } = {}): void {
    const spread = opts.spread ?? TAU;
    const dir = opts.dir ?? -Math.PI / 2;
    for (let i = 0; i < n; i++) {
      const a = dir + (Math.random() - 0.5) * spread;
      const v = rand(speed[0], speed[1]);
      this.list.push({
        x,
        y,
        vx: Math.cos(a) * v,
        vy: Math.sin(a) * v,
        rot: rand(0, TAU),
        vr: rand(-12, 12),
        age: -(opts.age ?? 0) * Math.random(),
        life: opts.life ?? rand(1.2, 2),
        size: (opts.size ?? 14) * rand(0.75, 1.25),
        color: opts.colors ? pick(opts.colors) : (opts.color ?? pick(CHIP_COLORS)),
        k: Math.floor(Math.random() * 1000),
      });
    }
  }
  step(dt: number, drag = 0.6): void {
    for (const p of this.list) {
      p.age += dt;
      if (p.age < 0) continue;
      p.vy += this.gravity * dt;
      p.vx *= 1 - drag * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.vr * dt;
    }
    this.list = this.list.filter((p) => p.age < p.life);
  }
}

function drawChips(c: CanvasRenderingContext2D, ps: Particles): void {
  for (const p of ps.list) if (p.age >= 0) chipShape(c, p.x, p.y, p.size, p.rot * 0.3, Math.cos(p.rot), p.color);
}
function drawCoins(c: CanvasRenderingContext2D, ps: Particles): void {
  for (const p of ps.list) if (p.age >= 0) coinShape(c, p.x, p.y, p.size, p.rot);
}
function drawBills(c: CanvasRenderingContext2D, ps: Particles): void {
  for (const p of ps.list) {
    if (p.age < 0) continue;
    c.save();
    c.translate(p.x, p.y);
    c.rotate(p.rot * 0.4);
    c.scale(Math.cos(p.rot), 1);
    c.beginPath();
    c.rect(-p.size * 1.2, -p.size * 0.55, p.size * 2.4, p.size * 1.1);
    inked(c, '#7ac46a', 2);
    c.beginPath();
    c.arc(0, 0, p.size * 0.32, 0, TAU);
    c.strokeStyle = '#2a6a2a';
    c.lineWidth = 2;
    c.stroke();
    c.restore();
  }
}

/* ════════════════════════ 0 龙哥 — GOLDEN DRAGON ════════════════════════ */

const DRAGON_TINTS = [
  { body: GOLD, scale: '#b87a10', belly: '#fff1b0', hi: '#ffffff' },
  { body: '#2fd39a', scale: '#0a6a4a', belly: '#d8ffe8', hi: '#ffffff' },
  { body: '#ff4a1a', scale: '#8a0a0a', belly: '#ffd34d', hi: '#fff1b0' },
];

class GoldenDragon implements Ability {
  private pts: [number, number][] = [];
  private coins = new Particles(1500);
  private chips = new Particles(1500);
  private roared = false;
  private tint;
  private n: number;
  constructor(private ctx: AbilityCtx) {
    this.tint = DRAGON_TINTS[ctx.variant % DRAGON_TINTS.length];
    this.n = 44;
  }
  /** head position along its flight at u (0..1) */
  private path(u: number): [number, number] {
    const { W, H, side } = this.ctx;
    const dir = side <= 0 ? 1 : -1;
    const v = this.ctx.variant % 3;
    if (v === 1) {
      // dive from the sky onto the table
      const x = W * (0.5 + dir * (0.35 - u * 0.5)) + Math.sin(u * 9) * W * 0.06;
      const y = -H * 0.2 + u * H * 1.3;
      return [x, y];
    }
    if (v === 2) {
      // figure-8 coil around the hero
      const cx = W * (side === 0 ? 0.5 : side < 0 ? 0.3 : 0.7);
      const a = u * TAU * 1.3 - 0.6;
      return [cx + Math.sin(a) * W * 0.34, H * 0.48 + Math.sin(a * 2) * H * 0.22 + (1 - u) * -H * 0.5];
    }
    // sweeping helix across the frame
    const x = W * (dir > 0 ? -0.2 + u * 1.45 : 1.2 - u * 1.45);
    const y = H * (0.7 - 0.35 * Math.sin(u * Math.PI)) + Math.sin(u * 14) * H * 0.08;
    return [x, y];
  }
  update(t: number, dt: number): void {
    const { back, front, W, H } = this.ctx;
    const span = this.ctx.dur * 0.9;
    const u = clamp01(t / span);
    // trail of body points (head first), sampled backwards along the path
    this.pts = [];
    for (let i = 0; i < this.n; i++) this.pts.push(this.path(Math.max(0, u - i * 0.012)));
    const head = this.pts[0];
    if (!this.roared && u > 0.42) {
      this.roared = true;
      sfx.dragonRoar(this.ctx.tier);
      this.ctx.shake(this.ctx.tier >= 3 ? 2 : 1);
      if (this.ctx.tier >= 3) this.ctx.flash('#fff6c0', 140);
      this.ctx.sfx('ROOOAR!!', head[0] - 120, head[1] - 140, 70, -8, GOLD);
      this.coins.burst(head[0], head[1], count(this.ctx, [26, 14, 26, 40, 60]), [500, 1100], { size: 13, life: 2.2 });
      this.chips.burst(head[0], head[1], count(this.ctx, [14, 8, 14, 22, 34]), [400, 1000], { size: 15, life: 2.2 });
    }
    if (u > 0.05 && u < 0.9 && Math.random() < 0.5 * this.ctx.q) this.coins.burst(this.pts[12][0], this.pts[12][1], 1, [100, 300], { size: 10, life: 1.6, dir: Math.PI / 2, spread: 1 });
    this.coins.step(dt);
    this.chips.step(dt);

    // the tail half passes behind the hero, the head half in front
    back.clearRect(0, 0, W, H);
    front.clearRect(0, 0, W, H);
    const mid = Math.floor(this.n * 0.45);
    this.body(back, this.pts.slice(mid - 1), mid - 1);
    this.body(front, this.pts.slice(0, mid + 1), 0);
    this.drawHead(front, head, this.pts[2]);
    drawCoins(front, this.coins);
    drawChips(front, this.chips);
  }
  private body(c: CanvasRenderingContext2D, pts: [number, number][], offset: number): void {
    if (pts.length < 2) return;
    const s = Math.min(this.ctx.W, this.ctx.H) / 900;
    const width = (i: number) => (64 - ((i + offset) / this.n) * 46) * s;
    const stroke = (w: (i: number) => number, color: string, dash?: number[]) => {
      c.strokeStyle = color;
      c.lineCap = 'round';
      c.lineJoin = 'round';
      if (dash) c.setLineDash(dash);
      for (let i = 0; i < pts.length - 1; i++) {
        c.beginPath();
        c.moveTo(pts[i][0], pts[i][1]);
        c.lineTo(pts[i + 1][0], pts[i + 1][1]);
        c.lineWidth = w(i);
        c.stroke();
      }
      c.setLineDash([]);
    };
    stroke((i) => width(i) + 10 * s, INK);
    stroke((i) => width(i), this.tint.body);
    stroke((i) => width(i) * 0.55, this.tint.scale, [10 * s, 8 * s]);
    stroke((i) => width(i) * 0.18, this.tint.belly);
    // dorsal spines
    c.fillStyle = INK;
    for (let i = 1; i < pts.length - 1; i += 2) {
      const [x0, y0] = pts[i];
      const [x1, y1] = pts[i + 1];
      const l = Math.hypot(x1 - x0, y1 - y0) || 1;
      const nx = -(y1 - y0) / l;
      const ny = (x1 - x0) / l;
      const w = width(i) / 2;
      c.beginPath();
      c.moveTo(x0 + nx * w, y0 + ny * w);
      c.lineTo(x0 + nx * (w + 18 * s) + (x1 - x0) * 0.6, y0 + ny * (w + 18 * s) + (y1 - y0) * 0.6);
      c.lineTo(x1 + nx * w, y1 + ny * w);
      c.closePath();
      inked(c, '#c8102e', 2);
    }
  }
  private drawHead(c: CanvasRenderingContext2D, h: [number, number], prev: [number, number]): void {
    const s = Math.min(this.ctx.W, this.ctx.H) / 900;
    const ang = Math.atan2(h[1] - prev[1], h[0] - prev[0]);
    c.save();
    c.translate(h[0], h[1]);
    c.rotate(ang);
    c.scale(s * 1.25, s * 1.25 * (Math.cos(ang) < 0 ? -1 : 1));
    const T = this.tint;
    // horns
    c.beginPath();
    c.moveTo(-30, -26);
    c.quadraticCurveTo(-70, -70, -110, -60);
    c.quadraticCurveTo(-74, -50, -44, -14);
    inked(c, T.belly, 3);
    // upper jaw / skull
    c.beginPath();
    c.moveTo(-50, -34);
    c.quadraticCurveTo(10, -50, 70, -22);
    c.lineTo(84, -8);
    c.lineTo(40, -4);
    c.lineTo(-30, 6);
    c.closePath();
    inked(c, T.body, 4);
    // lower jaw (open)
    c.beginPath();
    c.moveTo(-30, 10);
    c.lineTo(50, 18);
    c.lineTo(66, 40);
    c.quadraticCurveTo(10, 40, -40, 24);
    c.closePath();
    inked(c, T.body, 4);
    c.beginPath();
    c.moveTo(-26, 6);
    c.lineTo(56, 4);
    c.lineTo(48, 18);
    c.lineTo(-24, 12);
    inked(c, '#7a0614', 2);
    // fangs
    c.fillStyle = '#fff';
    for (let i = 0; i < 4; i++) {
      c.beginPath();
      c.moveTo(-10 + i * 16, -2);
      c.lineTo(-4 + i * 16, 10);
      c.lineTo(2 + i * 16, -2);
      inked(c, '#fff', 1.5);
    }
    // eye + brow
    c.beginPath();
    c.ellipse(-6, -22, 10, 6, -0.2, 0, TAU);
    inked(c, '#fff', 2.5);
    c.beginPath();
    c.arc(-3, -22, 3, 0, TAU);
    c.fillStyle = '#c8102e';
    c.fill();
    c.beginPath();
    c.moveTo(-26, -34);
    c.lineTo(16, -26);
    c.lineTo(10, -36);
    c.closePath();
    c.fillStyle = INK;
    c.fill();
    // whiskers
    c.strokeStyle = INK;
    c.lineWidth = 3;
    c.beginPath();
    c.moveTo(60, -14);
    c.quadraticCurveTo(110, -60, 150, -40);
    c.moveTo(60, 26);
    c.quadraticCurveTo(100, 70, 150, 50);
    c.stroke();
    // mane
    for (let i = 0; i < 5; i++) {
      c.beginPath();
      c.moveTo(-40 - i * 6, -30 + i * 14);
      c.lineTo(-90 - i * 10, -40 + i * 22);
      c.lineTo(-46 - i * 6, -18 + i * 14);
      inked(c, '#c8102e', 2);
    }
    c.restore();
  }
  dispose(): void {}
}

/* ════════════════════════ 1 刃 — INK TIGER ════════════════════════ */

interface Slash {
  a: [number, number];
  b: [number, number];
  t0: number;
  w: number;
  seed: number;
}

class InkTiger implements Ability {
  private slashes: Slash[] = [];
  private ink = new Particles(900);
  private hit = false;
  private hitAt: number;
  constructor(private ctx: AbilityCtx) {
    const { W, H, tier, kind, variant } = ctx;
    const half = heroHalf(ctx);
    const big = Math.max(W, H);
    const n = kind === 'win' ? [0, 1, 2, 3, 4][tier] : 2;
    this.hitAt = 0.3;
    sfx.tigerLeap();
    const v = variant % 3;
    for (let i = 0; i < n; i++) {
      const t0 = 0.08 + i * 0.14;
      if (v === 1) {
        // claw rake: three parallel tears raked top → bottom
        const off = (i - (n - 1) / 2) * W * 0.07;
        const x = half.cx + off;
        this.slashes.push({ a: [x - W * 0.12, -H * 0.05], b: [x + W * 0.1, H * 1.05], t0, w: big * 0.04, seed: 11 + i });
      } else if (v === 2) {
        // whirl: strokes spinning round the centre
        const a = (i / n) * TAU + 0.4;
        const r = big * 0.6;
        this.slashes.push({ a: [half.cx + Math.cos(a) * r, H / 2 + Math.sin(a) * r], b: [half.cx - Math.cos(a + 0.5) * r, H / 2 - Math.sin(a + 0.5) * r], t0, w: big * 0.055, seed: 23 + i });
      } else {
        // X cross-slashes
        const flip = i % 2 ? -1 : 1;
        const y0 = H * (0.1 + (i % 3) * 0.08);
        this.slashes.push({ a: [half.cx - flip * W * 0.5, y0], b: [half.cx + flip * W * 0.5, H - y0], t0, w: big * 0.06, seed: 31 + i });
      }
    }
  }
  update(t: number, dt: number): void {
    const { front, W, H } = this.ctx;
    front.clearRect(0, 0, W, H);
    if (!this.hit && t > this.hitAt) {
      this.hit = true;
      sfx.tigerHit();
      this.ctx.shake(2);
      this.ctx.invert(this.ctx.tier >= 3 ? 3 : 1);
      if (this.ctx.tier >= 3 || this.ctx.kind === 'allin') this.ctx.split(-18 - Math.random() * 20);
      const half = heroHalf(this.ctx);
      this.ctx.sfx('SHINK!', half.cx - 120, H * 0.18, 84, -10, '#ffffff');
    }
    for (const s of this.slashes) {
      const p = easeOutCubic(clamp01((t - s.t0) / 0.14));
      if (p > 0 && p < 1 && Math.random() < 0.7) {
        const x = s.a[0] + (s.b[0] - s.a[0]) * p;
        const y = s.a[1] + (s.b[1] - s.a[1]) * p;
        this.ink.burst(x, y, Math.ceil(3 * this.ctx.q), [100, 600], { size: rand(3, 9), life: 0.9, color: INK });
      }
      const fade = 1 - clamp01((t - s.t0 - 0.7) / 0.6);
      front.globalAlpha = fade;
      brushStroke(front, s.a, s.b, s.w * 1.25, p, '#e0162f', s.seed + 1);
      brushStroke(front, s.a, s.b, s.w, p, INK, s.seed, '#ffffff');
      front.globalAlpha = 1;
    }
    this.ink.step(dt, 2);
    front.fillStyle = INK;
    for (const d of this.ink.list) {
      if (d.age < 0) continue;
      front.beginPath();
      front.arc(d.x, d.y, d.size * (1 - d.age / d.life), 0, TAU);
      front.fill();
    }
  }
  dispose(): void {}
}

/* ════════════════════════ 2 蝶姐 — BLOOD BUTTERFLIES ════════════════════════ */

interface Fly {
  x: number;
  y: number;
  vx: number;
  vy: number;
  s: number;
  ph: number;
  t0: number;
  orbit: number;
  r: number;
}

class BloodButterflies implements Ability {
  private flies: Fly[] = [];
  private petals = new Particles(60);
  private boomed = false;
  constructor(private ctx: AbilityCtx) {
    sfx.butterflies();
    const n = count(ctx, [40, 24, 40, 60, 90]);
    const c = ctx.chest();
    for (let i = 0; i < n; i++) {
      const a = rand(0, TAU);
      const v = rand(200, 700);
      this.flies.push({ x: c.x, y: c.y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 200, s: rand(10, 26), ph: rand(0, TAU), t0: rand(0, 0.4), orbit: rand(-1.5, 1.5), r: rand(0, 1) });
    }
  }
  update(t: number, dt: number): void {
    const { front, back, W, H, tier, variant } = this.ctx;
    front.clearRect(0, 0, W, H);
    back.clearRect(0, 0, W, H);
    const c = this.ctx.chest();
    // tier 4 / variant 2: giant wings unfurl behind her
    if (tier >= 4 || variant % 3 === 2) {
      const k = easeOutCubic(clamp01((t - 0.1) / 0.5));
      const beat = 0.85 + Math.sin(t * 9) * 0.15;
      butterflyShape(back, c.x, c.y - H * 0.05, Math.min(W, H) * 0.55 * k, beat, 0, 'rgba(208,16,46,.85)');
    }
    if (!this.boomed && t > 0.35) {
      this.boomed = true;
      this.ctx.flash('#ff2a3c', 120);
      this.ctx.shake(1);
      this.ctx.sfx('FWOOSH!', heroHalf(this.ctx).cx - 140, H * 0.76, 72, -8, '#ffcf3a');
      this.petals.burst(c.x, c.y, count(this.ctx, [20, 12, 20, 30, 44]), [200, 600], { size: 8, life: 2.4, colors: ['#d0102e', '#ff4d6d', '#8a0a1a'] });
    }
    for (const f of this.flies) {
      const lt = t - f.t0;
      if (lt < 0) continue;
      // burst outward, then curl into a swirl
      const ax = -(f.y - H * 0.5) * f.orbit;
      const ay = (f.x - W * 0.5) * f.orbit * 0.6;
      f.vx += ax * dt * 0.6;
      f.vy += ay * dt * 0.6 - 60 * dt;
      f.vx *= 1 - 0.9 * dt;
      f.vy *= 1 - 0.9 * dt;
      f.x += f.vx * dt;
      f.y += f.vy * dt;
      const flap = Math.abs(Math.sin(t * 22 + f.ph));
      const col = f.r < 0.75 ? '#d0102e' : f.r < 0.9 ? '#1a0208' : GOLD;
      butterflyShape(front, f.x, f.y, f.s, flap, Math.atan2(f.vy, f.vx) + Math.PI / 2, col);
    }
    this.petals.step(dt, 1.5);
    for (const p of this.petals.list) {
      if (p.age < 0) continue;
      front.save();
      front.translate(p.x, p.y);
      front.rotate(p.rot);
      front.beginPath();
      front.ellipse(0, 0, p.size, p.size * 0.5, 0, 0, TAU);
      inked(front, p.color, 1.5);
      front.restore();
    }
  }
  dispose(): void {}
}

/* ════════════════════════ 3 红玫 — TWIN-PISTOL BARRAGE ════════════════════════ */

interface Hole {
  x: number;
  y: number;
  t0: number;
  cracks: number[];
}

class GunBarrage implements Ability {
  private shots: { at: number; hand: 'a' | 'b'; x: number; y: number }[] = [];
  private fired = 0;
  private holes: Hole[] = [];
  private shells = new Particles(1600);
  private chips = new Particles(1500);
  private flashes: { x: number; y: number; t0: number; tx: number; ty: number }[] = [];
  constructor(private ctx: AbilityCtx) {
    const { W, H, tier, kind, dur } = ctx;
    const n = kind === 'win' ? [0, 6, 10, 16, 24][tier] : 10;
    const half = heroHalf(ctx);
    const heartShape = tier >= 4;
    for (let i = 0; i < n; i++) {
      let x = rand(half.x0 + W * 0.05, half.x1 - W * 0.05);
      let y = rand(H * 0.15, H * 0.85);
      if (heartShape) {
        const a = (i / n) * TAU;
        const hx = 16 * Math.pow(Math.sin(a), 3);
        const hy = -(13 * Math.cos(a) - 5 * Math.cos(2 * a) - 2 * Math.cos(3 * a) - Math.cos(4 * a));
        const sc = Math.min(W, H) * 0.018;
        x = half.cx + hx * sc;
        y = H * 0.45 + hy * sc;
      }
      this.shots.push({ at: 0.05 + (i / n) * dur * 0.7, hand: i % 2 ? 'a' : 'b', x, y });
    }
  }
  update(t: number, dt: number): void {
    const { front, W, H } = this.ctx;
    while (this.fired < this.shots.length && t >= this.shots[this.fired].at) {
      const s = this.shots[this.fired++];
      const m = this.ctx.hand(s.hand, 110);
      sfx.gunshot();
      this.flashes.push({ x: m.x, y: m.y, t0: t, tx: s.x, ty: s.y });
      this.holes.push({ x: s.x, y: s.y, t0: t, cracks: Array.from({ length: 7 }, () => rand(0, TAU)) });
      this.shells.burst(m.x, m.y, 1, [300, 500], { size: 5, life: 1.2, dir: -Math.PI / 2 + (s.hand === 'a' ? -0.6 : 0.6), spread: 0.6, color: GOLD });
      if (this.fired % 3 === 0) this.chips.burst(s.x, s.y, Math.ceil(4 * this.ctx.q), [200, 600], { size: 11, life: 1.4 });
      if (this.fired % 4 === 1) this.ctx.shake(1);
      if (this.fired === 1) this.ctx.sfx('BLAM!', s.x - 80, s.y - 120, 78, -10, '#ffe14d');
      if (this.fired === 6) this.ctx.sfx('BLAM! BLAM!', heroHalf(this.ctx).cx - 180, H * 0.78, 64, 6, '#ffffff');
    }
    front.clearRect(0, 0, W, H);
    // bullet holes in the "glass"
    for (const h of this.holes) {
      const k = clamp01((t - h.t0) / 0.06);
      front.strokeStyle = 'rgba(255,255,255,.9)';
      front.lineWidth = 1.6;
      front.beginPath();
      for (const a of h.cracks) {
        const r = 26 + (a * 7) % 22;
        front.moveTo(h.x, h.y);
        front.lineTo(h.x + Math.cos(a) * r * k, h.y + Math.sin(a) * r * k);
      }
      front.stroke();
      front.beginPath();
      front.arc(h.x, h.y, 9, 0, TAU);
      inked(front, '#140a10', 3);
      front.beginPath();
      front.arc(h.x, h.y, 13, 0, TAU);
      front.strokeStyle = 'rgba(255,255,255,.7)';
      front.stroke();
    }
    // muzzle flashes + tracers
    for (const f of this.flashes) {
      const a = t - f.t0;
      if (a > 0.12) continue;
      const k = 1 - a / 0.12;
      front.strokeStyle = `rgba(255,240,160,${k})`;
      front.lineWidth = 4;
      front.beginPath();
      front.moveTo(f.x, f.y);
      front.lineTo(f.tx, f.ty);
      front.stroke();
      starburst(front, f.x, f.y, 14 * k + 6, 46 * k + 10, 8, a * 20, '#fff1a0', 3);
      starburst(front, f.x, f.y, 6, 22 * k + 6, 6, -a * 20, '#ffffff', 0);
    }
    this.shells.step(dt, 0.3);
    for (const s of this.shells.list) {
      if (s.age < 0) continue;
      front.save();
      front.translate(s.x, s.y);
      front.rotate(s.rot);
      front.beginPath();
      front.rect(-3, -7, 6, 14);
      inked(front, GOLD, 1.5);
      front.restore();
    }
    this.chips.step(dt);
    drawChips(front, this.chips);
  }
  dispose(): void {}
}

/* ════════════════════════ 4 莉莎 — CARD MAGIC ════════════════════════ */

interface FlyCard {
  x0: number;
  y0: number;
  x1: number;
  y1: number;
  t0: number;
  rot: number;
  face: string;
  red: boolean;
  w: number;
}

const ROYAL = ['A', 'K', 'Q', 'J', '10'];

class CardMagic implements Ability {
  private cards: FlyCard[] = [];
  private storm: { a: number; r: number; y: number; s: number; face: string }[] = [];
  private thrown = 0;
  private kissed = false;
  private rowFlipped = 0;
  constructor(private ctx: AbilityCtx) {
    const { W, H, tier, kind } = ctx;
    const half = heroHalf(ctx);
    const n = kind === 'win' ? [0, 3, 5, 6, 5][tier] : 4;
    const w = Math.min(W, H) * 0.075;
    for (let i = 0; i < n; i++) {
      this.cards.push({
        x0: 0,
        y0: 0,
        x1: rand(half.x0 + W * 0.08, half.x1 - W * 0.08),
        y1: rand(H * 0.42, H * 0.85),
        t0: 0.05 + i * 0.12,
        rot: rand(-0.5, 0.5),
        face: pick(ROYAL),
        red: Math.random() < 0.7,
        w,
      });
    }
    if (tier >= 3 || ctx.variant % 2 === 1) {
      const m = count(ctx, [24, 16, 24, 36, 48]);
      for (let i = 0; i < m; i++) this.storm.push({ a: rand(0, TAU), r: rand(0.18, 0.42), y: rand(0.15, 0.95), s: rand(0.6, 1.1), face: pick(ROYAL) });
      sfx.cardStorm();
    }
  }
  update(t: number, dt: number): void {
    void dt;
    const { front, back, W, H, tier } = this.ctx;
    front.clearRect(0, 0, W, H);
    back.clearRect(0, 0, W, H);
    const c = this.ctx.chest();
    // tornado: back half behind her, front half in front
    for (const s of this.storm) {
      const a = s.a + t * (5 + s.r * 4);
      const r = Math.min(W, H) * s.r * (0.6 + t * 0.4);
      const x = c.x + Math.cos(a) * r;
      const y = H * s.y - t * 60;
      const front2 = Math.sin(a) > 0;
      cardShape(front2 ? front : back, x, y, Math.min(W, H) * 0.05 * s.s, a * 0.5, Math.cos(a * 2), s.face);
    }
    // thrown cards stab the "screen"
    for (const cd of this.cards) {
      const lt = t - cd.t0;
      if (lt < 0) continue;
      if (cd.x0 === 0 && cd.y0 === 0) {
        const h = this.ctx.hand('b', 60);
        cd.x0 = h.x;
        cd.y0 = h.y;
        sfx.cardThrow();
      }
      const k = clamp01(lt / 0.18);
      const x = cd.x0 + (cd.x1 - cd.x0) * easeOutCubic(k);
      const y = cd.y0 + (cd.y1 - cd.y0) * easeOutCubic(k);
      const spin = k < 1 ? lt * 40 : cd.rot + Math.sin(lt * 40) * Math.exp(-lt * 8) * 0.2;
      if (k >= 1 && lt - dt < 0.18 + 1e-3) {
        sfx.cardStab();
        this.thrown++;
        if (this.thrown === 1) this.ctx.sfx('THWIP!', x - 60, y - 110, 64, -12, '#ffffff');
      }
      cardShape(front, x, y, cd.w * (k < 1 ? 0.7 + 0.3 * k : 1), spin, 1, cd.face, cd.red);
    }
    // royal flush: five hearts flip in a row, sealed with a kiss
    if (tier >= 4) {
      const half = heroHalf(this.ctx);
      const w = Math.min(W * 0.085, H * 0.1);
      for (let i = 0; i < 5; i++) {
        const t0 = 0.5 + i * 0.12;
        const lt = t - t0;
        if (lt < 0) continue;
        if (this.rowFlipped <= i && lt > 0.12) {
          this.rowFlipped = i + 1;
          sfx.cardFlip(i);
          if (i === 4) sfx.royalFlush();
        }
        const flip = Math.cos(Math.PI * (1 - clamp01(lt / 0.24)));
        cardShape(front, half.cx + (i - 2) * w * 1.15, H * 0.7, w, 0, flip, ROYAL[i]);
      }
      if (!this.kissed && t > 1.3) {
        this.kissed = true;
        sfx.kiss();
        this.ctx.sfx('MWAH ♥', half.cx - 100, H * 0.5, 60, -6, '#ff4d6d');
      }
      if (this.kissed) {
        front.save();
        front.translate(half.cx + w * 2.6, H * 0.55);
        front.rotate(-0.3);
        lips(front, Math.min(W, H) * 0.06);
        front.restore();
      }
    }
  }
  dispose(): void {}
}

function lips(c: CanvasRenderingContext2D, s: number): void {
  c.fillStyle = '#d8102e';
  c.beginPath();
  c.moveTo(-s, 0);
  c.quadraticCurveTo(-s * 0.5, -s * 0.6, 0, -s * 0.2);
  c.quadraticCurveTo(s * 0.5, -s * 0.6, s, 0);
  c.quadraticCurveTo(0, s * 0.1, -s, 0);
  c.fill();
  c.beginPath();
  c.moveTo(-s * 0.95, s * 0.05);
  c.quadraticCurveTo(0, s * 0.9, s * 0.95, s * 0.05);
  c.quadraticCurveTo(0, s * 0.25, -s * 0.95, s * 0.05);
  c.fill();
}

/* ════════════════════════ 99 莉莎 — DEALER GLAM ════════════════════════ */

class DealerGlam implements Ability {
  private confetti = new Particles(500);
  private chips = new Particles(1400);
  private bills = new Particles(240);
  private popped = false;
  constructor(private ctx: AbilityCtx) {}
  update(t: number, dt: number): void {
    const { front, W, H } = this.ctx;
    if (!this.popped && t > 0.1) {
      this.popped = true;
      sfx.dealerGlam();
      const h = this.ctx.hand('b', 50);
      this.confetti.burst(W * 0.5, -20, count(this.ctx, [60, 60, 60, 60, 60]), [50, 300], { size: 7, life: 2.4, dir: Math.PI / 2, spread: 2, colors: ['#ffcf3a', '#ff2a3c', '#ffffff', '#ff4d6d', '#2de2ff'] });
      for (const p of this.confetti.list) p.x = rand(0, W);
      const v = this.ctx.variant % 2;
      if (v) this.bills.burst(h.x, h.y, count(this.ctx, [14, 14, 14, 14, 14]), [300, 700], { size: 14, life: 2.2 });
      else this.chips.burst(h.x, h.y, count(this.ctx, [16, 16, 16, 16, 16]), [400, 900], { size: 12, life: 2 });
    }
    this.confetti.step(dt, 3);
    this.chips.step(dt);
    this.bills.step(dt, 3);
    front.clearRect(0, 0, W, H);
    for (const p of this.confetti.list) {
      if (p.age < 0) continue;
      front.save();
      front.translate(p.x + Math.sin(t * 6 + p.k) * 10, p.y);
      front.rotate(p.rot);
      front.fillStyle = p.color;
      front.fillRect(-p.size / 2, -p.size * 0.3, p.size, p.size * 0.6 * Math.abs(Math.cos(p.rot * 2)) + 1);
      front.restore();
    }
    drawChips(front, this.chips);
    drawBills(front, this.bills);
  }
  dispose(): void {}
}

/* ───────────────────────── registry ───────────────────────── */

/** How many visual variants each signature ability has (ctx.variant is 0..n-1). */
export function abilityVariants(id: number): number {
  switch (id) {
    case 0:
    case 1:
    case 2:
      return 3;
    case 4:
    case 99:
      return 2;
    default:
      return 1;
  }
}

export function makeAbility(id: number, ctx: AbilityCtx): Ability {
  switch (id) {
    case 0:
      return new GoldenDragon(ctx);
    case 1:
      return new InkTiger(ctx);
    case 2:
      return new BloodButterflies(ctx);
    case 3:
      return new GunBarrage(ctx);
    case 4:
      return new CardMagic(ctx);
    default:
      return new DealerGlam(ctx);
  }
}
