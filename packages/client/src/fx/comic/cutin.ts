/**
 * Full-screen character cut-ins (ALL IN / big wins / the dealer's call) as
 * American-comic splash panels: a tilted, ink-framed panel with Ben-Day dots,
 * speed lines and a jagged burst behind the 2D figure, a coloured "power"
 * silhouette, the signature move on Canvas2D, and caption boxes for titles.
 *
 * No WebGL: the figure is an inline SVG that is only transformed, plus a few
 * arm re-inks per frame, so a cut-in is cheap even on low-end phones.
 */
import { type Ability, type AbilityCtx, abilityVariants, makeAbility } from './abilities.js';
import { pickVariant } from '../variants.js';
import { getCharacter } from './characters.js';
import { sfx } from '../../audio/sfxKit.js';
import { type FighterCue, voice } from '../../audio/voice.js';
import { ComicFigure, type Pose, mixPose, poseFor } from './figure.js';
import { burstD } from './ink.js';
import { frameGate, getFxTier, reportFrame } from '../../utils/perf.js';

export type CutInKind = 'allin' | 'win' | 'dealer';

export interface CutInOptions {
  /** 0..4 fighters, 99 = the dealer on duty */
  characterId: number;
  kind: CutInKind;
  tier: 1 | 2 | 3 | 4;
  playerName: string;
  caption?: string;
  amount?: number;
}

interface Job {
  o: CutInOptions;
  speed: number;
  resolve: () => void;
}

const Z_INDEX = 58;
const INK = '#0b0710';
const rand = (a: number, b: number) => a + Math.random() * (b - a);
const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const easeOutCubic = (x: number) => 1 - Math.pow(1 - x, 3);
const easeOutBack = (x: number) => 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);

/* ───────────────────────── palettes (comic primaries) ───────────────────────── */

interface Palette {
  /** panel background: inner → outer */
  base: [string, string];
  /** burst fill behind the hero */
  burst: string;
  /** Ben-Day dot colour */
  dots: string;
  lines: string;
  /** power silhouette colour */
  aura: string;
}

const PALETTES: Record<number, { win: Palette; allin: Palette }> = {
  0: {
    win: { base: ['#ffe14d', '#ff7a1a'], burst: '#fff6c0', dots: '#c8102e', lines: 'rgba(120,8,16,.5)', aura: '#c8102e' },
    allin: { base: ['#ff3a2a', '#7a0612'], burst: '#ffe14d', dots: '#2a0206', lines: 'rgba(255,225,77,.55)', aura: '#ffcf3a' },
  },
  1: {
    win: { base: ['#3a6aff', '#0a1450'], burst: '#e8f0ff', dots: '#02051a', lines: 'rgba(255,255,255,.4)', aura: '#e0162f' },
    allin: { base: ['#ffffff', '#c8d4ff'], burst: '#e0162f', dots: '#2b3fa8', lines: 'rgba(11,7,16,.55)', aura: '#2b3fa8' },
  },
  2: {
    win: { base: ['#ff4d6d', '#5a0414'], burst: '#ffe14d', dots: '#1e0208', lines: 'rgba(255,207,58,.45)', aura: '#ffcf3a' },
    allin: { base: ['#ffe14d', '#ff7a1a'], burst: '#ffffff', dots: '#d0102e', lines: 'rgba(122,6,24,.5)', aura: '#d0102e' },
  },
  3: {
    win: { base: ['#ffe14d', '#ff2a3c'], burst: '#ffffff', dots: '#1a0104', lines: 'rgba(26,1,4,.5)', aura: '#141018' },
    allin: { base: ['#1a1a40', '#04040e'], burst: '#ff2a3c', dots: '#ff2a3c', lines: 'rgba(255,211,77,.5)', aura: '#ff2a3c' },
  },
  4: {
    win: { base: ['#ff7aa0', '#7a0a30'], burst: '#fff1b0', dots: '#2a0212', lines: 'rgba(255,241,176,.45)', aura: '#ffd34d' },
    allin: { base: ['#2de2ff', '#0a2a6a'], burst: '#ffffff', dots: '#e8243f', lines: 'rgba(255,255,255,.45)', aura: '#e8243f' },
  },
  99: {
    win: { base: ['#ffe14d', '#e8243f'], burst: '#ffffff', dots: '#7a0a18', lines: 'rgba(122,10,24,.45)', aura: '#c8102e' },
    allin: { base: ['#ffe14d', '#e8243f'], burst: '#ffffff', dots: '#7a0a18', lines: 'rgba(122,10,24,.45)', aura: '#c8102e' },
  },
};

