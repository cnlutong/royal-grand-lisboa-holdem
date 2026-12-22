import { IS_MOBILE, soundEngine } from './soundEngine.js';

/**
 * Synthesised cinematic SFX for the fighter cut-ins, the dealer and the
 * table ambience: gongs, taiko, dragon roar, katana, pistols, koto, wings…
 * Everything is generated with Web Audio; nothing is downloaded.
 */

type Bus = NonNullable<ReturnType<typeof soundEngine.bus>>;

interface Route {
  wet?: number;
  pan?: number;
}

function route(b: Bus, node: AudioNode, r: Route = {}): void {
  let n: AudioNode = node;
  if (r.pan) {
    const p = b.ctx.createStereoPanner();
    p.pan.value = Math.max(-1, Math.min(1, r.pan));
    node.connect(p);
    n = p;
  }
  n.connect(b.out);
  if (r.wet) {
    const g = b.ctx.createGain();
    g.gain.value = r.wet;
    n.connect(g);
    g.connect(b.wet);
  }
}

function env(b: Bus, t: number, peak: number, a: number, d: number): GainNode {
  const g = b.ctx.createGain();
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(Math.max(0.0002, peak), t + Math.max(0.001, a));
  g.gain.exponentialRampToValueAtTime(0.0001, t + a + d);
  return g;
}

interface OscOpts extends Route {
  type: OscillatorType;
  f: number;
  f2?: number;
  peak: number;
  a?: number;
  d: number;
  detune?: number;
}

function osc(b: Bus, t: number, o: OscOpts): void {
  const n = b.ctx.createOscillator();
  n.type = o.type;
  n.frequency.setValueAtTime(o.f, t);
  if (o.f2) n.frequency.exponentialRampToValueAtTime(o.f2, t + (o.a ?? 0.004) + o.d);
  if (o.detune) n.detune.value = o.detune;
  const g = env(b, t, o.peak, o.a ?? 0.004, o.d);
  n.connect(g);
  route(b, g, o);
  n.start(t);
  n.stop(t + (o.a ?? 0.004) + o.d + 0.05);
}

interface NoiseOpts extends Route {
  filter: BiquadFilterType;
  f: number;
  f2?: number;
  q?: number;
  peak: number;
  a?: number;
  d: number;
}

function noise(b: Bus, t: number, o: NoiseOpts): void {
  const src = b.ctx.createBufferSource();
  src.buffer = b.noise;
  const f = b.ctx.createBiquadFilter();
  f.type = o.filter;
  f.frequency.setValueAtTime(o.f, t);
  if (o.f2) f.frequency.exponentialRampToValueAtTime(o.f2, t + (o.a ?? 0.004) + o.d);
  f.Q.value = o.q ?? 1;
  const g = env(b, t, o.peak, o.a ?? 0.004, o.d);
  src.connect(f);
  f.connect(g);
  route(b, g, o);
  src.start(t, Math.random() * 1.5);
  src.stop(t + (o.a ?? 0.004) + o.d + 0.05);
}

const rnd = (a: number, b: number) => a + Math.random() * (b - a);

/* ───────────────────────── instruments ───────────────────────── */

/** Chinese gong: inharmonic partials that bloom and ring. */
function gong(b: Bus, t: number, f = 92, peak = 0.2, len = 3.6): void {
  noise(b, t, { filter: 'lowpass', f: 1400, f2: 200, peak: peak * 1.4, d: 0.25, wet: 0.5 });
  const partials = [1, 1.47, 1.92, 2.44, 2.98, 3.57, 4.3, 5.1];
  partials.forEach((r, i) => {
    osc(b, t, { type: 'sine', f: f * r * 0.985, f2: f * r * 1.012, peak: (peak / (1 + i * 0.45)) * (i === 0 ? 1.3 : 1), a: 0.02 + i * 0.012, d: len * (1 - i * 0.07), wet: 0.6, pan: (i % 2 ? 0.25 : -0.25) * (i / partials.length) });
  });
}

