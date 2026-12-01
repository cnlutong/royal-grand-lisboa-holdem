/**
 * A 2D comic-book character: one inline SVG built once per instance. Only the
 * arms (re-inked every frame from joint angles), the head / body transforms
 * and the expression toggles change afterwards, so animating a figure costs a
 * handful of attribute writes instead of a WebGL render.
 */
import { INK, type P, f1, patterns, taperD } from './ink.js';
import { type Eyes, type HandKind, type Look, type Mouth, face, getLook, handArt } from './looks.js';

export type Face = 'calm' | 'smirk' | 'shout' | 'grin' | 'gasp' | 'wink' | 'fury';

export interface Pose {
  /** screen-left arm: [shoulder°, elbow°]; 0 = hanging, + = swung outward; forearm = shoulder + elbow */
  a: [number, number];
  b: [number, number];
  /** upper-arm length factor (foreshortening when reaching at the viewer) */
  ra?: number;
  rb?: number;
  handA: HandKind;
  handB: HandKind;
  head?: number;
  lean?: number;
  face: Face;
}

const FACES: Record<Face, { mouth: Mouth; eyes: Eyes; brow: 'stern' | 'up' | 'angry' }> = {
  calm: { mouth: 'calm', eyes: 'open', brow: 'stern' },
  smirk: { mouth: 'smirk', eyes: 'open', brow: 'stern' },
  shout: { mouth: 'shout', eyes: 'open', brow: 'angry' },
  fury: { mouth: 'grin', eyes: 'open', brow: 'angry' },
  grin: { mouth: 'grin', eyes: 'open', brow: 'stern' },
  gasp: { mouth: 'gasp', eyes: 'wide', brow: 'up' },
  wink: { mouth: 'smirk', eyes: 'wink', brow: 'up' },
};

let uidSeq = 0;
const NS = 'http://www.w3.org/2000/svg';

interface ArmEls {
  outline: SVGPathElement;
  upper: SVGPathElement;
  fore: SVGPathElement;
  elbow: SVGCircleElement;
  shade: SVGPathElement;
  black: SVGPathElement;
  lite: SVGPathElement;
  detail: SVGPathElement;
  band: SVGPathElement;
  cuff: SVGPathElement;
  tattoo: SVGPathElement;
  hatchStrip: SVGPathElement;
  muscle: SVGPathElement;
  hand: SVGGElement;
  handKey: string;
}

export interface ArmState {
  s: P;
  e: P;
  w: P;
  /** forearm direction (unit) */
  dir: P;
}

const rad = (d: number) => (d * Math.PI) / 180;

export class ComicFigure {
  readonly el: SVGSVGElement;
  readonly look: Look;
  readonly uid: string;
  private body: SVGGElement;
  private head: SVGGElement;
  private hairBack: SVGGElement;
  private armA: ArmEls;
  private armB: ArmEls;
  private faceKey = '';
  private blinkShut = false;
  private faceNow: Face = 'calm';
  readonly state: { a: ArmState; b: ArmState } = {
    a: { s: [0, 0], e: [0, 0], w: [0, 0], dir: [0, 1] },
    b: { s: [0, 0], e: [0, 0], w: [0, 0], dir: [0, 1] },
  };

  constructor(id: number, opts: { flip?: boolean } = {}) {
    this.look = getLook(id);
    this.uid = `cf${++uidSeq}`;
    const L = this.look;
    const uid = this.uid;
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 400 600');
    svg.setAttribute('preserveAspectRatio', 'xMidYMax meet');
    svg.style.overflow = 'visible';
    svg.innerHTML =
      `<defs>${patterns(uid)}` +
      `<radialGradient id="${uid}-glow"><stop offset="0" stop-color="#fff"/><stop offset=".35" stop-color="${L.rim}"/><stop offset="1" stop-color="${L.rim}" stop-opacity="0"/></radialGradient>` +
      `</defs>` +
      `<g class="cf-flip"${opts.flip ? ' transform="translate(400 0) scale(-1 1)"' : ''}>` +
      `<g class="cf-body">` +
      `<g class="cf-hairback">${L.hairBack(uid)}</g>` +
      `<g class="cf-torso">${L.torso(uid)}</g>` +
      `<g class="cf-head">${face(L, uid)}${L.hairFront(uid)}</g>` +
      `<g class="cf-arm-a"></g><g class="cf-arm-b"></g>` +
      `</g></g>`;
    this.el = svg;
    this.body = svg.querySelector('.cf-body')!;
    this.head = svg.querySelector('.cf-head')!;
    this.hairBack = svg.querySelector('.cf-hairback')!;
    this.armA = this.makeArm(svg.querySelector('.cf-arm-a')!);
    this.armB = this.makeArm(svg.querySelector('.cf-arm-b')!);
  }