/* ───────────────────────── one-time CSS ───────────────────────── */

function injectStyle(): void {
  if (document.getElementById('comic-cutin-style')) return;
  const st = document.createElement('style');
  st.id = 'comic-cutin-style';
  st.textContent = `
@keyframes comic-wipe { to { clip-path: inset(0 0 0 0); } }
@keyframes comic-pop { from { transform: scale(2.2); opacity: 0; } to { transform: scale(1); opacity: 1; } }
@keyframes comic-jit { 0%,100% { transform: translate(0,0) rotate(var(--r)); } 33% { transform: translate(2px,-1px) rotate(var(--r)); } 66% { transform: translate(-1px,2px) rotate(var(--r)); } }
@keyframes comic-slam { 0% { transform: scale(2.6) rotate(var(--r)); opacity: 0; } 60% { transform: scale(.94) rotate(var(--r)); opacity: 1; } 100% { transform: scale(1) rotate(var(--r)); opacity: 1; } }
@keyframes comic-spin { to { transform: translate(-50%,-50%) rotate(360deg); } }
@keyframes comic-shake1 { 0%,100% { transform: translate(0,0); } 25% { transform: translate(-4px,3px); } 50% { transform: translate(4px,-3px); } 75% { transform: translate(-2px,-2px); } }
@keyframes comic-shake2 { 0%,100% { transform: translate(0,0) rotate(0); } 15% { transform: translate(-12px,8px) rotate(-.6deg); } 35% { transform: translate(10px,-9px) rotate(.5deg); } 55% { transform: translate(-7px,-5px); } 75% { transform: translate(5px,4px); } }
body.comic-shake-1 { animation: comic-shake1 .22s linear; }
body.comic-shake-2 { animation: comic-shake2 .45s cubic-bezier(.3,.7,.4,1); }
.comic-sfx { position:absolute; white-space:nowrap; font-family: var(--font-comic, 'Bangers', 'Anton', sans-serif); letter-spacing:.04em; line-height:1; paint-order: stroke fill; -webkit-text-stroke: .12em ${INK}; text-shadow: .07em .09em 0 ${INK}; animation: comic-slam .22s ease-out both, comic-jit .16s steps(2) .22s infinite; }
`;
  document.head.appendChild(st);
}

/* ───────────────────────── DOM builders ───────────────────────── */

function el(tag: string, css: string, parent?: HTMLElement): HTMLElement {
  const e = document.createElement(tag);
  e.style.cssText = css;
  parent?.appendChild(e);
  return e;
}

function svg(w: number, h: number): SVGSVGElement {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  s.setAttribute('width', String(w));
  s.setAttribute('height', String(h));
  s.setAttribute('viewBox', `0 0 ${w} ${h}`);
  s.style.cssText = 'position:absolute;inset:0;pointer-events:none';
  return s;
}

function path(d: string, attrs: Record<string, string | number>): SVGPathElement {
  const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  p.setAttribute('d', d);
  for (const [k, v] of Object.entries(attrs)) p.setAttribute(k, String(v));
  return p;
}

/** Radial speed lines centred at (cx, cy). */
function speedLines(W: number, H: number, cx: number, cy: number, color: string, density = 1): SVGSVGElement {
  const s = svg(W, H);
  const R = Math.hypot(W, H);
  const n = Math.round(70 * density);
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 + rand(-0.03, 0.03);
    const sp = rand(0.004, 0.016);
    const r0 = Math.min(W, H) * rand(0.36, 0.62);
    d += `M${(cx + Math.cos(a) * r0).toFixed(1)} ${(cy + Math.sin(a) * r0).toFixed(1)}L${(cx + Math.cos(a - sp) * R).toFixed(1)} ${(cy + Math.sin(a - sp) * R).toFixed(1)}L${(cx + Math.cos(a + sp) * R).toFixed(1)} ${(cy + Math.sin(a + sp) * R).toFixed(1)}Z`;
  }
  s.appendChild(path(d, { fill: color }));
  return s;
}

function fitFont(text: string, width: number, max: number): number {
  let em = 0;
  for (const ch of text) em += /[　-鿿＀-￯]/.test(ch) ? 1.0 : ch === '·' ? 0.9 : ch === '!' || ch === ' ' ? 0.32 : 0.5;
  return Math.max(18, Math.min(max, (width * 0.9) / Math.max(1, em + 0.3)));
}

/* ───────────────────────── director ───────────────────────── */