/** Taiko drum hit. */
function taiko(b: Bus, t: number, power = 1, pan = 0): void {
  osc(b, t, { type: 'sine', f: 128, f2: 52, peak: 0.6 * power, d: 0.55, wet: 0.35, pan });
  osc(b, t, { type: 'triangle', f: 210, f2: 90, peak: 0.18 * power, d: 0.16, pan });
  noise(b, t, { filter: 'lowpass', f: 900, f2: 160, peak: 0.35 * power, d: 0.14, wet: 0.3, pan });
  noise(b, t, { filter: 'bandpass', f: 1700, q: 1.2, peak: 0.08 * power, d: 0.03, pan });
}

function distortion(b: Bus, k = 18): WaveShaperNode {
  const ws = b.ctx.createWaveShaper();
  const n = 1024;
  const curve = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const x = (i / (n - 1)) * 2 - 1;
    curve[i] = Math.tanh(k * x) / Math.tanh(k);
  }
  ws.curve = curve;
  return ws;
}

/** Beast roar: detuned saws + noise through vocal formants with a growl AM. */
function roar(b: Bus, t: number, dur: number, pitch: number, peak: number, formants: [number, number], pan = 0): void {
  const ctx = b.ctx;
  const sum = ctx.createGain();
  const amp = ctx.createGain();
  amp.gain.setValueAtTime(0.0001, t);
  amp.gain.exponentialRampToValueAtTime(peak, t + 0.12);
  amp.gain.setValueAtTime(peak, t + dur * 0.55);
  amp.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  // growl tremolo
  const trem = ctx.createGain();
  trem.gain.value = 0.6;
  const lfo = ctx.createOscillator();
  lfo.frequency.setValueAtTime(24, t);
  lfo.frequency.linearRampToValueAtTime(34, t + dur);
  const lfoG = ctx.createGain();
  lfoG.gain.value = 0.4;
  lfo.connect(lfoG);
  lfoG.connect(trem.gain);
  for (const r of [1, 1.013, 0.5]) {
    const o = ctx.createOscillator();
    o.type = 'sawtooth';
    o.frequency.setValueAtTime(pitch * 0.8 * r, t);
    o.frequency.linearRampToValueAtTime(pitch * 1.3 * r, t + dur * 0.3);
    o.frequency.exponentialRampToValueAtTime(pitch * 0.55 * r, t + dur);
    o.connect(sum);
    o.start(t);
    o.stop(t + dur + 0.05);
  }
  const ns = ctx.createBufferSource();
  ns.buffer = b.noise;
  const ng = ctx.createGain();
  ng.gain.value = 0.9;
  ns.connect(ng);
  ng.connect(sum);
  ns.start(t, Math.random());
  ns.stop(t + dur + 0.05);
  const grit = distortion(b, 6);
  sum.connect(grit);
  const mix = ctx.createGain();
  for (const [f, q] of [
    [formants[0], 3],
    [formants[1], 4],
    [formants[1] * 2.1, 5],
  ] as const) {
    const bp = ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.setValueAtTime(f * 0.8, t);
    bp.frequency.linearRampToValueAtTime(f * 1.15, t + dur * 0.35);
    bp.frequency.linearRampToValueAtTime(f * 0.85, t + dur);
    bp.Q.value = q;
    grit.connect(bp);
    bp.connect(mix);
  }
  mix.connect(trem);
  trem.connect(amp);
  route(b, amp, { wet: 0.45, pan });
  lfo.start(t);
  lfo.stop(t + dur + 0.05);
}

/** Katana leaving the scabbard: scrape + long metallic ring. */
function katana(b: Bus, t: number, pan = 0): void {
  noise(b, t, { filter: 'highpass', f: 2200, f2: 7000, q: 0.8, peak: 0.16, a: 0.06, d: 0.22, pan });
  [3120, 4470, 6230, 8010].forEach((f, i) => {
    osc(b, t + 0.2, { type: 'sine', f, peak: 0.06 / (1 + i * 0.3), d: 1.6 - i * 0.2, wet: 0.5, pan });
    osc(b, t + 0.2, { type: 'sine', f: f * 1.004, peak: 0.04 / (1 + i * 0.3), d: 1.5 - i * 0.2, wet: 0.5, pan });
  });
}