  private makeArm(g: SVGGElement): ArmEls {
    const A = this.look.arms;
    const p = (fill: string, extra: Record<string, string> = {}) => {
      const e = document.createElementNS(NS, 'path');
      e.setAttribute('fill', fill);
      for (const [k, v] of Object.entries(extra)) e.setAttribute(k, v);
      g.appendChild(e);
      return e;
    };
    const outline = p(INK, { stroke: INK, 'stroke-width': '9', 'stroke-linejoin': 'round' });
    const upper = p(A.upper);
    const fore = p(A.fore);
    const elbow = document.createElementNS(NS, 'circle');
    elbow.setAttribute('fill', A.upper);
    g.appendChild(elbow);
    const shade = p(A.shade);
    const black = p(INK);
    const lite = p(A.lite ?? 'none');
    const band = p(A.band ?? 'none', { stroke: INK, 'stroke-width': '2.5' });
    const cuff = p(A.cuff ?? 'none', { stroke: INK, 'stroke-width': '2.5' });
    const hatchStrip = p(A.cloth || !this.look.male ? 'none' : `url(#${this.uid}-hatch)`, { opacity: '.75' });
    const tattoo = p(A.tattoo ?? 'none');
    const muscle = p(INK);
    const detail = p('none', { stroke: INK, 'stroke-width': '2.4', 'stroke-linecap': 'round' });
    const hand = document.createElementNS(NS, 'g');
    g.appendChild(hand);
    return { outline, upper, fore, elbow, shade, black, lite, detail, band, cuff, tattoo, hatchStrip, muscle, hand, handKey: '' };
  }

  /** Apply a pose (already interpolated). `t` drives small secondary motion. */
  setPose(p: Pose): void {
    const lean = p.lean ?? 0;
    this.body.setAttribute('transform', lean ? `rotate(${f1(lean)} 200 600)` : '');
    const tilt = p.head ?? 0;
    // heroic proportions: the head is drawn full size and scaled down around the chin
    const hs = this.look.headScale;
    const ht = `${tilt ? `rotate(${f1(tilt)} 200 220) ` : ''}translate(200 214) scale(${hs}) translate(-200 -214)`;
    this.head.setAttribute('transform', ht);
    this.hairBack.setAttribute('transform', ht);
    this.drawArm(this.armA, -1, p.a, p.ra ?? 1, p.handA, this.look.propA, this.state.a);
    this.drawArm(this.armB, 1, p.b, p.rb ?? 1, p.handB, this.look.propB, this.state.b);
    this.faceNow = p.face;
    this.applyFace();
  }

  /** Blink overlay (independent of the pose's expression). */
  setBlink(shut: boolean): void {
    if (shut === this.blinkShut) return;
    this.blinkShut = shut;
    this.applyFace();
  }

  setGlow(k: number): void {
    const g = this.el.querySelector<SVGGElement>('.cf-glow');
    if (g) g.style.opacity = k.toFixed(2);
  }

  private applyFace(): void {
    const f = FACES[this.faceNow];
    const eyes: Eyes = this.blinkShut && f.eyes !== 'wink' ? 'shut' : f.eyes;
    const key = `${f.mouth}|${eyes}|${f.brow}`;
    if (key === this.faceKey) return;
    this.faceKey = key;
    const show = (cls: string, on: boolean) => {
      const n = this.el.querySelector<SVGGElement>(`.${cls}`);
      if (n) n.style.display = on ? '' : 'none';
    };
    for (const m of ['calm', 'smirk', 'shout', 'grin', 'gasp']) show(`cf-mouth-${m}`, m === f.mouth);
    for (const e of ['open', 'shut', 'wink', 'wide']) show(`cf-eyes-${e}`, e === eyes);
    for (const b of ['stern', 'up', 'angry']) show(`cf-brow-${b}`, b === f.brow);
  }

