import * as THREE from 'three';
import { type Ability, type AbilityCtx, abilityVariants, makeAbility } from './abilities.js';
import { pickVariant } from '../variants.js';
import { getCharacter } from './characters.js';
import { addHeroLights } from './lights.js';
import { sfx } from '../../audio/sfxKit.js';
import { type FighterCue, voice } from '../../audio/voice.js';
import { type HeroModel, buildHero, poseHero, setEyes } from './models.js';
import type { BuildMode, Pose } from './rig.js';
import { disposeTree, glowSprite, glowTexture } from './toon.js';
import { type FxTier, frameGate, getFxTier, overlayDpr, reportFrame } from '../../utils/perf.js';
import { type GLView, createView } from '../glShared.js';

export type CutInKind = 'allin' | 'win' | 'dealer';
export type DealerMood = 'fortune' | 'wink' | 'win' | 'split' | 'consolation' | 'bust_consolation' | 'announce';

export interface CutInOptions {
  /** 0..7 fighters, 99 = the dealer on duty */
  characterId: number;
  kind: CutInKind;
  tier: 1 | 2 | 3 | 4;
  playerName: string;
  caption?: string;
  subtitle?: string;
  dealerMood?: DealerMood;
  amount?: number;
}

interface Job {
  o: CutInOptions;
  speed: number;
  resolve: () => void;
}

const Z_INDEX = 58;
const rand = (a: number, b: number) => a + Math.random() * (b - a);
const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const easeOutCubic = (x: number) => 1 - Math.pow(1 - x, 3);
const easeOutBack = (x: number) => 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);

/* ───────────────────────── palettes (Macau neon night) ───────────────────────── */

interface Palette {
  base: [string, string];
  neonA: string;
  neonB: string;
  lines: string;
  ink: string;
}

const PALETTES: Record<number, { win: Palette; allin: Palette }> = {
  0: {
    win: { base: ['#1a0306', '#6e0a12'], neonA: '#ffcf3a', neonB: '#ff2a3c', lines: 'rgba(255,207,58,.38)', ink: '#0a0102' },
    allin: { base: ['#ffe14d', '#ff7a1a'], neonA: '#c8102e', neonB: '#ffffff', lines: 'rgba(120,8,16,.55)', ink: '#1a0204' },
  },
  1: {
    win: { base: ['#05071a', '#1a2470'], neonA: '#e0162f', neonB: '#6a84ff', lines: 'rgba(106,132,255,.38)', ink: '#020308' },
    allin: { base: ['#e0162f', '#5a0614'], neonA: '#6a84ff', neonB: '#ffffff', lines: 'rgba(5,7,26,.55)', ink: '#05071a' },
  },
  2: {
    win: { base: ['#14010a', '#5a0618'], neonA: '#ff2a4c', neonB: '#ffcf3a', lines: 'rgba(255,42,76,.4)', ink: '#080104' },
    allin: { base: ['#ffcf3a', '#c8102e'], neonA: '#14010a', neonB: '#ffffff', lines: 'rgba(20,1,10,.5)', ink: '#14010a' },
  },
  3: {
    win: { base: ['#1a0104', '#8a0a16'], neonA: '#ffd34d', neonB: '#ff2a3c', lines: 'rgba(255,211,77,.4)', ink: '#0a0002' },
    allin: { base: ['#ff2a3c', '#ffcf3a'], neonA: '#1a0104', neonB: '#ffffff', lines: 'rgba(26,1,4,.5)', ink: '#1a0104' },
  },
  4: {
    win: { base: ['#12010a', '#6a0820'], neonA: '#ffd34d', neonB: '#ff4d6d', lines: 'rgba(255,77,109,.36)', ink: '#060104' },
    allin: { base: ['#fff1b0', '#e8243f'], neonA: '#12010a', neonB: '#ffffff', lines: 'rgba(18,1,10,.5)', ink: '#12010a' },
  },
  5: {
    win: { base: ['#070b1c', '#1e3570'], neonA: '#ff4d7d', neonB: '#8fb4ff', lines: 'rgba(255,77,125,.36)', ink: '#040712' },
    allin: { base: ['#ff4d7d', '#243c7a'], neonA: '#ffe5ee', neonB: '#ffffff', lines: 'rgba(9,14,34,.52)', ink: '#090e22' },
  },
  6: {
    win: { base: ['#1e0412', '#7e1428'], neonA: '#ff3b8d', neonB: '#ff9e3d', lines: 'rgba(255,59,141,.4)', ink: '#12020a' },
    allin: { base: ['#ff3b8d', '#7e1428'], neonA: '#ffe29a', neonB: '#ffffff', lines: 'rgba(32,6,20,.5)', ink: '#200614' },
  },
  7: {
    win: { base: ['#070d14', '#162838'], neonA: '#5fa8c4', neonB: '#dce7f2', lines: 'rgba(95,168,196,.34)', ink: '#04080e' },
    allin: { base: ['#1d3548', '#5fa8c4'], neonA: '#dce7f2', neonB: '#ffffff', lines: 'rgba(11,16,24,.52)', ink: '#0b1018' },
  },
  99: {
    win: { base: ['#140106', '#5a0a18'], neonA: '#ffcf3a', neonB: '#ff4d6d', lines: 'rgba(255,207,58,.35)', ink: '#080102' },
    allin: { base: ['#140106', '#5a0a18'], neonA: '#ffcf3a', neonB: '#ff4d6d', lines: 'rgba(255,207,58,.35)', ink: '#080102' },
  },
};