/** Blade slash whoosh. */
function slash(b: Bus, t: number, pan = 0, peak = 0.32): void {
  noise(b, t, { filter: 'bandpass', f: 7200, f2: 700, q: 1.6, peak, a: 0.015, d: 0.16, wet: 0.25, pan });
  noise(b, t + 0.01, { filter: 'highpass', f: 5000, peak: peak * 0.4, d: 0.05, pan });
}

/** Pistol shot: crack + chest thump + tail. */
function gunshot(b: Bus, t: number, pan = 0, size = 1): void {
  noise(b, t, { filter: 'highpass', f: 1100, peak: 0.65 * size, d: 0.035, pan });
  noise(b, t, { filter: 'lowpass', f: 3200, f2: 300, peak: 0.55 * size, d: 0.22, wet: 0.4, pan });
  osc(b, t, { type: 'sine', f: rnd(150, 175), f2: 45, peak: 0.6 * size, d: 0.16, pan });
}

function casing(b: Bus, t: number, pan = 0): void {
  for (let i = 0; i < 3; i++) {
    const f = rnd(5200, 7400);
    osc(b, t + i * rnd(0.07, 0.11), { type: 'sine', f, peak: 0.03 / (i + 1), d: 0.12, pan });
    osc(b, t + i * rnd(0.07, 0.11), { type: 'sine', f: f * 1.53, peak: 0.016 / (i + 1), d: 0.08, pan });
  }
}

function cock(b: Bus, t: number, pan = 0): void {
  noise(b, t, { filter: 'bandpass', f: 2600, q: 3, peak: 0.22, d: 0.025, pan });
  noise(b, t + 0.09, { filter: 'bandpass', f: 3600, q: 3, peak: 0.26, d: 0.03, pan });
  osc(b, t + 0.09, { type: 'square', f: 900, f2: 500, peak: 0.04, d: 0.03, pan });
}

function ricochet(b: Bus, t: number, pan = 0): void {
  osc(b, t, { type: 'sine', f: 3200, f2: 900, peak: 0.07, d: 0.45, wet: 0.4, pan });
  osc(b, t, { type: 'sine', f: 3260, f2: 930, peak: 0.05, d: 0.42, wet: 0.4, pan });
}

/** Karplus-Strong plucked string (koto / shamisen). */
const ksCache = new Map<string, AudioBuffer>();
function pluckBuffer(b: Bus, f: number, bright: number): AudioBuffer {
  const key = `${Math.round(f)}|${bright}`;
  const hit = ksCache.get(key);
  if (hit) return hit;
  const sr = b.ctx.sampleRate;
  const len = Math.floor(sr * 1.8);
  const buf = b.ctx.createBuffer(1, len, sr);
  const y = buf.getChannelData(0);
  const N = Math.max(2, Math.round(sr / f));
  for (let i = 0; i < N; i++) y[i] = (Math.random() * 2 - 1) * (i < N * bright ? 1 : 0.3);
  for (let i = N; i < len; i++) y[i] = 0.4985 * (y[i - N] + y[i - N - 1 < 0 ? 0 : i - N - 1]) + 0.002 * (y[i - N] - y[i - 1]);
  ksCache.set(key, buf);
  return buf;
}

function pluck(b: Bus, t: number, f: number, peak = 0.3, pan = 0, bright = 0.6): void {
  const src = b.ctx.createBufferSource();
  src.buffer = pluckBuffer(b, f, bright);
  const g = b.ctx.createGain();
  g.gain.value = peak;
  const hp = b.ctx.createBiquadFilter();
  hp.type = 'highpass';
  hp.frequency.value = 120;
  src.connect(hp);
  hp.connect(g);
  route(b, g, { wet: 0.45, pan });
  src.start(t);
}

/** Japanese in-scale (Miyako-bushi) on D. */
const IN_SCALE = [293.7, 311.1, 392, 440, 466.2, 587.3, 622.3, 784, 880, 932.3];

function kotoArp(b: Bus, t: number, n = 7, step = 0.07, up = true, peak = 0.26): void {
  for (let i = 0; i < n; i++) {
    const idx = up ? i : n - 1 - i;
    pluck(b, t + i * step, IN_SCALE[Math.min(IN_SCALE.length - 1, idx + 2)], peak * (0.75 + 0.25 * (i / n)), (i / n - 0.5) * 0.8);
  }
}