class CutInDirector {
  private host: HTMLDivElement | null = null;
  private queue: Job[] = [];
  private busy = false;
  private sideFlip = false;
  private abort: (() => void) | null = null;
  /** figures kept between cut-ins (building one is a big innerHTML parse) */
  private pool = new Map<number, ComicFigure>();
  /** dev-only: slow motion for inspection (1 = normal) */
  timeScale = 1;

  play(o: CutInOptions): Promise<void> {
    return new Promise((resolve) => {
      const job: Job = { o, speed: 1, resolve };
      if (this.busy) {
        job.speed = 1.3;
        this.queue.push(job);
        while (this.queue.length > 2) this.queue.shift()!.resolve();
      } else {
        this.queue.push(job);
        this.next();
      }
    });
  }

  clear(): void {
    for (const j of this.queue) j.resolve();
    this.queue = [];
    this.abort?.();
  }

  isBusy(): boolean {
    return this.busy;
  }

  /** Build the figures for these characters ahead of time, in idle slices. */
  prewarm(ids: number[]): void {
    const todo = [...new Set([...ids, 99, ...(getFxTier() === 'low' ? [] : ids.map((i) => i + 1000))])].filter((id) => !this.pool.has(id));
    const idle = (fn: () => void) => (typeof requestIdleCallback === 'function' ? requestIdleCallback(fn, { timeout: 2000 }) : window.setTimeout(fn, 200));
    const step = () => {
      const id = todo.shift();
      if (id === undefined) return;
      if (!this.pool.has(id)) this.pool.set(id, new ComicFigure(id >= 1000 ? id - 1000 : id));
      idle(step);
    };
    idle(step);
  }

  release(): void {
    this.clear();
    if (!this.busy) {
      this.pool.clear();
      this.host?.remove();
      this.host = null;
    }
  }

  private figure(id: number): ComicFigure {
    let f = this.pool.get(id);
    if (!f) {
      f = new ComicFigure(id >= 1000 ? id - 1000 : id);
      this.pool.set(id, f);
    }
    return f;
  }

  private ensureHost(): HTMLDivElement {
    if (this.host && this.host.isConnected) return this.host;
    injectStyle();
    this.host = document.createElement('div');
    this.host.style.cssText = `position:fixed;inset:0;z-index:${Z_INDEX};pointer-events:none;overflow:hidden;contain:strict`;
    document.body.appendChild(this.host);
    return this.host;
  }

  private next(): void {
    const job = this.queue.shift();
    if (!job) {
      this.busy = false;
      return;
    }
    this.busy = true;
    this.run(job).finally(() => {
      job.resolve();
      this.next();
    });
  }