  private drawArm(els: ArmEls, side: -1 | 1, ang: [number, number], reach: number, hand: HandKind, prop: Look['propA'], out: ArmState): void {
    const A = this.look.arms;
    const S: P = side < 0 ? A.sa : A.sb;
    const au = rad(ang[0]);
    const af = rad(ang[0] + ang[1]);
    const du: P = [side * Math.sin(au), Math.cos(au)];
    const df: P = [side * Math.sin(af), Math.cos(af)];
    const E: P = [S[0] + du[0] * A.lu * reach, S[1] + du[1] * A.lu * reach];
    const W: P = [E[0] + df[0] * A.lf, E[1] + df[1] * A.lf];
    out.s = S;
    out.e = E;
    out.w = W;
    out.dir = df;

    const wS = A.wu * 1.08;
    const wE = A.wu * 0.78;
    const wE2 = A.wf;
    const wW = A.wf * 0.72;
    const seg = (p: P, q: P, w0: number, w1: number) => {
      const dx = q[0] - p[0];
      const dy = q[1] - p[1];
      const l = Math.hypot(dx, dy) || 1;
      const n: P = [-dy / l, dx / l];
      return { p, q, n, w0, w1 };
    };
    const up = seg(S, E, wS, wE);
    const fo = seg(E, W, wE2, wW);
    /** half-widths (+n side, -n side) along a segment, with a muscle bulge */
    const prof = (s: ReturnType<typeof seg>, k: number, peak: number, bulge: number): [number, number] => {
      const base = (s.w0 + (s.w1 - s.w0) * k) / 2;
      const b = Math.sin(Math.PI * Math.min(1, k / peak)) * bulge;
      return [base * (1 + b), base * (1 + b * 0.55)];
    };
    const edge = (s: ReturnType<typeof seg>, k: number, off: number): P => [
      s.p[0] + (s.q[0] - s.p[0]) * k + s.n[0] * off,
      s.p[1] + (s.q[1] - s.p[1]) * k + s.n[1] * off,
    ];
    const N = 8;
    const limb = (s: ReturnType<typeof seg>, peak: number, bulge: number) => {
      const L: string[] = [];
      const R: string[] = [];
      for (let i = 0; i <= N; i++) {
        const k = i / N;
        const [wp, wm] = prof(s, k, peak, bulge);
        const a = edge(s, k, wp);
        const b = edge(s, k, -wm);
        L.push(`${f1(a[0])},${f1(a[1])}`);
        R.unshift(`${f1(b[0])},${f1(b[1])}`);
      }
      return `M${L.join('L')}L${R.join('L')}Z`;
    };
    /** band of the limb between offsets f0..f1 (fractions of the half-width, signed by side) */
    const strip = (s: ReturnType<typeof seg>, peak: number, bulge: number, sg: number, f0: number, fl: number) => {
      const L: string[] = [];
      const R: string[] = [];
      for (let i = 0; i <= N; i++) {
        const k = i / N;
        const [wp, wm] = prof(s, k, peak, bulge);
        const w = sg > 0 ? wp : wm;
        const a = edge(s, k, sg * w * f0);
        const b = edge(s, k, sg * w * fl);
        L.push(`${f1(a[0])},${f1(a[1])}`);
        R.unshift(`${f1(b[0])},${f1(b[1])}`);
      }
      return `M${L.join('L')}L${R.join('L')}Z`;
    };
    const UP_PEAK = 0.75;
    const UP_BULGE = this.look.male ? 0.2 : 0.1;
    const FO_PEAK = 0.55;
    const FO_BULGE = this.look.male ? 0.22 : 0.12;
    const capR = wE * 0.52;
    const circ = (c: P, r: number) => `M${f1(c[0] - r)},${f1(c[1])}a${f1(r)},${f1(r)} 0 1,0 ${f1(r * 2)},0a${f1(r)},${f1(r)} 0 1,0 ${f1(-r * 2)},0Z`;
    const shoulderCap = circ(S, wS * 0.52);
    const upD = limb(up, UP_PEAK, UP_BULGE);
    const foD = limb(fo, FO_PEAK, FO_BULGE);
    els.outline.setAttribute('d', upD + foD + circ(E, capR) + shoulderCap);
    els.upper.setAttribute('d', upD + shoulderCap);
    els.fore.setAttribute('d', foD);
    els.elbow.setAttribute('cx', f1(E[0]));
    els.elbow.setAttribute('cy', f1(E[1]));
    els.elbow.setAttribute('r', f1(capR));

    // shadow side: the one whose normal faces away from the upper-left key light
    const shSide = (s: ReturnType<typeof seg>) => (s.n[0] * 0.8 + s.n[1] * 0.6 > 0 ? 1 : -1);
    const su = shSide(up);
    const sf = shSide(fo);
    els.shade.setAttribute('d', strip(up, UP_PEAK, UP_BULGE, su, 1, 0.1) + strip(fo, FO_PEAK, FO_BULGE, sf, 1, 0.1));
    els.black.setAttribute('d', strip(up, UP_PEAK, UP_BULGE, su, 1, 0.55) + strip(fo, FO_PEAK, FO_BULGE, sf, 1, 0.55));
    els.lite.setAttribute('d', A.lite ? strip(up, UP_PEAK, UP_BULGE, -su, 0.7, 0.3) + strip(fo, FO_PEAK, FO_BULGE, -sf, 0.7, 0.3) : '');

    // details: elbow crease, bands, cuffs, bandages, tattoo stripes
    const at = (s: ReturnType<typeof seg>, k: number, off: number): P => {
      const w = s.w0 + (s.w1 - s.w0) * k;
      return [s.p[0] + (s.q[0] - s.p[0]) * k + s.n[0] * w * off, s.p[1] + (s.q[1] - s.p[1]) * k + s.n[1] * w * off];
    };
    const line = (s: ReturnType<typeof seg>, k: number) => {
      const a = at(s, k, 0.5);
      const b = at(s, k, -0.5);
      return `M${f1(a[0])},${f1(a[1])}L${f1(b[0])},${f1(b[1])}`;
    };
    let det = '';
    const e1 = at(up, 0.86, 0.1);
    const e2 = at(fo, 0.14, 0.1);
    det += `M${f1(e1[0])},${f1(e1[1])}L${f1(e2[0])},${f1(e2[1])}`;
    if (A.wraps) for (const k of [0.45, 0.58, 0.71, 0.84]) det += line(fo, k);
    els.detail.setAttribute('d', det);
    // half-tone hatching between the light and the black shadow
    els.hatchStrip.setAttribute('d', A.cloth ? '' : strip(up, UP_PEAK, UP_BULGE, su, 0.6, 0.05) + strip(fo, FO_PEAK, FO_BULGE, sf, 0.6, 0.05));
    // anatomy (bare arms) or fabric folds (sleeves), inked as brush strokes
    let mus = '';
    if (A.cloth) {
      // zig-zag folds bunching at the elbow, a pull fold from the shoulder
      for (const [k, o0, o1] of [
        [0.72, 0.45, -0.1],
        [0.82, -0.4, 0.15],
        [0.9, 0.35, -0.25],
      ] as const)
        mus += taperD(at(up, k - 0.06, o0), at(up, k, (o0 + o1) / 2), at(up, k + 0.04, o1), 3.2);
      for (const [k, o0, o1] of [
        [0.12, -0.4, 0.2],
        [0.24, 0.35, -0.2],
      ] as const)
        mus += taperD(at(fo, k - 0.05, o0), at(fo, k, (o0 + o1) / 2), at(fo, k + 0.05, o1), 2.8);
      mus += taperD(at(up, 0.05, -0.2), at(up, 0.3, -0.05), at(up, 0.5, 0.1), 2.4);
    } else {
      // deltoid wrapping into the arm, biceps / triceps split, forearm flexor line
      if (this.look.male) {
        mus += taperD(at(up, 0.02, 0.45), at(up, 0.3, 0.1), at(up, 0.5, -0.45), 3.6);
        mus += taperD(at(up, 0.45, 0.05), at(up, 0.65, 0.12), at(up, 0.86, 0.05), 2.8);
        mus += taperD(at(fo, 0.05, -0.15), at(fo, 0.3, 0.05), at(fo, 0.62, 0.1), 2.8);
        mus += taperD(at(fo, 0.08, 0.3), at(fo, 0.22, 0.2), at(fo, 0.4, 0.28), 2);
      } else {
        // women: one soft deltoid line only, comics keep their limbs clean
        mus += taperD(at(up, 0.04, 0.4), at(up, 0.22, 0.2), at(up, 0.34, 0.05), 1.4);
      }
    }
    els.muscle.setAttribute('d', mus);
    els.detail.setAttribute('stroke-width', A.wraps ? '2.4' : '2');
    if (A.tattoo) {
      const t1 = at(up, 0.2, -0.5);
      const t2 = at(up, 0.35, 0.1);
      const t3 = at(up, 0.42, 0.5);
      const t4 = at(up, 0.45, -0.5);
      const t5 = at(up, 0.6, 0);
      const t6 = at(up, 0.66, 0.45);
      els.tattoo.setAttribute('d', taperD(t1, t2, t3, A.wu * 0.3) + taperD(t4, t5, t6, A.wu * 0.24));
    }
    if (A.band) els.band.setAttribute('d', quadBand(up, 0.3, 0.4));
    if (A.cuff) els.cuff.setAttribute('d', quadBand(fo, 0.86, 1));

    // hand
    const key = `${hand}|${prop ?? ''}`;
    if (key !== els.handKey) {
      els.handKey = key;
      els.hand.innerHTML = handArt(hand, A.hand, hand === 'prop' ? prop : null, this.look.gold);
    }
    const HS = this.look.male ? 1.55 : 1.2;
    const ang2 = (Math.atan2(df[1], df[0]) * 180) / Math.PI - 90;
    els.hand.setAttribute('transform', `translate(${f1(W[0])} ${f1(W[1])}) rotate(${f1(ang2)}) scale(${side < 0 ? -HS : HS} ${HS})`);

    function quadBand(s: ReturnType<typeof seg>, k0: number, k1: number): string {
      const a = at(s, k0, 0.5);
      const b = at(s, k1, 0.5);
      const c = at(s, k1, -0.5);
      const d = at(s, k0, -0.5);
      return `M${f1(a[0])},${f1(a[1])}L${f1(b[0])},${f1(b[1])}L${f1(c[0])},${f1(c[1])}L${f1(d[0])},${f1(d[1])}Z`;
    }
  }