/** Wings: band-passed noise chopped by a fast flap LFO. */
function flutter(b: Bus, t: number, dur: number, pan = 0, peak = 0.12): void {
  const ctx = b.ctx;
  const src = ctx.createBufferSource();
  src.buffer = b.noise;
  const bp = ctx.createBiquadFilter();
  bp.type = 'bandpass';
  bp.frequency.value = rnd(700, 1100);
  bp.Q.value = 0.9;
  const am = ctx.createGain();
  am.gain.value = 0.5;
  const lfo = ctx.createOscillator();
  lfo.frequency.value = rnd(22, 30);
  const lg = ctx.createGain();
  lg.gain.value = 0.5;
  lfo.connect(lg);
  lg.connect(am.gain);
  const g = env(b, t, peak, dur * 0.3, dur * 0.7);
  src.connect(bp);
  bp.connect(am);
  am.connect(g);
  route(b, g, { wet: 0.2, pan });
  src.start(t, Math.random());
  src.stop(t + dur + 0.05);
  lfo.start(t);
  lfo.stop(t + dur + 0.05);
}

function chimes(b: Bus, t: number, n = 6, peak = 0.05): void {
  for (let i = 0; i < n; i++) {
    const f = IN_SCALE[Math.floor(rnd(4, IN_SCALE.length))] * 4;
    osc(b, t + i * rnd(0.05, 0.12), { type: 'sine', f, peak, d: rnd(1.2, 2.2), wet: 0.6, pan: rnd(-0.7, 0.7) });
  }
}

/** Anime "kira!" glint. */
function kira(b: Bus, t: number, pan = 0): void {
  osc(b, t, { type: 'sine', f: 2200, f2: 6400, peak: 0.09, a: 0.01, d: 0.18, pan });
  [2637, 3520, 4186, 5274].forEach((f, i) => osc(b, t + 0.04 + i * 0.025, { type: 'triangle', f, peak: 0.05, d: 0.5, wet: 0.5, pan }));
}

/** Rising tension sweep. */
function riser(b: Bus, t: number, dur: number): void {
  noise(b, t, { filter: 'bandpass', f: 300, f2: 6000, q: 1.4, peak: 0.18, a: dur * 0.95, d: 0.05, wet: 0.3 });
  osc(b, t, { type: 'sawtooth', f: 110, f2: 880, peak: 0.05, a: dur * 0.95, d: 0.05 });
}

/** "The World"-style time stop: reverse swell, silence, deep thud + bell. */
function timeStop(b: Bus, t: number): void {
  noise(b, t, { filter: 'highpass', f: 800, f2: 4000, peak: 0.22, a: 0.35, d: 0.02, wet: 0.2 });
  osc(b, t + 0.38, { type: 'sine', f: 70, f2: 30, peak: 0.5, d: 1.2, wet: 0.5 });
  osc(b, t + 0.38, { type: 'sine', f: 1046.5, peak: 0.06, d: 2.2, wet: 0.8 });
  osc(b, t + 0.38, { type: 'sine', f: 1568, peak: 0.04, d: 2.0, wet: 0.8 });
}

function firecrackers(b: Bus, t: number, dur = 1.4, n = 26): void {
  for (let i = 0; i < n; i++) {
    const st = t + Math.pow(Math.random(), 0.8) * dur;
    const pan = rnd(-0.8, 0.8);
    noise(b, st, { filter: 'highpass', f: rnd(900, 1800), peak: rnd(0.18, 0.32), d: rnd(0.02, 0.05), pan });
    noise(b, st, { filter: 'lowpass', f: 2200, f2: 400, peak: 0.12, d: 0.12, wet: 0.35, pan });
  }
}

function claps(b: Bus, t: number, n = 5, peak = 0.16): void {
  for (let i = 0; i < n; i++) {
    const st = t + i * rnd(0.12, 0.16);
    for (let k = 0; k < 3; k++) noise(b, st + k * 0.008, { filter: 'bandpass', f: rnd(1100, 1600), q: 1.5, peak: peak / (k + 1), d: 0.06, wet: 0.25 });
  }
}