  private run(job: Job): Promise<void> {
    const { o } = job;
    const host = this.ensureHost();
    const W = window.innerWidth;
    const H = window.innerHeight;
    const portrait = H > W * 1.05;
    const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    const low = getFxTier() === 'low';
    const q = (low ? 0.5 : 1) * (reduced ? 0.3 : 1);

    const dealerJob = o.characterId === 99 || o.kind === 'dealer';
    const id = dealerJob ? 99 : getCharacter(o.characterId).id;
    const def = getCharacter(id);
    const kind: CutInKind = dealerJob ? 'dealer' : o.kind;
    const tier = (kind === 'win' ? o.tier : 2) as 1 | 2 | 3 | 4;
    const band = (kind === 'win' && tier === 1) || kind === 'dealer';
    const base = kind === 'allin' ? 2.0 : kind === 'dealer' ? 1.4 : [0, 1.5, 2.2, 2.8, 3.4][tier];
    const T = (base * (reduced ? 0.75 : 1)) / job.speed;
    this.sideFlip = !this.sideFlip;
    const side: -1 | 0 | 1 = portrait ? 0 : this.sideFlip ? -1 : 1;
    const pal = (PALETTES[id] ?? PALETTES[0])[kind === 'allin' ? 'allin' : 'win'];

    /* ── DOM layers ── */
    host.innerHTML = '';
    const wrap = el('div', 'position:absolute;inset:0;will-change:transform', host);
    const panel = el('div', 'position:absolute;inset:0;overflow:hidden', wrap);
    const bg = el('div', 'position:absolute;inset:0;overflow:hidden', panel);
    const backCv = el('canvas', 'position:absolute;inset:0;width:100%;height:100%', panel) as HTMLCanvasElement;
    const stage = el('div', 'position:absolute;inset:0', panel);
    const frontCv = el('canvas', 'position:absolute;inset:0;width:100%;height:100%', panel) as HTMLCanvasElement;
    const overlay = el('div', 'position:absolute;inset:0;overflow:hidden', wrap);
    const fx = el('div', 'position:absolute;inset:0;pointer-events:none', host);
    const dpr = Math.min(window.devicePixelRatio || 1, low ? 1 : 1.5);
    for (const cv of [backCv, frontCv]) {
      cv.width = Math.round(W * dpr);
      cv.height = Math.round(H * dpr);
    }
    const back = backCv.getContext('2d')!;
    const front = frontCv.getContext('2d')!;
    back.scale(dpr, dpr);
    front.scale(dpr, dpr);

    // where the hero stands
    const charX = W * (side === 0 ? 0.5 : side < 0 ? 0.3 : 0.7);
    const charY = H * (band ? 0.5 : 0.44);
    this.buildBackground(bg, W, H, pal, charX, charY, band, id);

    const bandHalf = portrait ? 0.21 : 0.27;
    const bandPoly = (k: number) => {
      const half = bandHalf * k;
      const tilt = 0.06;
      return `polygon(0 ${(50 - half * 100 + tilt * 100).toFixed(2)}%, 100% ${(50 - half * 100 - tilt * 100).toFixed(2)}%, 100% ${(50 + half * 100 - tilt * 100).toFixed(2)}%, 0 ${(50 + half * 100 + tilt * 100).toFixed(2)}%)`;
    };
    const fullPoly = (k: number) => {
      const half = 0.75 * k;
      return `polygon(0 ${(50 - half * 100 + 18).toFixed(2)}%, 100% ${(50 - half * 100 - 18).toFixed(2)}%, 100% ${(50 + half * 100 - 18).toFixed(2)}%, 0 ${(50 + half * 100 + 18).toFixed(2)}%)`;
    };
    const setClip = (k: number) => {
      panel.style.clipPath = band ? bandPoly(k) : fullPoly(k);
    };
    setClip(0);
    this.panelFrame(overlay, W, H, band, bandHalf);

    /* ── the figure ── */
    const fig = this.figure(id);
    // full panels frame crown → hips; band panels crown → chest inside the strip
    const figH = band ? H * bandHalf * 2 * 1.55 : H * (portrait ? 0.86 : 1.02);
    const figW = (figH * 400) / 600;
    const figBox = el('div', `position:absolute;left:${charX - figW / 2}px;top:${band ? H * 0.5 - figH * 0.36 : H - figH * (portrait ? 1.05 : 0.98)}px;width:${figW}px;height:${figH}px;will-change:transform`, stage);
    // power silhouette: a second copy of the figure flooded with the aura colour, bigger, behind
    const aura = band || low ? null : this.figure(id + 1000);
    let auraBox: HTMLElement | null = null;
    if (aura) {
      const fid = `comic-flood-${Math.random().toString(36).slice(2, 8)}`;
      const defs = svg(1, 1);
      defs.style.cssText = 'position:absolute;width:0;height:0';
      defs.innerHTML = `<filter id="${fid}" x="-20%" y="-20%" width="140%" height="140%"><feFlood flood-color="${pal.aura}"/><feComposite in2="SourceAlpha" operator="in"/></filter>`;
      stage.appendChild(defs);
      auraBox = el('div', 'position:absolute;inset:0;will-change:transform;opacity:0', figBox);
      aura.el.style.cssText = `position:absolute;inset:0;width:100%;height:100%;overflow:visible;filter:url(#${fid})`;
      auraBox.appendChild(aura.el);
    }
    fig.el.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;overflow:visible';
    figBox.appendChild(fig.el);
    fig.setGlow(0);

    const poseKey = kind === 'allin' ? 'allin' : kind === 'dealer' ? (Math.random() < 0.5 ? 'wink' : 'point') : tier === 2 ? 'win2' : 'win';
    const to: Pose = poseFor(id, poseKey);
    const from = poseFor(id, 'idle');
    const svgToScreen = (p: [number, number]) => {
      const c = fig.toClient(p);
      return c ?? { x: charX, y: charY };
    };

    /* ── ability ── */
    const ctx: AbilityCtx = {
      W,
      H,
      back,
      front,
      tier,
      kind,
      q,
      dur: Math.max(0.6, T - 0.45),
      variant: pickVariant(`ability:${id}`, abilityVariants(id)),
      side,
      accent: def.accent,
      color: def.color,
      hand: (w, reach = 40) => svgToScreen(fig.handPoint(w, reach)),
      chest: () => svgToScreen([200, 330]),
      head: () => svgToScreen([200, 140]),
      shake: (s) => {
        if (reduced) return;
        const b = document.body;
        b.classList.remove('comic-shake-1', 'comic-shake-2');
        void b.offsetWidth;
        b.classList.add(s === 2 ? 'comic-shake-2' : 'comic-shake-1');
      },
      flash: (color, ms = 120) => {
        const f = el('div', `position:absolute;inset:0;background:${color};opacity:.85;transition:opacity ${ms}ms ease-out`, fx);
        requestAnimationFrame(() => {
          f.style.opacity = '0';
        });
        window.setTimeout(() => f.remove(), ms + 60);
      },
      invert: (frames) => {
        if (reduced) return;
        const f = el('div', 'position:absolute;inset:0', fx);
        let i = 0;
        const step = () => {
          const filt = i % 2 ? 'invert(1) hue-rotate(180deg) contrast(1.4)' : 'invert(1) sepia(1) saturate(6) hue-rotate(310deg) contrast(1.3)';
          f.style.backdropFilter = filt;
          (f.style as unknown as Record<string, string>).webkitBackdropFilter = filt;
          i++;
          if (i <= frames) window.setTimeout(step, 60);
          else f.remove();
        };
        step();
      },
      split: (angle) => {
        sfx.split(id);
        this.split(wrap, panel, W, H, angle);
      },
      sfx: (text, x, y, size, rot, color) => {
        const fs = size * Math.min(1, W / 900 + 0.35);
        const s = el(
          'div',
          `left:${Math.max(8, Math.min(W - fs * text.length * 0.55, x))}px;top:${Math.max(8, Math.min(H - fs * 1.2, y))}px;font-size:${fs}px;color:${color};--r:${rot}deg`,
          overlay,
        );
        s.className = 'comic-sfx';
        s.textContent = text;
      },
    };
    let ability: Ability | null = null;
    const abilityAt = 0.22;

    /* ── titles ── */
    const titleAt = band ? 0.18 : 0.32;
    const titles = this.buildTitles(overlay, o, kind, def.moves[tier - 1], def.allinLine, W, H, portrait, side, band, pal);

    /* ── animate ── */
    sfx.cutInStart(id, kind, tier);
    if (kind === 'allin') voice.play(id, 'allin', { delay: 260 / job.speed });
    else if (kind === 'win') {
      const cue = `win${tier}` as FighterCue;
      const tAt = (titleAt / job.speed) * 1000;
      if (tier === 1) voice.play(id, cue, { delay: tAt });
      else {
        const d0 = voice.play(id, cue, { variant: 0, delay: tAt });
        voice.play(id, cue, { from: 1, delay: tAt + (d0 > 0 ? d0 : 1.3) * 1000 + 220, interrupt: false });
      }
    }
    return new Promise<void>((resolve) => {
      let flashed = false;
      let raf = 0;
      let done = false;
      let last = performance.now();
      let lastRaf = last;
      const gate = frameGate(60);
      let titled = false;
      let tAcc = 0;
      let freezeSfx = false;
      let blinkUntil = -1;
      const finish = () => {
        if (done) return;
        done = true;
        cancelAnimationFrame(raf);
        this.abort = null;
        ability?.dispose();
        fig.setGlow(0);
        fig.setBlink(false);
        fig.setPose(from);
        fig.el.remove();
        if (aura) {
          aura.setPose(from);
          aura.el.remove();
        }
        host.innerHTML = '';
        document.body.classList.remove('comic-shake-1', 'comic-shake-2');
        resolve();
      };
      this.abort = finish;

      const frame = (now: number) => {
        raf = requestAnimationFrame(frame);
        reportFrame(now - lastRaf, now);
        lastRaf = now;
        if (!gate(now)) return;
        const ts = job.speed * this.timeScale;
        const dt = Math.min(0.05, ((now - last) / 1000) * ts);
        last = now;
        tAcc += dt;
        const t = tAcc;
        const T1 = T * job.speed;
        if (t >= T1) {
          finish();
          return;
        }

        // panel wipe in / out
        if (t < 0.2) setClip(easeOutCubic(clamp01(t / 0.16)));
        const out = clamp01((t - (T1 - 0.22)) / 0.22);
        wrap.style.transform = out > 0 ? `translateX(${(side <= 0 ? -1 : 1) * out * out * 115}%) skewX(${-out * 14}deg)` : '';

        // hero slams in from the side / below, overshoots, then a slow push-in
        const ce = easeOutBack(clamp01(t / 0.34));
        const enterX = (side === 0 ? 0 : -side) * (1 - ce) * W * 0.25;
        const enterY = (side === 0 ? 1 - ce : 0) * H * 0.2;
        const push = 1 + 0.06 * clamp01((t - 0.34) / (T1 - 0.34));
        const sc = (1.18 - 0.18 * easeOutCubic(clamp01(t / 0.34))) * push;
        const roll = (side === 0 ? 1 : -side) * (band ? 2 : 6 - 4 * ce);
        figBox.style.transform = `translate(${enterX.toFixed(1)}px,${enterY.toFixed(1)}px) scale(${sc.toFixed(3)}) rotate(${roll.toFixed(2)}deg)`;
        figBox.style.transformOrigin = '50% 90%';
        if (aura && auraBox) {
          const ak = easeOutCubic(clamp01((t - 0.16) / 0.3));
          auraBox.style.transform = `translate(${(-side * 18 * ak).toFixed(1)}px,${(-10 * ak).toFixed(1)}px) scale(${(1 + 0.12 * ak).toFixed(3)})`;
          auraBox.style.opacity = (0.9 * ak * (1 - out)).toFixed(2);
        }

        // snap into the pose with a little overshoot
        const pe = t < 0.06 ? 0 : easeOutBack(clamp01((t - 0.06) / 0.3));
        const pose = mixPose(from, to, pe);
        // dealer / 莉莎 wink on the beat
        if ((kind === 'dealer' || (id === 4 && kind === 'win')) && t > 0.55 && t < 0.95) pose.face = 'wink';
        fig.setPose(pose);
        aura?.setPose(pose);
        if (blinkUntil < 0 && t > T1 * 0.75 && pose.face !== 'shout') blinkUntil = t + 0.1;
        fig.setBlink(blinkUntil > 0 && t < blinkUntil);

        // eye flash
        const ef = clamp01(1 - Math.abs(t - 0.42) / 0.16);
        if (!flashed && t > 0.34) {
          flashed = true;
          sfx.eyeFlash();
        }
        fig.setGlow(ef);

        if (!ability && t >= abilityAt) ability = makeAbility(id, ctx);
        ability?.update(t - abilityAt, dt);

        if (!titled && t >= titleAt) {
          titled = true;
          titles.style.visibility = 'visible';
          sfx.title(tier);
          if (o.amount !== undefined && kind === 'win') window.setTimeout(() => sfx.amount(), 260 / job.speed);
        }
        if (!freezeSfx && kind === 'win' && tier >= 3 && t > T1 * 0.62) {
          freezeSfx = true;
          sfx.freeze(tier);
          ctx.sfx('KRAKA-BOOM!', charX + (side <= 0 ? 40 : -380), charY + H * 0.12, 64, 10, '#ffe14d');
          if (tier >= 4) ctx.sfx('KA-CHING!', charX + (side <= 0 ? -260 : 100), charY - H * 0.3, 54, -12, '#ffffff');
        }
      };
      raf = requestAnimationFrame(frame);
    });
  }