  /** Point along the hand (fingertip side) in SVG units: `k` = distance past the wrist. */
  handPoint(side: 'a' | 'b', k = 30): P {
    const s = this.state[side];
    return [s.w[0] + s.dir[0] * k, s.w[1] + s.dir[1] * k];
  }

  /** SVG point → client pixels (uses the live CTM, so CSS transforms are honoured). */
  toClient(p: P): { x: number; y: number } | null {
    const m = this.el.getScreenCTM();
    if (!m) return null;
    const lean = this.body.transform.baseVal.consolidate()?.matrix;
    let x = p[0];
    let y = p[1];
    if (lean) {
      const nx = lean.a * x + lean.c * y + lean.e;
      const ny = lean.b * x + lean.d * y + lean.f;
      x = nx;
      y = ny;
    }
    return { x: m.a * x + m.c * y + m.e, y: m.b * x + m.d * y + m.f };
  }

  dispose(): void {
    this.el.remove();
  }
}

/* ───────────────────────── pose library ───────────────────────── */

const lerp = (a: number, b: number, k: number) => a + (b - a) * k;

export function mixPose(p: Pose, q: Pose, k: number): Pose {
  return {
    a: [lerp(p.a[0], q.a[0], k), lerp(p.a[1], q.a[1], k)],
    b: [lerp(p.b[0], q.b[0], k), lerp(p.b[1], q.b[1], k)],
    ra: lerp(p.ra ?? 1, q.ra ?? 1, k),
    rb: lerp(p.rb ?? 1, q.rb ?? 1, k),
    handA: k < 0.5 ? p.handA : q.handA,
    handB: k < 0.5 ? p.handB : q.handB,
    head: lerp(p.head ?? 0, q.head ?? 0, k),
    lean: lerp(p.lean ?? 0, q.lean ?? 0, k),
    face: k < 0.35 ? p.face : q.face,
  };
}