function bell(b: Bus, t: number, f = 1760, peak = 0.08): void {
  osc(b, t, { type: 'sine', f, peak, d: 1.6, wet: 0.6 });
  osc(b, t, { type: 'sine', f: f * 2.76, peak: peak * 0.35, d: 0.6, wet: 0.6 });
  osc(b, t, { type: 'sine', f: f * 5.4, peak: peak * 0.15, d: 0.25, wet: 0.5 });
}

/** Crowd murmur — the gambler's "zawa… zawa…". */
function zawa(b: Bus, t: number, dur = 1.6, peak = 0.1): void {
  for (let v = 0; v < 5; v++) {
    const ctx = b.ctx;
    const src = ctx.createBufferSource();
    src.buffer = b.noise;
    const bp = ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.value = rnd(380, 900);
    bp.Q.value = 3.5;
    const am = ctx.createGain();
    am.gain.value = 0.5;
    const lfo = ctx.createOscillator();
    lfo.frequency.value = rnd(3, 6.5);
    const lg = ctx.createGain();
    lg.gain.value = 0.5;
    lfo.connect(lg);
    lg.connect(am.gain);
    const g = env(b, t + v * 0.05, peak, dur * 0.35, dur * 0.65);
    src.connect(bp);
    bp.connect(am);
    am.connect(g);
    route(b, g, { wet: 0.3, pan: rnd(-0.8, 0.8) });
    src.start(t, Math.random());
    src.stop(t + dur + 0.3);
    lfo.start(t);
    lfo.stop(t + dur + 0.3);
  }
}

function whoosh(b: Bus, t: number, pan = 0, peak = 0.28): void {
  noise(b, t, { filter: 'bandpass', f: 350, f2: 4200, q: 2, peak, a: 0.09, d: 0.2, wet: 0.2, pan });
}

function kaching(b: Bus, t: number): void {
  noise(b, t, { filter: 'bandpass', f: 3000, q: 2, peak: 0.15, d: 0.04 });
  bell(b, t + 0.05, 2093, 0.07);
  bell(b, t + 0.12, 2637, 0.06);
}

/** A playing card flicked through the air. */
function cardFlick(b: Bus, t: number, pan = 0, peak = 0.22): void {
  noise(b, t, { filter: 'bandpass', f: 2600, f2: 6800, q: 1.8, peak, a: 0.01, d: 0.09, pan });
  noise(b, t + 0.005, { filter: 'highpass', f: 6000, peak: peak * 0.5, d: 0.03, pan });
}

/** A card burying its edge in something: a dry thwack. */
function cardThunk(b: Bus, t: number, pan = 0): void {
  noise(b, t, { filter: 'bandpass', f: 1400, q: 2.2, peak: 0.32, d: 0.05, pan });
  osc(b, t, { type: 'triangle', f: 420, f2: 160, peak: 0.16, d: 0.08, pan });
  noise(b, t + 0.002, { filter: 'highpass', f: 4500, peak: 0.12, d: 0.02, pan });
}

/** A card snapped face-up on the felt. */
function cardSnap(b: Bus, t: number, pan = 0): void {
  noise(b, t, { filter: 'bandpass', f: 3200, q: 3, peak: 0.28, d: 0.025, pan });
  osc(b, t, { type: 'square', f: 1200, f2: 700, peak: 0.03, d: 0.03, pan });
}

/* ───────────────────────── cues ───────────────────────── */

function at(fn: (b: Bus, t: number) => void, delay = 0): void {
  const b = soundEngine.bus();
  if (!b) return;
  fn(b, b.ctx.currentTime + delay);
}

let lastShot = 0;
let lastFlick = 0;