  private buildBackground(bg: HTMLElement, W: number, H: number, pal: Palette, cx: number, cy: number, band: boolean, id: number): void {
    bg.style.background = `radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% ${((cy / H) * 100).toFixed(0)}%, ${pal.base[0]} 0%, ${pal.base[1]} 78%)`;
    bg.appendChild(speedLines(W, H, cx, cy, pal.lines, band ? 0.7 : 1));
    // big Ben-Day dots, densest at the edges
    el(
      'div',
      `position:absolute;inset:0;background-image:radial-gradient(circle, ${pal.dots} 2.6px, transparent 3.2px);background-size:12px 12px;opacity:.55;` +
        `-webkit-mask-image:radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% 50%, transparent 28%, #000 80%);mask-image:radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% 50%, transparent 28%, #000 80%)`,
      bg,
    );
    // jagged comic burst behind the hero (slowly turning)
    const R = Math.min(W, H) * (band ? 0.42 : 0.62);
    const b = svg(R * 2, R * 2);
    b.style.cssText = `position:absolute;left:${cx}px;top:${cy}px;width:${R * 2}px;height:${R * 2}px;transform:translate(-50%,-50%);animation:comic-spin 14s linear infinite`;
    b.appendChild(path(burstD(R, R, R * 0.62, R * 0.98, 16, id + 5), { fill: INK }));
    b.appendChild(path(burstD(R, R, R * 0.56, R * 0.9, 16, id + 5), { fill: pal.burst }));
    bg.appendChild(b);
    // giant faded emblem
    el(
      'div',
      `position:absolute;left:${((cx / W) * 100).toFixed(0)}%;top:50%;transform:translate(-50%,-50%);font-family:var(--font-brush,serif);font-size:${Math.min(W, H) * 0.9}px;line-height:1;color:${pal.dots};opacity:.1`,
      bg,
    ).textContent = getCharacter(id).glyph;
  }