export type PoseName = 'idle' | 'allin' | 'win' | 'win2' | 'point' | 'shuffle' | 'deal' | 'reveal' | 'gasp' | 'announce' | 'celebrate' | 'wink';

const BASE: Record<PoseName, Pose> = {
  idle: { a: [12, -10], b: [12, -10], handA: 'relax', handB: 'relax', face: 'smirk' },
  allin: { a: [30, -118], b: [128, -12], handA: 'fist', handB: 'prop', face: 'shout', head: -4, lean: -2 },
  win: { a: [20, -104], b: [164, -6], handA: 'fist', handB: 'prop', face: 'grin', head: -5 },
  win2: { a: [146, -12], b: [146, -12], handA: 'fist', handB: 'prop', face: 'shout', head: 0 },
  point: { a: [12, -10], b: [62, 14], rb: 0.9, handA: 'relax', handB: 'point', face: 'smirk', head: 4 },
  shuffle: { a: [8, -96], b: [8, -96], handA: 'open', handB: 'prop', face: 'calm' },
  deal: { a: [8, -96], b: [80, 0], handA: 'open', handB: 'prop', face: 'smirk', head: 4 },
  reveal: { a: [8, -96], b: [58, -24], handA: 'open', handB: 'open', face: 'smirk', head: 5 },
  gasp: { a: [18, -168], ra: 0.5, b: [10, -96], handA: 'open', handB: 'prop', face: 'gasp', head: -3, lean: 1.5 },
  announce: { a: [8, -96], b: [104, -22], handA: 'open', handB: 'open', face: 'grin', head: 3 },
  celebrate: { a: [148, -40], b: [148, -40], handA: 'open', handB: 'open', face: 'grin', head: -3 },
  wink: { a: [8, -96], b: [26, -150], rb: 0.75, handA: 'open', handB: 'point', face: 'wink', head: 6 },
};