export const sfx = {
  /** Cut-in panel slams in: signature entrance per character. */
  cutInStart(id: number, kind: 'allin' | 'win' | 'dealer', tier: number): void {
    at((b, t) => {
      whoosh(b, t, 0, 0.3);
      switch (id) {
        case 0: // 龙哥: taiko + gong
          taiko(b, t + 0.02, 1.1);
          taiko(b, t + 0.2, 0.8, 0.2);
          if (kind === 'allin' || tier >= 2) gong(b, t + 0.36, 82, 0.2);
          break;
        case 1: // 刃: katana draw over a low drum
          taiko(b, t + 0.02, 0.9);
          katana(b, t + 0.06);
          break;
        case 2: // 蝶姐: koto run + chimes + wings
          kotoArp(b, t + 0.04, 7, 0.06, true);
          chimes(b, t + 0.3, 5);
          flutter(b, t + 0.1, 1.0, -0.3);
          break;
        case 3: // 红玫: hammer cock, shot, ricochet
          cock(b, t + 0.02, 0.3);
          gunshot(b, t + 0.24, -0.2, 0.9);
          ricochet(b, t + 0.3, 0.5);
          break;
        case 4: // 莉莎: riffle, three flicked cards, a bright bell
          soundEngine.playShuffle();
          for (let i = 0; i < 3; i++) cardFlick(b, t + 0.12 + i * 0.07, (i - 1) * 0.4);
          bell(b, t + 0.36, 2093, 0.07);
          break;
        case 5: // 白石: delicate koto run + crystalline sakura chimes + crisp bell
          kotoArp(b, t + 0.04, 6, 0.055, false);
          chimes(b, t + 0.22, 6);
          bell(b, t + 0.38, 1760, 0.07);
          break;
        case 6: // 浅田美: bold punchy beat + passionate fast koto sweep + sparkling chimes & bright bell
          taiko(b, t + 0.02, 0.72);
          kotoArp(b, t + 0.06, 8, 0.045, true);
          chimes(b, t + 0.24, 7);
          bell(b, t + 0.38, 2217, 0.08);
          break;
        case 7: // 银成文: soft rain-hush noise + sparse melancholic C-minor bell notes
          noise(b, t + 0.02, { filter: 'bandpass', f: 1100, q: 0.7, peak: 0.14, d: 0.42 });
          bell(b, t + 0.08, 523.25, 0.075);
          bell(b, t + 0.22, 622.25, 0.065);
          bell(b, t + 0.36, 783.99, 0.06);
          break;
        default: // dealer: riffle + bell
          soundEngine.playShuffle();
          bell(b, t + 0.18, 1568, 0.08);
          bell(b, t + 0.3, 2093, 0.06);
      }
      if (kind === 'allin') taiko(b, t + 0.5, 1.2);
    });
  },

  /** The eye-flash glint. */
  eyeFlash(): void {
    at((b, t) => kira(b, t));
  },

  /** Move-name title slams in. */
  title(tier: number): void {
    at((b, t) => {
      taiko(b, t, 0.7 + tier * 0.1);
      noise(b, t, { filter: 'bandpass', f: 1800, q: 0.8, peak: 0.3, d: 0.1 });
    });
  },

  dragonRoar(tier: number): void {
    at((b, t) => {
      roar(b, t, 1.3 + tier * 0.15, 82, 0.55, [420, 980]);
      gong(b, t + 0.05, 72, 0.24 + tier * 0.02, 4.2);
      taiko(b, t, 1.4);
      soundEngine.playCoins(18);
    });
  },

  tigerLeap(): void {
    at((b, t) => roar(b, t, 0.75, 150, 0.45, [650, 1500], 0.2));
  },

  tigerHit(): void {
    at((b, t) => {
      slash(b, t, -0.2, 0.42);
      slash(b, t + 0.06, 0.3, 0.3);
      taiko(b, t, 1.3);
    });
  },

  butterflies(): void {
    at((b, t) => {
      flutter(b, t, 1.6, -0.5, 0.11);
      flutter(b, t + 0.2, 1.4, 0.5, 0.1);
      kotoArp(b, t + 0.4, 5, 0.11, false, 0.2);
    });
  },

  split(id: number): void {
    at((b, t) => {
      slash(b, t, 0, 0.45);
      if (id === 2) kotoArp(b, t + 0.05, 9, 0.035, true, 0.22);
      else taiko(b, t + 0.04, 1);
    });
  },

  gunshot(): void {
    const now = performance.now();
    if (now - lastShot < 45) return;
    lastShot = now;
    at((b, t) => {
      const pan = rnd(-0.5, 0.5);
      gunshot(b, t, pan, rnd(0.75, 1));
      if (Math.random() < 0.35) casing(b, t + 0.25, pan);
      if (Math.random() < 0.12) ricochet(b, t + 0.05, -pan);
    });
  },

  /** 莉莎: one card thrown (throttled, like gunshots). */
  cardThrow(): void {
    const now = performance.now();
    if (now - lastFlick < 40) return;
    lastFlick = now;
    at((b, t) => cardFlick(b, t, rnd(-0.6, 0.6), rnd(0.16, 0.24)));
  },

  /** 莉莎: a thrown card sticks in the screen. */
  cardStab(): void {
    at((b, t) => cardThunk(b, t, rnd(-0.4, 0.4)));
  },

  /** 莉莎: card k of the royal flush turned face-up (rising bell). */
  cardFlip(k: number): void {
    at((b, t) => {
      cardSnap(b, t, (k - 2) * 0.25);
      bell(b, t + 0.02, [1568, 1760, 2093, 2349, 2637][k % 5], 0.055);
    });
  },

  /** 莉莎: a blown kiss — lip pop, a breathy rise and a soft chime. */
  kiss(): void {
    at((b, t) => {
      noise(b, t, { filter: 'bandpass', f: 2400, q: 4, peak: 0.26, d: 0.03 });
      osc(b, t + 0.01, { type: 'sine', f: 900, f2: 1900, peak: 0.06, d: 0.07 });
      noise(b, t + 0.05, { filter: 'bandpass', f: 1200, f2: 3600, q: 1.2, peak: 0.05, a: 0.08, d: 0.25, wet: 0.4 });
      bell(b, t + 0.12, 3136, 0.04);
    });
  },

  /** 莉莎: the royal flush completes. */
  royalFlush(): void {
    at((b, t) => {
      kira(b, t);
      taiko(b, t, 1.2);
      [2093, 2637, 3136, 4186].forEach((f, i) => bell(b, t + 0.06 + i * 0.07, f, 0.06));
      gong(b, t + 0.05, 110, 0.12, 2.6);
      soundEngine.playCoins(16);
    });
  },

  /** 莉莎: a whole deck riffled into the air. */
  cardStorm(): void {
    at((b, t) => {
      soundEngine.playShuffle();
      whoosh(b, t + 0.05, -0.4, 0.22);
      whoosh(b, t + 0.2, 0.4, 0.22);
      for (let i = 0; i < 6; i++) cardFlick(b, t + 0.1 + i * 0.05, rnd(-0.7, 0.7), 0.12);
    });
  },

  /** 莉莎: the card storm bursts outward. */
  cardBurst(): void {
    at((b, t) => {
      taiko(b, t, 1.2);
      slash(b, t, 0, 0.36);
      for (let i = 0; i < 8; i++) cardFlick(b, t + i * 0.03, rnd(-0.9, 0.9), 0.16);
      soundEngine.playChips(6);
    });
  },

  dealerGlam(): void {
    at((b, t) => {
      soundEngine.playChips(5);
      chimes(b, t + 0.1, 6, 0.04);
      bell(b, t + 0.25, 2637, 0.05);
    });
  },

  /** Climactic freeze frame. */
  freeze(tier: number): void {
    at((b, t) => {
      if (tier >= 4) riser(b, t - 0.0, 0.3);
      timeStop(b, t);
    });
  },

  /** Win amount counter. */
  amount(): void {
    at((b, t) => kaching(b, t));
  },

  /* table */
  zawa(): void {
    at((b, t) => zawa(b, t, 1.8, 0.11));
  },
  dealerClap(): void {
    at((b, t) => claps(b, t, 5, 0.14));
  },
  fortune(): void {
    at((b, t) => {
      gong(b, t, 96, 0.2, 3.2);
      firecrackers(b, t + 0.2, 1.5, 30);
    });
  },
  bell(): void {
    at((b, t) => bell(b, t, 1760, 0.07));
  },
};