  /** Thick ink panel border with a white gutter, like a page panel. */
  private panelFrame(overlay: HTMLElement, W: number, H: number, band: boolean, bandHalf: number): void {
    const s = svg(W, H);
    const lw = Math.max(6, Math.min(W, H) * 0.014);
    if (band) {
      const y = (k: number, x: number) => H * (0.5 + k * bandHalf + 0.06 * (1 - (2 * x) / W) * 1);
      const edge = (k: number) => `M-20,${y(k, -20).toFixed(1)} L${W + 20},${y(k, W + 20).toFixed(1)}`;
      for (const k of [-1, 1]) {
        s.appendChild(path(edge(k), { stroke: '#fff', 'stroke-width': lw * 2.6, fill: 'none' }));
        s.appendChild(path(edge(k), { stroke: INK, 'stroke-width': lw, fill: 'none' }));
      }
      s.style.clipPath = 'inset(0 100% 0 0)';
      s.style.animation = 'comic-wipe .18s ease-out forwards';
    } else {
      const top = `M-20,${H * 0.04 + 0.18 * H} L${W + 20},${H * 0.04 - 0.18 * H}`;
      void top;
      s.appendChild(path(`M0,0 H${W} V${H} H0Z`, { stroke: INK, 'stroke-width': lw * 2, fill: 'none' }));
      s.appendChild(path(`M${lw * 1.6},${lw * 1.6} H${W - lw * 1.6} V${H - lw * 1.6} H${lw * 1.6}Z`, { stroke: '#fff', 'stroke-width': lw * 0.6, fill: 'none' }));
    }
    overlay.appendChild(s);
  }