const DEALER_MOOD_PALETTES: Record<DealerMood, Palette> = {
  fortune: { base: ['#240506', '#8c1d08'], neonA: '#ffe14d', neonB: '#fff2b0', lines: 'rgba(255,225,77,.42)', ink: '#0c0102' },
  wink: { base: ['#1e0410', '#6e1238'], neonA: '#ffd966', neonB: '#ff7aa8', lines: 'rgba(255,122,168,.38)', ink: '#090106' },
  win: { base: ['#180408', '#640e1e'], neonA: '#ffcf3a', neonB: '#ff4d6d', lines: 'rgba(255,207,58,.36)', ink: '#080102' },
  split: { base: ['#061a18', '#124a44'], neonA: '#3df5d8', neonB: '#ffcf3a', lines: 'rgba(61,245,216,.36)', ink: '#020c0a' },
  consolation: { base: ['#0a0a1c', '#24183a'], neonA: '#8fb4ff', neonB: '#f5bc78', lines: 'rgba(143,180,255,.28)', ink: '#04040c' },
  bust_consolation: { base: ['#070816', '#220e28'], neonA: '#7aa4ff', neonB: '#ff6b8a', lines: 'rgba(122,164,255,.26)', ink: '#03030a' },
  announce: { base: ['#14040a', '#4a0c1c'], neonA: '#ffcf3a', neonB: '#ff6b8a', lines: 'rgba(255,207,58,.32)', ink: '#080102' },
};

/* ───────────────────────── one-time CSS ───────────────────────── */