/* ───────────────────────── casino ambience ───────────────────────── */

/**
 * Quiet casino room tone: low hall rumble, distant crowd murmur and the odd
 * far-off chip clink / slot bell. Follows the global mute switch.
 */
class Ambience {
  private nodes: AudioScheduledSourceNode[] = [];
  private gain: GainNode | null = null;
  private timer = 0;
  private wanted = false;
  private unsub: (() => void) | null = null;

  start(): void {
    this.wanted = true;
    if (!this.unsub) this.unsub = soundEngine.onMuteChange((m) => (m ? this.halt() : this.wanted && this.play()));
    this.play();
  }

  stop(): void {
    this.wanted = false;
    this.halt();
    this.unsub?.();
    this.unsub = null;
  }

  private play(): void {
    if (this.gain) return;
    const b = soundEngine.bus();
    if (!b) return;
    const ctx = b.ctx;
    const t = ctx.currentTime;
    const master = ctx.createGain();
    master.gain.setValueAtTime(0.0001, t);
    master.gain.exponentialRampToValueAtTime(1, t + 2.5);
    master.connect(b.out);
    this.gain = master;
    if (!IS_MOBILE) this.roomTone(ctx, b, master, t);
    const tick = () => {
      if (!this.gain) return;
      const bb = soundEngine.bus();
      if (bb && document.visibilityState === 'visible') {
        const tt = bb.ctx.currentTime;
        const r = Math.random();
        if (r < 0.55) {
          // far-away chip clinks
          const pan = rnd(-0.9, 0.9);
          for (let i = 0; i < 2 + Math.floor(Math.random() * 3); i++) osc(bb, tt + i * 0.04, { type: 'sine', f: rnd(2600, 3400), peak: 0.012, d: 0.07, pan, wet: 0.5 });
        } else if (r < 0.75) {
          // distant slot bell
          const pan = rnd(-0.9, 0.9);
          for (let i = 0; i < 4; i++) osc(bb, tt + i * 0.09, { type: 'sine', f: i % 2 ? 1568 : 2093, peak: 0.008, d: 0.25, pan, wet: 0.7 });
        }
      }
      this.timer = window.setTimeout(tick, rnd(2500, 6500));
    };
    this.timer = window.setTimeout(tick, 2000);
  }