  private buildTitles(
    overlay: HTMLElement,
    o: CutInOptions,
    kind: CutInKind,
    move: string,
    allinLine: string,
    W: number,
    H: number,
    portrait: boolean,
    side: -1 | 0 | 1,
    band: boolean,
    pal: Palette,
  ): HTMLElement {
    const areaW = portrait ? W * 0.92 : W * 0.46;
    const box = el(
      'div',
      `position:absolute;display:flex;flex-direction:column;gap:${Math.round(H * 0.012)}px;visibility:hidden;` +
        (portrait
          ? `left:4%;right:4%;bottom:${band ? 26 : 6}%;align-items:center;text-align:center;`
          : side < 0
            ? `left:51%;right:3%;top:${band ? 30 : 20}%;align-items:center;text-align:center;`
            : `left:3%;right:51%;top:${band ? 30 : 20}%;align-items:center;text-align:center;`),
      overlay,
    );
    // big lettering: yellow fill, black outline, hard offset shadow
    const letter = (text: string, size: number, family: 'comic' | 'brush' | 'num', color: string, delay: number, rot = -4) => {
      const wrap = el('div', `position:relative;--r:${rot}deg;animation:comic-slam .26s ${delay}s cubic-bezier(.2,1.4,.4,1) both`, box);
      const fam = family === 'comic' ? "var(--font-comic, 'Bangers', sans-serif)" : family === 'brush' ? 'var(--font-brush, serif)' : "var(--font-comic, 'Bangers', 'Anton', sans-serif)";
      const t = el(
        'div',
        `position:relative;font-family:${fam};font-size:${size}px;line-height:1.02;white-space:nowrap;letter-spacing:${family === 'brush' ? 0 : 0.04}em;color:${color};` +
          `paint-order:stroke fill;-webkit-text-stroke:${(size * 0.1).toFixed(1)}px ${INK};text-shadow:${(size * 0.06).toFixed(1)}px ${(size * 0.08).toFixed(1)}px 0 ${INK}`,
        wrap,
      );
      t.textContent = text;
    };
    // yellow narration caption box
    const caption = (text: string, size: number, delay: number, rot = -2) => {
      const c = el(
        'div',
        `--r:${rot}deg;animation:comic-slam .24s ${delay}s cubic-bezier(.2,1.4,.4,1) both;background:#ffe14d;color:${INK};border:${Math.max(3, size * 0.12)}px solid ${INK};` +
          `box-shadow:${(size * 0.18).toFixed(0)}px ${(size * 0.22).toFixed(0)}px 0 ${INK};padding:${(size * 0.18).toFixed(0)}px ${(size * 0.5).toFixed(0)}px;font-family:var(--font-cn, sans-serif);font-weight:900;font-size:${size}px;line-height:1.1;white-space:nowrap`,
        box,
      );
      c.textContent = text;
    };
    void pal;
    const maxBig = portrait ? H * (band ? 0.085 : 0.11) : Math.min(H * (band ? 0.14 : 0.18), 170);
    if (kind === 'dealer') {
      const cap = o.caption ?? '开牌！';
      letter(cap, fitFont(cap, areaW, maxBig * 1.1), 'brush', '#ffe14d', 0, -6);
      caption(getCharacter(99).name + ' · ' + getCharacter(99).title, Math.max(13, maxBig * 0.2), 0.12);
    } else if (kind === 'allin') {
      letter(allinLine, fitFont(allinLine, areaW, maxBig * 0.55), 'brush', '#ffffff', 0, -5);
      letter('ALL IN!!', fitFont('ALL IN!!', areaW, maxBig * 1.25), 'comic', '#ffe14d', 0.1, -7);
      caption(o.playerName, Math.max(14, maxBig * 0.22), 0.2);
    } else {
      letter(move, fitFont(move, areaW, maxBig), 'brush', '#ffe14d', 0, -5);
      if (o.caption) letter(o.caption, fitFont(o.caption, areaW, maxBig * 0.48), 'brush', '#ffffff', 0.12, -3);
      if (o.amount !== undefined) letter(`+${o.amount.toLocaleString('en-US')}`, fitFont(`+${o.amount}`, areaW * 0.8, maxBig * 0.7), 'num', '#7dff7a', 0.22, -4);
      caption(o.playerName, Math.max(13, maxBig * 0.2), 0.3);
    }
    return box;
  }