function injectStyle(): void {
  if (document.getElementById('heroes-style')) return;
  const st = document.createElement('style');
  st.id = 'heroes-style';
  st.textContent = `
@keyframes heroes-draw { to { stroke-dashoffset: 0; } }
@keyframes heroes-wipe { to { clip-path: inset(0 0 0 0); } }
@keyframes heroes-pop { from { transform: scale(2.2); opacity: 0; } to { transform: scale(1); opacity: 1; } }
@keyframes heroes-jit { 0%,100% { transform: translate(0,0) rotate(var(--r)); } 33% { transform: translate(2px,-1px) rotate(var(--r)); } 66% { transform: translate(-1px,2px) rotate(var(--r)); } }
@keyframes heroes-slam { 0% { transform: scale(2.6) rotate(var(--r)); opacity: 0; } 60% { transform: scale(.94) rotate(var(--r)); opacity: 1; } 100% { transform: scale(1) rotate(var(--r)); opacity: 1; } }
@keyframes heroes-neon { from { transform: translateX(-30%) rotate(var(--r)); } to { transform: translateX(30%) rotate(var(--r)); } }
@keyframes heroes-haze { from { transform: translate(-4%, 2%) scale(1); } to { transform: translate(4%, -2%) scale(1.1); } }
@keyframes heroes-shake1 { 0%,100% { transform: translate(0,0); } 25% { transform: translate(-4px,3px); } 50% { transform: translate(4px,-3px); } 75% { transform: translate(-2px,-2px); } }
@keyframes heroes-shake2 { 0%,100% { transform: translate(0,0) rotate(0); } 15% { transform: translate(-12px,8px) rotate(-.6deg); } 35% { transform: translate(10px,-9px) rotate(.5deg); } 55% { transform: translate(-7px,-5px); } 75% { transform: translate(5px,4px); } }
body.heroes-shake-1 { animation: heroes-shake1 .22s linear; }
body.heroes-shake-2 { animation: heroes-shake2 .45s cubic-bezier(.3,.7,.4,1); }
.heroes-sfx { position:absolute; white-space:nowrap; font-family: var(--font-display, 'Dela Gothic One', sans-serif); line-height:1; paint-order: stroke fill; -webkit-text-stroke: .14em #000; text-shadow: .06em .08em 0 #000; animation: heroes-slam .22s ease-out both, heroes-jit .16s steps(2) .22s infinite; }
.heroes-brush { font-family: var(--font-brush, 'Ma Shan Zheng', serif); line-height: 1.05; white-space: nowrap; }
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
  const n = Math.round(90 * density);
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 + rand(-0.03, 0.03);
    const sp = rand(0.004, 0.016);
    const r0 = Math.min(W, H) * rand(0.32, 0.6);
    d += `M${(cx + Math.cos(a) * r0).toFixed(1)} ${(cy + Math.sin(a) * r0).toFixed(1)}L${(cx + Math.cos(a - sp) * R).toFixed(1)} ${(cy + Math.sin(a - sp) * R).toFixed(1)}L${(cx + Math.cos(a + sp) * R).toFixed(1)} ${(cy + Math.sin(a + sp) * R).toFixed(1)}Z`;
  }
  s.appendChild(path(d, { fill: color }));
  return s;
}

/** Rough ink-brush strokes along a line from (x0,y0) to (x1,y1). */
function brushLine(x0: number, y0: number, x1: number, y1: number, thick: number, color: string): SVGPathElement {
  const steps = 36;
  const nx = -(y1 - y0);
  const ny = x1 - x0;
  const nl = Math.hypot(nx, ny) || 1;
  const top: string[] = [];
  const bot: string[] = [];
  for (let i = 0; i <= steps; i++) {
    const k = i / steps;
    const x = x0 + (x1 - x0) * k;
    const y = y0 + (y1 - y0) * k;
    const w = thick * (0.55 + 0.45 * Math.sin(Math.PI * k)) * rand(0.8, 1.15);
    top.push(`${(x + (nx / nl) * w).toFixed(1)},${(y + (ny / nl) * w).toFixed(1)}`);
    bot.unshift(`${(x - (nx / nl) * w * rand(0.3, 1)).toFixed(1)},${(y - (ny / nl) * w * rand(0.3, 1)).toFixed(1)}`);
  }
  return path(`M${[...top, ...bot].join('L')}Z`, { fill: color });
}

function fitFont(text: string, width: number, max: number): number {
  let em = 0;
  for (const ch of text) em += /[　-鿿＀-￯]/.test(ch) ? 1.0 : ch === '·' ? 0.9 : ch === '!' || ch === ' ' ? 0.4 : 0.62;
  return Math.max(18, Math.min(max, (width * 0.9) / Math.max(1, em + 0.3)));
}

/* ───────────────────────── director ───────────────────────── */

class CutInDirector {
  private host: HTMLDivElement | null = null;
  /** view onto the overlay GL context (shared with fx3d where supported) */
  private view: GLView | null = null;
  private scene: THREE.Scene | null = null;
  private camera: THREE.PerspectiveCamera | null = null;
  private lights: ReturnType<typeof addHeroLights> | null = null;
  private queue: Job[] = [];
  private busy = false;
  /** built hero rigs kept between cut-ins (key `${id}:${mode}`), GPU buffers stay uploaded */
  private pool = new Map<string, HeroModel>();
  private warmToken = 0;
  private pinned = new WeakSet<object>();
  /** tier the live renderer was built for (antialias is fixed at creation) */
  private builtFor: FxTier | null = null;
  private sideFlip = false;
  private failed = false;
  private abort: (() => void) | null = null;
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

  /**
   * Get the cut-in layer ready before it is needed: create the GL context,
   * build the rigs for these characters and compile/upload everything in
   * idle slices, so the first ALL IN / win doesn't hitch on shader compiles.
   */
  prewarm(ids: number[]): void {
    const token = ++this.warmToken;
    const todo = [...new Set(ids)].flatMap((id) => [`${id}:toon`, `${id}:spirit`]).filter((k) => !this.pool.has(k));
    const idle = (fn: () => void) =>
      typeof requestIdleCallback === 'function' ? requestIdleCallback(fn, { timeout: 2000 }) : window.setTimeout(fn, 200);
    const step = () => {
      if (token !== this.warmToken) return;
      if (this.busy) {
        window.setTimeout(() => idle(step), 1500);
        return;
      }
      if (!this.ensure()) return;
      const key = todo.shift();
      if (key) {
        const [id, mode] = key.split(':');
        if (!this.pool.has(key)) this.pool.set(key, buildHero(Number(id), mode as BuildMode));
        idle(step);
        return;
      }
      void this.warmGpu(token);
    };
    idle(step);
  }

  /** Compile every program and upload every buffer for the pooled rigs once. */
  private async warmGpu(token: number): Promise<void> {
    const view = this.view;
    const scene = this.scene;
    const cam = this.camera;
    if (!view || !scene || !cam || this.busy) return;
    const extras: THREE.Object3D[] = [glowSprite('#ffcf3a', 1, 0.01), this.godRays('#ffcf3a')];
    const models = [...this.pool.values()];
    for (const m of models) scene.add(m.root);
    for (const e of extras) scene.add(e);
    cam.position.set(0, 1, 6);
    cam.lookAt(0, 1, 0);
    cam.updateProjectionMatrix();
    try {
      await view.renderer.compileAsync(scene, cam);
      if (token === this.warmToken && !this.busy && this.view === view) {
        // one unpresented draw uploads geometry and textures
        // shared context: keep its current buffer size (a resize reallocates it); own context: 1×1 is enough
        if (view.shared) view.setSize(window.innerWidth, window.innerHeight, overlayDpr());
        else view.setSize(1, 1, 1);
        view.renderHidden(scene, cam);
        this.pinPrograms();
      }
    } catch {
      // warming is best-effort
    }
    for (const m of models) if (m.root.parent === scene) scene.remove(m.root);
    for (const e of extras) {
      scene.remove(e);
      const mesh = e as THREE.Mesh;
      mesh.geometry?.dispose();
      (mesh.material as THREE.Material).dispose();
    }
  }

  /**
   * three.js deletes a shader program as soon as no live material uses it, and
   * every cut-in disposes its ability / ray / smoke materials, so each cut-in
   * used to recompile the same programs. Pin them for the context's lifetime.
   */
  private pinPrograms(): void {
    const list = (this.view?.renderer.info.programs ?? []) as Array<{ usedTimes: number }>;
    for (const p of list) {
      if (this.pinned.has(p)) continue;
      this.pinned.add(p);
      p.usedTimes++;
    }
  }

  /** Free the GL context and pooled rigs (leaving the table). */
  release(): void {
    this.warmToken++;
    this.clear();
    if (!this.busy) this.teardown();
  }

  private acquire(id: number, mode: BuildMode): HeroModel {
    const key = `${id}:${mode}`;
    const m = this.pool.get(key);
    if (m) {
      this.pool.delete(key);
      return m;
    }
    return buildHero(id, mode);
  }

  /** Return a rig to the pool in its neutral state (or dispose it if one is already pooled). */
  private stash(m: HeroModel, mode: BuildMode): void {
    m.root.parent?.remove(m.root);
    const key = `${m.id}:${mode}`;
    if (this.pool.has(key) || !this.view) {
      disposeTree(m.root);
      return;
    }
    m.root.visible = true;
    m.root.position.set(0, 0, 0);
    m.root.rotation.set(0, 0, 0);
    m.root.scale.setScalar(1);
    setEyes(m, 0);
    for (const g of m.eyeGlows) g.scale.setScalar(0.02);
    this.pool.set(key, m);
  }

  private ensure(): boolean {
    if (this.failed) return false;
    if (this.view && this.host && this.builtFor === getFxTier() && !this.view.isContextLost()) return true;
    if (this.view) this.teardown();
    injectStyle();
    this.builtFor = getFxTier();
    this.view = createView(this.builtFor === 'high');
    if (!this.view) {
      this.failed = true;
      return false;
    }
    this.host = document.createElement('div');
    this.host.style.cssText = `position:fixed;inset:0;z-index:${Z_INDEX};pointer-events:none;overflow:hidden;contain:strict`;
    document.body.appendChild(this.host);
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(30, 1, 0.05, 60);
    this.lights = addHeroLights(this.scene, '#ff2a3c');
    return true;
  }

  private teardown(): void {
    for (const m of this.pool.values()) disposeTree(m.root);
    this.pool.clear();
    this.builtFor = null;
    this.view?.dispose();
    this.host?.remove();
    this.scene?.clear();
    this.view = null;
    this.host = null;
    this.scene = null;
    this.camera = null;
    this.lights = null;
  }

  private next(): void {
    const job = this.queue.shift();
    if (!job) {
      // the context stays alive between cut-ins: recreating it meant recompiling
      // every shader and re-uploading every rig at the moment the cut-in starts
      this.busy = false;
      return;
    }
    if (!this.ensure()) {
      job.resolve();
      this.next();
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
    const view = this.view!;
    const scene = this.scene!;
    const cam = this.camera!;
    const host = this.host!;
    const W = window.innerWidth;
    const H = window.innerHeight;
    const portrait = H > W * 1.05;
    const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    const q = (this.builtFor === 'low' ? 0.5 : 1) * (reduced ? 0.3 : 1);
    view.setSize(W, H, overlayDpr());

    const dealer = o.characterId === 99 || o.kind === 'dealer';
    const id = dealer ? 99 : getCharacter(o.characterId).id;
    const def = getCharacter(id);
    const kind: CutInKind = dealer ? 'dealer' : o.kind;
    const dealerMood: DealerMood = o.dealerMood ?? 'announce';
    const dealerGrand = kind === 'dealer' && dealerMood === 'fortune';
    const dealerSoft = kind === 'dealer' && (dealerMood === 'consolation' || dealerMood === 'bust_consolation');
    const tier = (kind === 'win' ? o.tier : dealerGrand ? 4 : 2) as 1 | 2 | 3 | 4;
    const band = (kind === 'win' && tier === 1) || (kind === 'dealer' && !dealerGrand);
    const base = kind === 'allin' ? 2.0 : kind === 'dealer' ? (dealerGrand ? 2.1 : 1.6) : [0, 1.5, 2.2, 2.8, 3.4][tier];
    const T = (base * (reduced ? 0.75 : 1)) / job.speed;
    this.sideFlip = !this.sideFlip;
    const side: -1 | 0 | 1 = portrait ? 0 : this.sideFlip ? -1 : 1;
    const pal = kind === 'dealer' ? DEALER_MOOD_PALETTES[dealerMood] : (PALETTES[id] ?? PALETTES[0])[kind === 'allin' ? 'allin' : 'win'];
    this.lights?.rim.color.set(kind === 'allin' || kind === 'dealer' ? pal.neonA : def.color);

    /* ── DOM layers ── */
    host.innerHTML = '';
    const wrap = el('div', 'position:absolute;inset:0;will-change:transform', host);
    const bg = el('div', 'position:absolute;inset:0;overflow:hidden', wrap);
    const gl = el('div', 'position:absolute;inset:0', wrap);
    gl.appendChild(view.canvas);
    const overlay = el('div', 'position:absolute;inset:0;overflow:hidden', wrap);
    const fx = el('div', 'position:absolute;inset:0;pointer-events:none', host);

    // character screen x (for speed-line focus & text placement)
    const charX = W * (side === 0 ? 0.5 : side < 0 ? 0.3 : 0.7);
    const charY = H * (band ? 0.48 : 0.42);
    this.buildBackground(bg, W, H, pal, charX, charY, band, id);
    const bandPoly = (k: number) => {
      const half = (portrait ? 0.2 : 0.26) * k;
      const tilt = 0.06;
      return `polygon(0 ${(50 - half * 100 + tilt * 100).toFixed(2)}%, 100% ${(50 - half * 100 - tilt * 100).toFixed(2)}%, 100% ${(50 + half * 100 - tilt * 100).toFixed(2)}%, 0 ${(50 + half * 100 + tilt * 100).toFixed(2)}%)`;
    };
    const fullPoly = (k: number) => {
      const half = 0.75 * k;
      return `polygon(0 ${(50 - half * 100 + 18).toFixed(2)}%, 100% ${(50 - half * 100 - 18).toFixed(2)}%, 100% ${(50 + half * 100 - 18).toFixed(2)}%, 0 ${(50 + half * 100 + 18).toFixed(2)}%)`;
    };
    const setClip = (k: number) => {
      const p = band ? bandPoly(k) : fullPoly(k);
      bg.style.clipPath = p;
      gl.style.clipPath = p;
    };
    setClip(0);
    if (band) this.bandBrush(overlay, W, H, portrait, pal.ink);
    else this.frameBrush(overlay, W, H, pal.ink);

    /* ── 3D ── */
    const hero = this.acquire(id, 'toon');
    const spirit = band ? null : this.acquire(id, 'spirit');
    const scaleTo = 2.0 / hero.height;
    hero.root.scale.setScalar(scaleTo);
    scene.add(hero.root);
    if (spirit) {
      spirit.root.scale.setScalar(scaleTo * 1.32);
      spirit.root.position.set(side === 0 ? 0 : -side * 0.5, -0.25, -0.9);
      scene.add(spirit.root);
    }
    const streak = glowSprite(def.accent, 1, 0);
    streak.scale.set(1.2, 0.06, 1);
    scene.add(streak);
    let rays: THREE.Mesh | null = null;
    if ((kind === 'win' && tier >= 4) || dealerGrand) {
      rays = this.godRays('#ffcf3a');
      rays.position.set(0, 1.2, -1.6);
      scene.add(rays);
    }
    const smoke = hero.smoke ? new SmokePuffs(scene, Math.round(28 * q) + 4) : null;

    const fov = portrait ? 36 : 30;
    cam.fov = fov;
    cam.aspect = W / H;
    const half = Math.tan(((fov / 2) * Math.PI) / 180);
    // band panels only show the middle ~45-52% of the screen: frame waist→crown inside it
    // full panels frame thighs → crown so the face reads; band panels waist → crown
    const visH = band ? (portrait ? 1.0 / 0.4 : 1.05 / 0.52) : (portrait ? 1.75 : 1.5) / (portrait ? 0.84 : 0.9);
    const dist = visH / (2 * half);
    const targetY = band ? 1.58 : portrait ? 1.22 : 1.32;
    if (side !== 0) cam.setViewOffset(W, H, -side * 0.2 * W, 0, W, H);
    else cam.clearViewOffset();
    cam.updateProjectionMatrix();

    const poseKey =
      kind === 'allin'
        ? 'allin'
        : kind === 'dealer'
          ? dealerMood === 'wink'
            ? 'wink'
            : dealerMood === 'fortune' || dealerMood === 'win' || dealerMood === 'split'
              ? 'celebrate'
              : dealerSoft
                ? 'idle'
                : 'point'
          : tier === 2
            ? 'win2'
            : 'win';
    const to: Pose = (hero.poses as unknown as Record<string, Pose>)[poseKey] ?? hero.poses.win;
    const from = hero.poses.idle;

    /* ── ability ── */
    const ctx: AbilityCtx = {
      scene,
      camera: cam,
      hero,
      tier,
      kind,
      q,
      dur: Math.max(0.6, T - 0.45),
      variant: pickVariant(`ability:${id}`, abilityVariants(id)),
      overlay,
      side,
      shake: (s) => {
        if (reduced) return;
        const b = document.body;
        b.classList.remove('heroes-shake-1', 'heroes-shake-2');
        void b.offsetWidth;
        b.classList.add(s === 2 ? 'heroes-shake-2' : 'heroes-shake-1');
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
        return this.split(wrap, bg, view, scene, cam, hero, spirit, W, H, angle);
      },
      project: (v) => {
        const p = v.clone().project(cam);
        return { x: (p.x + 1) * 0.5 * W, y: (1 - p.y) * 0.5 * H };
      },
      sfx: (text, x, y, size, rot, color) => {
        const s = el(
          'div',
          `left:${Math.max(8, Math.min(W - size * text.length * 0.9, x))}px;top:${Math.max(8, y)}px;font-size:${size * Math.min(1, W / 900 + 0.35)}px;color:${color};--r:${rot}deg`,
          overlay,
        );
        s.className = 'heroes-sfx';
        s.textContent = text;
      },
    };
    let ability: Ability | null = null;
    const abilityAt = 0.22;

    /* ── titles ── */
    const titleAt = band ? 0.18 : 0.32;
    const titles = this.buildTitles(overlay, o, kind, def.moves[tier - 1], def.allinLine, W, H, portrait, side, band, pal);

    /* ── animate ── */
    if (!dealerSoft) sfx.cutInStart(id, kind, tier);
    // character voice: battle cry on ALL IN; move-name shout on the title, then a gloat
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
      const t0 = performance.now();
      let last = t0;
      let lastRaf = t0;
      const gate = frameGate(60);
      let titled = false;
      let tAcc = 0;
      let freezeSfx = false;
      const finish = () => {
        if (done) return;
        done = true;
        cancelAnimationFrame(raf);
        this.abort = null;
        this.pinPrograms();
        ability?.dispose();
        smoke?.dispose();
        this.stash(hero, 'toon');
        if (spirit) this.stash(spirit, 'spirit');
        scene.remove(streak);
        streak.material.dispose();
        if (rays) {
          scene.remove(rays);
          rays.geometry.dispose();
          (rays.material as THREE.Material).dispose();
        }
        view.clear();
        host.innerHTML = '';
        document.body.classList.remove('heroes-shake-1', 'heroes-shake-2');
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
        setClip(easeOutCubic(clamp01(t / 0.16)));
        const out = clamp01((t - (T1 - 0.22)) / 0.22);
        wrap.style.transform = out > 0 ? `translateX(${(side <= 0 ? -1 : 1) * out * out * 115}%) skewX(${-out * 14}deg)` : '';

        // camera dolly: far → close with overshoot, then slow push-in
        const ce = easeOutCubic(clamp01(t / 0.36));
        const d = dist * (1.9 - 0.9 * ce) * (1 - 0.07 * clamp01((t - 0.36) / (T1 - 0.36)));
        const low = band ? 0.12 : 0.3;
        cam.position.set(0, targetY - low * (1 - 0.3 * ce), d);
        cam.lookAt(0, targetY + (band ? 0 : 0.06), 0);
        const roll = (side === 0 ? 1 : -side) * (band ? 4 : 14 - 9 * ce) * (Math.PI / 180);
        cam.rotateZ(roll);

        // hero whips round to face the camera and snaps into the pose
        const pe = t < 0.06 ? 0 : easeOutBack(clamp01((t - 0.06) / 0.34));
        hero.root.rotation.y = (side === 0 ? 1 : side) * (1 - easeOutBack(clamp01(t / 0.42))) * 1.25;
        const whip = 2.2 * (1 - clamp01(t / 0.9)) + 0.3;
        poseHero(hero, from, to, pe, t, whip);
        if (spirit) {
          const se = t < 0.18 ? 0 : easeOutBack(clamp01((t - 0.18) / 0.4));
          spirit.root.rotation.y = hero.root.rotation.y * 0.8;
          poseHero(spirit, from, to, se, t - 0.12, whip);
          if (spirit.spiritMat) {
            spirit.spiritMat.uniforms.uOpacity.value = 0.85 * clamp01((t - 0.2) / 0.3) * (1 - out);
            spirit.spiritMat.uniforms.uTime.value = t;
          }
        }
        // dealer wink (莉莎 winks when celebrating wins or playing as fighter 4)
        if ((kind === 'dealer' && (dealerMood === 'wink' || dealerMood === 'win' || dealerMood === 'fortune')) || (id === 4 && kind === 'win')) {
          setEyes(hero, clamp01(1 - Math.abs(t - 0.75) / 0.25), 'right');
        }

        // eye flash + lens streak (suppressed on gentle dealer consolation cut-ins)
        if (!dealerSoft) {
          const ef = clamp01(1 - Math.abs(t - 0.42) / 0.16);
          if (!flashed && t > 0.34) {
            flashed = true;
            sfx.eyeFlash();
          }
          for (const g of hero.eyeGlows) g.scale.setScalar(0.02 + ef * 0.24);
          hero.joints.head.updateWorldMatrix(true, false);
          hero.joints.head.getWorldPosition(streak.position);
          streak.position.y += 0.2 * scaleTo;
          streak.position.z += 0.2;
          streak.material.opacity = ef * 0.9;
          streak.scale.set(0.4 + ef * 2.2, 0.05, 1);
        } else {
          for (const g of hero.eyeGlows) g.scale.setScalar(0.02);
          streak.material.opacity = 0;
        }

        if (rays) {
          rays.rotation.z = t * 0.4;
          ((rays.material as THREE.ShaderMaterial).uniforms.uO as THREE.IUniform<number>).value = clamp01((t - 0.3) / 0.4) * (1 - out);
        }

        if (smoke && hero.smoke) smoke.update(t, dt, hero.smoke);

        if (!ability && t >= abilityAt && !dealerSoft) ability = makeAbility(id, ctx);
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
          const p = ctx.project(new THREE.Vector3(0, 1.0, 0));
          const col = pal.neonA === '#14010a' || pal.neonA === '#1a0104' || pal.neonA === '#12010a' ? '#ffe14d' : pal.neonA;
          ctx.sfx('ゴゴゴゴ', p.x + (side <= 0 ? 60 : -260), p.y + 40, 54, 10, col);
          if (tier >= 4) ctx.sfx('ゴゴゴ', p.x + (side <= 0 ? -200 : 120), p.y - 220, 46, -12, col);
        }

        // dynamic resolution: the view only reallocates when the ratio steps
        view.setSize(W, H, overlayDpr());
        view.render(scene, cam);
      };
      raf = requestAnimationFrame(frame);
    });
  }

  private buildBackground(bg: HTMLElement, W: number, H: number, pal: Palette, cx: number, cy: number, band: boolean, id: number): void {
    bg.style.background = `radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% ${((cy / H) * 100).toFixed(0)}%, ${pal.base[1]} 0%, ${pal.base[0]} 72%)`;
    // smoky haze
    for (let i = 0; i < 4; i++) {
      el(
        'div',
        `position:absolute;left:${rand(-20, 70)}%;top:${rand(-10, 70)}%;width:${rand(40, 70)}%;height:${rand(30, 60)}%;border-radius:50%;` +
          `background:radial-gradient(closest-side, rgba(255,255,255,${rand(0.05, 0.1).toFixed(2)}), transparent);filter:blur(18px);animation:heroes-haze ${rand(2, 4).toFixed(1)}s ease-in-out infinite alternate`,
        bg,
      );
    }
    // neon streaks
    const n = band ? 3 : 5;
    for (let i = 0; i < n; i++) {
      const c = i % 2 ? pal.neonB : pal.neonA;
      const r = rand(-30, -18);
      el(
        'div',
        `position:absolute;left:-30%;width:160%;top:${(10 + i * (80 / n) + rand(-5, 5)).toFixed(1)}%;height:${rand(3, 7).toFixed(1)}px;` +
          `background:linear-gradient(90deg, transparent, ${c} 30%, #fff 50%, ${c} 70%, transparent);box-shadow:0 0 18px 4px ${c}, 0 0 46px 10px ${c}55;` +
          `opacity:${rand(0.55, 0.9).toFixed(2)};--r:${r}deg;animation:heroes-neon ${rand(0.5, 1).toFixed(2)}s linear infinite alternate`,
        bg,
      );
    }
    bg.appendChild(speedLines(W, H, cx, cy, pal.lines, band ? 0.7 : 1));
    // halftone
    el(
      'div',
      `position:absolute;inset:0;background-image:radial-gradient(circle, ${pal.ink}88 1.4px, transparent 1.9px);background-size:9px 9px;` +
        `-webkit-mask-image:radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% 50%, transparent 30%, #000 85%);mask-image:radial-gradient(ellipse at ${((cx / W) * 100).toFixed(0)}% 50%, transparent 30%, #000 85%)`,
      bg,
    );
    // giant faded emblem
    el(
      'div',
      `position:absolute;left:${((cx / W) * 100).toFixed(0)}%;top:50%;transform:translate(-50%,-50%);font-family:var(--font-brush,serif);font-size:${Math.min(W, H) * 0.9}px;line-height:1;color:${pal.neonA};opacity:.12`,
      bg,
    ).textContent = getCharacter(id).glyph;
  }

  private frameBrush(overlay: HTMLElement, W: number, H: number, ink: string): void {
    const s = svg(W, H);
    const t = Math.min(W, H) * 0.035;
    // edges follow the tilted panel (+/-18% at the sides)
    const yTopL = H * -0.07;
    const yTopR = H * -0.43;
    void yTopL;
    void yTopR;
    s.appendChild(brushLine(-20, H * 0.04, W + 20, -H * 0.02, t, ink));
    s.appendChild(brushLine(-20, H * 1.02, W + 20, H * 0.96, t, ink));
    s.appendChild(brushLine(t * 0.4, -20, -t * 0.2, H + 20, t * 0.7, ink));
    s.appendChild(brushLine(W - t * 0.4, -20, W + t * 0.2, H + 20, t * 0.7, ink));
    for (let i = 0; i < 18; i++) {
      const c = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
      const edge = Math.random() < 0.5;
      c.setAttribute('cx', String(rand(0, W)));
      c.setAttribute('cy', String(edge ? rand(0, H * 0.08) : rand(H * 0.92, H)));
      c.setAttribute('r', String(rand(1.5, 6)));
      c.setAttribute('fill', ink);
      s.appendChild(c);
    }
    overlay.appendChild(s);
  }

  private bandBrush(overlay: HTMLElement, W: number, H: number, portrait: boolean, ink: string): void {
    const s = svg(W, H);
    const half = portrait ? 0.2 : 0.26;
    const t = Math.min(W, H) * 0.03;
    s.appendChild(brushLine(-20, H * (0.5 - half + 0.06), W + 20, H * (0.5 - half - 0.06), t, ink));
    s.appendChild(brushLine(-20, H * (0.5 + half + 0.06), W + 20, H * (0.5 + half - 0.06), t, ink));
    s.style.clipPath = 'inset(0 100% 0 0)';
    s.style.animation = 'heroes-wipe .18s ease-out forwards';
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
      `position:absolute;display:flex;flex-direction:column;gap:${Math.round(H * 0.01)}px;visibility:hidden;` +
        (portrait
          ? `left:4%;right:4%;bottom:${band ? 26 : 6}%;align-items:center;text-align:center;`
          : side < 0
            ? `left:51%;right:3%;top:${band ? 30 : 22}%;align-items:center;text-align:center;`
            : `left:3%;right:51%;top:${band ? 30 : 22}%;align-items:center;text-align:center;`),
      overlay,
    );
    if (portrait && !band) {
      el('div', 'position:absolute;left:0;right:0;bottom:0;height:46%;background:linear-gradient(transparent, rgba(0,0,0,.72))', overlay).style.zIndex = '0';
      box.style.zIndex = '1';
    }
    const gold = 'linear-gradient(180deg,#fff6cf 0%,#ffd75a 40%,#d8921a 64%,#ffe9a0 100%)';
    const line = (text: string, size: number, cls: 'brush' | 'disp' | 'num', color: 'gold' | string, delay: number, rot = -4) => {
      const wrap = el('div', `position:relative;--r:${rot}deg;animation:heroes-slam .26s ${delay}s cubic-bezier(.2,1.4,.4,1) both`, box);
      const family = cls === 'brush' ? 'var(--font-brush, serif)' : cls === 'disp' ? 'var(--font-display, sans-serif)' : 'var(--font-num, Anton, sans-serif)';
      const back = el(
        'div',
        `position:absolute;inset:0;font-family:${family};font-size:${size}px;line-height:1.08;white-space:nowrap;color:#000;-webkit-text-stroke:${(size * 0.13).toFixed(1)}px #000;transform:translate(${(size * 0.05).toFixed(1)}px,${(size * 0.07).toFixed(1)}px)`,
        wrap,
      );
      back.textContent = text;
      const front = el(
        'div',
        `position:relative;font-family:${family};font-size:${size}px;line-height:1.08;white-space:nowrap;` +
          (color === 'gold'
            ? `background:${gold};-webkit-background-clip:text;background-clip:text;color:transparent;-webkit-text-stroke:${(size * 0.025).toFixed(1)}px #2a1400;`
            : `color:${color};-webkit-text-stroke:${(size * 0.03).toFixed(1)}px #000;`) +
          `filter:drop-shadow(0 0 ${(size * 0.12).toFixed(0)}px ${pal.neonA}99)`,
        wrap,
      );
      front.textContent = text;
    };
    const maxBig = portrait ? H * (band ? 0.08 : 0.1) : Math.min(H * (band ? 0.13 : 0.17), 160);
    if (kind === 'dealer') {
      const cap = o.caption ?? '开牌！';
      const mood = o.dealerMood ?? 'announce';
      const mainColor =
        mood === 'consolation' ? '#b8d4ff' : mood === 'bust_consolation' ? '#ff8da8' : mood === 'split' ? '#7efae0' : 'gold';
      const roleLine = o.playerName || `${getCharacter(99).name} · ${getCharacter(99).title}`;
      line(roleLine, Math.max(14, maxBig * 0.22), 'brush', '#ffffff', 0, -2);
      line(cap, fitFont(cap, areaW, maxBig * 1.12), 'brush', mainColor, 0.08, -5);
      if (o.subtitle) line(o.subtitle, fitFont(o.subtitle, areaW, maxBig * 0.36), 'brush', pal.neonB, 0.16, -2);
      if (o.amount !== undefined && o.amount > 0 && mood === 'fortune') {
        line(`+${o.amount.toLocaleString('en-US')}`, fitFont(`+${o.amount}`, areaW * 0.8, maxBig * 0.56), 'num', 'gold', 0.22, -4);
      }
    } else if (kind === 'allin') {
      line(allinLine, fitFont(allinLine, areaW, maxBig * 0.6), 'brush', '#ffffff', 0, -5);
      line('ALL IN!!', fitFont('ALL IN!!', areaW, maxBig * 1.1), 'disp', 'gold', 0.1, -6);
      line(o.playerName, Math.max(16, maxBig * 0.26), 'brush', pal.neonB === '#ffffff' ? '#ffffff' : '#ffe9a0', 0.2, -3);
    } else {
      line(move, fitFont(move, areaW, maxBig), 'brush', 'gold', 0, -5);
      if (o.caption) line(o.caption, fitFont(o.caption, areaW, maxBig * 0.5), 'brush', '#ffffff', 0.12, -3);
      if (o.amount !== undefined) line(`+${o.amount.toLocaleString('en-US')}`, fitFont(`+${o.amount}`, areaW * 0.8, maxBig * 0.62), 'num', 'gold', 0.22, -4);
      line(o.playerName, Math.max(14, maxBig * 0.22), 'brush', '#ffe9a0', 0.3, -2);
    }
    return box;
  }

  private godRays(color: string): THREE.Mesh {
    const mat = new THREE.ShaderMaterial({
      uniforms: { uC: { value: new THREE.Color(color) }, uO: { value: 0 } },
      vertexShader: 'varying vec2 vU; void main(){ vU = uv - 0.5; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
      fragmentShader:
        'uniform vec3 uC; uniform float uO; varying vec2 vU; void main(){ float a = atan(vU.y, vU.x); float r = length(vU); float rays = pow(abs(sin(a * 9.0)), 6.0); float f = rays * smoothstep(0.5, 0.05, r) * uO; gl_FragColor = vec4(uC * f * 1.6, f); }',
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    });
    return new THREE.Mesh(new THREE.PlaneGeometry(9, 9), mat);
  }

  /** Slice the whole cut-in along a diagonal and slide the halves apart. */
  private split(
    wrap: HTMLElement,
    bg: HTMLElement,
    view: GLView,
    scene: THREE.Scene,
    cam: THREE.PerspectiveCamera,
    hero: HeroModel,
    spirit: HeroModel | null,
    W: number,
    H: number,
    angle: number,
  ): void {
    view.render(scene, cam);
    const snap = document.createElement('canvas');
    snap.width = view.canvas.width;
    snap.height = view.canvas.height;
    snap.getContext('2d')?.drawImage(view.canvas, 0, 0);
    snap.style.cssText = 'position:absolute;inset:0;width:100%;height:100%';
    hero.root.visible = false;
    if (spirit) spirit.root.visible = false;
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
    const halves: HTMLElement[] = [];
    for (const [poly, sgn] of [
      [polyA, -1],
      [polyB, 1],
    ] as const) {
      const h = el('div', `position:absolute;inset:0;clip-path:${poly};transition:transform .4s cubic-bezier(.2,.9,.3,1)`);
      const bgc = bg.cloneNode(true) as HTMLElement;
      bgc.style.clipPath = 'none';
      h.appendChild(bgc);
      h.appendChild(sgn < 0 ? snap : (snap.cloneNode() as HTMLCanvasElement));
      if (sgn > 0) (h.lastChild as HTMLCanvasElement).getContext('2d')?.drawImage(snap, 0, 0);
      wrap.insertBefore(h, bg);
      halves.push(h);
      requestAnimationFrame(() => {
        h.style.transform = `translate(${nx * sgn * 34 + Math.cos(rad) * sgn * -40}px, ${ny * sgn * 34 + Math.sin(rad) * sgn * -40}px)`;
      });
    }
    bg.style.visibility = 'hidden';
    // white slash line along the cut
    const s = svg(W, H);
    s.appendChild(path(`M${a.x} ${a.y}L${b.x} ${b.y}`, { stroke: '#fff', 'stroke-width': 6, filter: 'drop-shadow(0 0 10px #fff)' }));
    s.style.transition = 'opacity .5s';
    wrap.appendChild(s);
    requestAnimationFrame(() => {
      s.style.opacity = '0';
    });
  }
}