const OVERRIDES: Record<number, Partial<Record<PoseName, Pose>>> = {
  0: {
    idle: { a: [20, -122], b: [10, -6], handA: 'prop', handB: 'relax', face: 'smirk', head: 2 },
    allin: { a: [20, -122], b: [70, 2], rb: 0.85, handA: 'prop', handB: 'point', face: 'shout', head: -3, lean: -2 },
    win: { a: [20, -122], b: [162, -10], handA: 'prop', handB: 'prop', face: 'fury', head: -5 },
    win2: { a: [150, -30], b: [150, -30], handA: 'fist', handB: 'prop', face: 'shout' },
  },
  1: {
    idle: { a: [12, -10], b: [10, -6], handA: 'relax', handB: 'prop', face: 'calm' },
    allin: { a: [40, -84], b: [150, -24], handA: 'fist', handB: 'prop', face: 'shout', head: -5, lean: -3 },
    win: { a: [20, -100], b: [96, -4], handA: 'fist', handB: 'prop', face: 'fury', head: 4 },
    win2: { a: [148, -10], b: [168, -26], handA: 'fist', handB: 'prop', face: 'shout' },
  },
  2: {
    idle: { a: [12, -10], b: [18, -168], handA: 'relax', handB: 'prop', face: 'smirk', head: 4 },
    allin: { a: [22, -112], b: [124, -30], handA: 'fist', handB: 'prop', face: 'shout', head: -4 },
    win: { a: [40, -84], b: [156, 14], handA: 'relax', handB: 'prop', face: 'grin', head: -4 },
    win2: { a: [140, -10], b: [150, 10], handA: 'open', handB: 'prop', face: 'grin' },
  },
  3: {
    idle: { a: [24, -152], b: [24, -152], handA: 'prop', handB: 'prop', face: 'smirk' },
    allin: { a: [90, 0], b: [90, 0], handA: 'prop', handB: 'prop', face: 'shout' },
    win: { a: [150, -8], b: [62, -30], handA: 'prop', handB: 'prop', face: 'grin', head: 4 },
    win2: { a: [150, -8], b: [150, -8], handA: 'prop', handB: 'prop', face: 'shout' },
    point: { a: [24, -152], b: [70, 4], rb: 0.85, handA: 'prop', handB: 'prop', face: 'wink' },
  },
  4: {
    idle: { a: [40, -84], b: [16, -120], handA: 'relax', handB: 'prop', face: 'smirk', head: 4 },
    allin: { a: [40, -84], b: [100, -20], handA: 'relax', handB: 'prop', face: 'shout', head: -3 },
    win: { a: [40, -84], b: [156, -14], handA: 'relax', handB: 'prop', face: 'wink', head: 5 },
    win2: { a: [146, -30], b: [146, -12], handA: 'open', handB: 'prop', face: 'grin' },
  },
  99: {
    idle: { a: [8, -96], b: [8, -96], handA: 'open', handB: 'prop', face: 'smirk' },
    point: { a: [8, -96], b: [62, 14], rb: 0.9, handA: 'open', handB: 'point', face: 'wink', head: 4 },
  },
};

export function poseFor(id: number, name: PoseName): Pose {
  return OVERRIDES[id]?.[name] ?? BASE[name];
}