  /** Low hall rumble + distant murmur (desktop only: phone speakers turn it into a buzz). */
  private roomTone(ctx: AudioContext, b: Bus, master: GainNode, t: number): void {
    // room tone
    const rumble = ctx.createBufferSource();
    rumble.buffer = b.noise;
    rumble.loop = true;
    const lp = ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.value = 170;
    const rg = ctx.createGain();
    rg.gain.value = 0.028;
    rumble.connect(lp);
    lp.connect(rg);
    rg.connect(master);
    rumble.start(t);
    this.nodes.push(rumble);
    // distant murmur: a few slowly breathing voice bands
    for (let v = 0; v < 4; v++) {
      const src = ctx.createBufferSource();
      src.buffer = b.noise;
      src.loop = true;
      const bp = ctx.createBiquadFilter();
      bp.type = 'bandpass';
      bp.frequency.value = 300 + v * 110;
      bp.Q.value = 1.4;
      const am = ctx.createGain();
      am.gain.value = 0.006;
      const lfo = ctx.createOscillator();
      lfo.frequency.value = 0.15 + v * 0.07;
      const lg = ctx.createGain();
      lg.gain.value = 0.004;
      lfo.connect(lg);
      lg.connect(am.gain);
      const pan = ctx.createStereoPanner();
      pan.pan.value = v % 2 ? 0.5 : -0.5;
      src.connect(bp);
      bp.connect(am);
      am.connect(pan);
      pan.connect(master);
      src.start(t, v * 0.3);
      lfo.start(t);
      this.nodes.push(src, lfo);
    }
  }

  private halt(): void {
    window.clearTimeout(this.timer);
    const g = this.gain;
    this.gain = null;
    if (!g) return;
    const nodes = this.nodes;
    this.nodes = [];
    try {
      const ctx = g.context;
      g.gain.cancelScheduledValues(ctx.currentTime);
      g.gain.setValueAtTime(g.gain.value, ctx.currentTime);
      g.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + 0.6);
      for (const n of nodes) n.stop(ctx.currentTime + 0.7);
    } catch {
      for (const n of nodes) n.stop();
    }
  }
}

export const ambience = new Ambience();