  /** Slice the panel along a diagonal and slide the halves apart. */
  private split(wrap: HTMLElement, panel: HTMLElement, W: number, H: number, angle: number): void {
    const rad = (angle * Math.PI) / 180;
    const cx = W / 2;
    const cy = H / 2;
    const dx = Math.cos(rad) * W;
    const dy = Math.sin(rad) * W;
    const a = { x: cx - dx, y: cy - dy };
    const b = { x: cx + dx, y: cy + dy };
    const polyA = `polygon(${a.x}px ${a.y}px, ${b.x}px ${b.y}px, ${b.x}px ${-H}px, ${a.x}px ${-H}px)`;
    const polyB = `polygon(${a.x}px ${a.y}px, ${b.x}px ${b.y}px, ${b.x}px ${2 * H}px, ${a.x}px ${2 * H}px)`;
    const nx = -Math.sin(rad);
    const ny = Math.cos(rad);
    // ink behind the halves so the gap between them reads as a gutter
    panel.parentElement?.insertBefore(el('div', `position:absolute;inset:0;background:${INK}`), panel.parentElement.firstChild);
    // the live panel becomes one half; a static copy becomes the other
    const copy = panel.cloneNode(true) as HTMLElement;
    for (const cv of copy.querySelectorAll('canvas')) cv.remove();
    panel.parentElement?.insertBefore(copy, panel);
    for (const [h, poly, sgn] of [
      [copy, polyA, -1],
      [panel, polyB, 1],
    ] as const) {
      h.style.clipPath = poly;
      h.style.transition = 'transform .4s cubic-bezier(.2,.9,.3,1)';
      requestAnimationFrame(() => {
        h.style.transform = `translate(${nx * sgn * 34 + Math.cos(rad) * sgn * -40}px, ${ny * sgn * 34 + Math.sin(rad) * sgn * -40}px)`;
      });
    }
    const s = svg(W, H);
    s.appendChild(path(`M${a.x} ${a.y}L${b.x} ${b.y}`, { stroke: '#fff', 'stroke-width': 8, filter: 'drop-shadow(0 0 10px #fff)' }));
    s.style.transition = 'opacity .5s';
    wrap.appendChild(s);
    requestAnimationFrame(() => {
      s.style.opacity = '0';
    });
  }
}

export const cutIn = new CutInDirector() as {
  play(o: CutInOptions): Promise<void>;
  clear(): void;
  isBusy(): boolean;
  prewarm(ids: number[]): void;
  release(): void;
};