/** Cigar / pipe smoke wisps (normal-blended soft sprites). */
class SmokePuffs {
  private sprites: THREE.Sprite[] = [];
  private data: Array<{ t0: number; v: THREE.Vector3 }> = [];
  private next = 0;
  constructor(
    private scene: THREE.Scene,
    n: number,
  ) {
    for (let i = 0; i < n; i++) {
      const m = new THREE.SpriteMaterial({ map: glowTexture(), color: '#d8d2dc', transparent: true, opacity: 0, depthWrite: false });
      const s = new THREE.Sprite(m);
      s.visible = false;
      scene.add(s);
      this.sprites.push(s);
      this.data.push({ t0: -9, v: new THREE.Vector3() });
    }
  }
  update(t: number, dt: number, src: THREE.Object3D): void {
    if (t > this.next) {
      this.next = t + 0.07;
      const i = this.sprites.findIndex((_s, k) => t - this.data[k].t0 > 1.6);
      if (i >= 0) {
        src.getWorldPosition(this.sprites[i].position);
        this.data[i] = { t0: t, v: new THREE.Vector3(rand(-0.08, 0.08), rand(0.25, 0.45), rand(-0.05, 0.1)) };
        this.sprites[i].visible = true;
      }
    }
    this.sprites.forEach((s, i) => {
      const age = t - this.data[i].t0;
      if (age > 1.6 || age < 0) {
        s.visible = false;
        return;
      }
      s.position.addScaledVector(this.data[i].v, dt);
      s.position.x += Math.sin(t * 3 + i) * dt * 0.05;
      s.scale.setScalar(0.06 + age * 0.35);
      s.material.opacity = 0.42 * (1 - age / 1.6);
    });
  }
  dispose(): void {
    for (const s of this.sprites) {
      this.scene.remove(s);
      s.material.dispose();
    }
  }
}

export const cutIn = new CutInDirector() as {
  play(o: CutInOptions): Promise<void>;
  clear(): void;
  isBusy(): boolean;
  prewarm(ids: number[]): void;
  release(): void;
};
