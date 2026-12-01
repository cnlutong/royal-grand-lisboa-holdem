import * as THREE from 'three';
import { type EyeLook, type FaceLook, type HeadSpec, type Landmarks, eyeGeometry, eyeTexture, faceTexture, landmarks, makeProbe, sculptHead } from './face.js';
import { type Scalp, comb, hairCap, mergeStrands, scalpPoint, strandGeometry } from './hair.js';
import { type Builder, type Joints, ellipsoid } from './rig.js';
import { glowSprite } from './toon.js';

export interface HeadCtx {
  b: Builder;
  /** skin colours (body parts get the same anime skin ramp) */
  skins: Set<string>;
  skinFemale?: boolean;
  glows: THREE.Sprite[];
  eyes: THREE.Mesh[];
}

export interface HeadOpts {
  key: string;
  spec: HeadSpec;
  look: FaceLook;
  eye: EyeLook;
  /** opaque sunglasses instead of visible eyes */
  glasses?: boolean;
  /** eye-flare colour */
  flare?: string;
}

export interface HeadOut {
  L: Landmarks;
  probe: (x: number, y: number) => { p: THREE.Vector3; n: THREE.Vector3 };
  scalp: Scalp;
  /** ear-lobe positions [left, right] */
  lobes: [THREE.Vector3, THREE.Vector3];
}

const SIDES: Array<1 | -1> = [1, -1];

/** Anime skin: crisp terminator; each light only reaches its own side. */
export function skinRamp(female: boolean): [number, number, number] {
  return female ? [0.06, 0.33, 0.37] : [0.06, 0.34, 0.39];
}

/** Warm anime shadow tone (multiplies the skin colour). */
export function skinShadow(female: boolean): string {
  return female ? '#e6b4b0' : '#d8a39a';
}

/** Constant skin-tinted lift so the shadow side stays clean and luminous. */
export function skinLift(skin: string, female: boolean): string {
  return '#' + new THREE.Color(skin).multiplyScalar(female ? 0.2 : 0.16).getHexString();
}
const DEG = Math.PI / 180;

export function buildHead(c: HeadCtx, J: Joints, o: HeadOpts): HeadOut {
  const { b } = c;
  const L = landmarks(o.spec);
  const geo = sculptHead(o.spec, L);
  c.skins.add(new THREE.Color(o.look.skin).getHexString());
  c.skinFemale = o.spec.female;
  const probe = makeProbe(geo, L);
  const toonMode = b.mode === 'toon';
  const skinMat = toonMode
    ? b.mat('#ffffff', { map: faceTexture(o.key, o.spec, o.look, L), soft: 1, rim: 0.22, ramp: skinRamp(o.spec.female), flat: true, shadowTint: skinShadow(o.spec.female) })
    : b.mat('#ffffff');
  b.add(J.head, geo, skinMat);

  // ears
  const earMat = b.mat(o.look.skin, { soft: 1, rim: 0.22, ramp: skinRamp(o.spec.female), flat: true, shadowTint: skinShadow(o.spec.female) });
  const earIn = b.mat('#' + new THREE.Color(o.look.skin).multiplyScalar(0.72).getHexString(), { soft: 0.8 });
  const lobes: THREE.Vector3[] = [];
  for (const s of SIDES) {
    const ex = s * (L.rx * (o.spec.female ? 0.98 : 1.02) + 0.002);
    const ey = L.c.y - 0.012;
    const ez = L.c.z - 0.012;
    const ear = b.add(J.head, ellipsoid(0.0075, o.spec.female ? 0.026 : 0.03, o.spec.female ? 0.016 : 0.018, 20, 16), earMat, [ex, ey, ez], [0, s * 22, s * -6]);
    b.add(ear, ellipsoid(0.003, 0.016, 0.009, 14, 10), earIn, [s * 0.0055, 0.002, 0.002], [0, 0, 0], { outline: false });
    lobes.push(new THREE.Vector3(ex + s * 0.002, ey - (o.spec.female ? 0.024 : 0.027), ez + 0.004));
  }

  const flare = o.flare ?? '#ffffff';
  if (!o.glasses) {
    const tex = toonMode ? eyeTexture(o.key, o.eye) : null;
    let mat: THREE.Material;
    if (tex) {
      const key = `eye|${o.key}`;
      mat = b.materials.get(key) ?? new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -4 });
      b.materials.set(key, mat);
    } else {
      mat = b.mat('#ffffff');
    }
    const eg = eyeGeometry();
    for (const s of SIDES) {
      const pr = probe(L.eyeX * s, L.eyeY);
      const e = b.add(J.head, eg, mat, [pr.p.x, pr.p.y, pr.p.z + 0.0016], [0, 0, 0], { outline: false });
      const yaw = Math.max(-0.5, Math.min(0.5, Math.atan2(pr.n.x, pr.n.z))) * 0.8;
      const pitch = -Math.asin(Math.max(-0.5, Math.min(0.5, pr.n.y))) * 0.6;
      e.rotation.set(pitch, yaw, 0, 'YXZ');
      const ex = o.spec.female ? 1.66 : 1.4;
      const ey = o.spec.female ? 1.92 : 1.42;
      e.scale.set(s < 0 ? -ex : ex, ey, 1);
      e.userData.baseScale = [e.scale.x, ey];
      e.renderOrder = 5;
      c.eyes.push(e);
      if (toonMode) {
        const g = glowSprite(flare, 0.03, 0.35);
        g.position.set(pr.p.x + s * 0.002, pr.p.y + 0.001, pr.p.z + 0.008);
        J.head.add(g);
        c.glows.push(g);
      }
    }
  } else {
    // wrap-around black shades
    const lensMat = toonMode ? b.mat('#07070c', { gloss: 1.2, shin: 90, rim: 0.5 }) : b.mat('#000');
    const frame = b.mat('#101014', { gloss: 0.8, shin: 80 });
    for (const s of SIDES) {
      const pr = probe((L.eyeX + 0.002) * s, L.eyeY + 0.001);
      const lens = b.add(J.head, ellipsoid(0.0175, 0.0115, 0.004, 24, 14), lensMat, [pr.p.x, pr.p.y, pr.p.z + 0.011], [0, s * 14, s * -4]);
      lens.renderOrder = 6;
      c.eyes.push(lens);
      // temple arm: from the lens' outer edge back to just above the ear
      const a = new THREE.Vector3(pr.p.x + s * 0.017, pr.p.y + 0.003, pr.p.z + 0.004);
      const e = new THREE.Vector3(s * (L.rx + 0.003), L.c.y + L.eyeY + 0.006, L.c.z - 0.03);
      const len = a.distanceTo(e);
      const arm = b.add(J.head, new THREE.BoxGeometry(0.0028, 0.0035, len), frame, [(a.x + e.x) / 2, (a.y + e.y) / 2, (a.z + e.z) / 2], [0, 0, 0], { outline: false });
      arm.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), e.clone().sub(a).normalize());
      if (toonMode) {
        const g = glowSprite('#ffffff', 0.04, 0.6);
        g.position.set(pr.p.x + s * 0.008, pr.p.y + 0.005, pr.p.z + 0.02);
        J.head.add(g);
        c.glows.push(g);
      }
    }
    const br = probe(0, L.eyeY + 0.004);
    b.add(J.head, new THREE.BoxGeometry(0.016, 0.004, 0.004), frame, [0, br.p.y, br.p.z + 0.008], [0, 0, 0], { outline: false });
  }

  const scalp: Scalp = {
    c: L.c.clone().add(new THREE.Vector3(0, 0.004, -0.005)),
    r: new THREE.Vector3(L.rx * 1.075, L.ry * 1.035, L.rz * 1.085),
  };
  return { L, probe, scalp, lobes: lobes as [THREE.Vector3, THREE.Vector3] };
}

/* ───────────────────────── hair ───────────────────────── */

/** Piecewise-linear hairline elevation (deg) by |azimuth| (deg). */
export function hairlineFn(pts: Array<[number, number]>): (az: number) => number {
  return (az) => {
    const a = Math.abs(az);
    for (let i = 1; i < pts.length; i++) {
      if (a <= pts[i][0]) {
        const [a0, e0] = pts[i - 1];
        const [a1, e1] = pts[i];
        return e0 + ((a - a0) / (a1 - a0)) * (e1 - e0);
      }
    }
    return pts[pts.length - 1][1];
  };
}

function rand(seed: number): () => number {
  let s = seed;
  return () => {
    s = (s * 16807) % 2147483647;
    return (s - 1) / 2147483646;
  };
}

export interface HairMats {
  base: THREE.Material;
  strand: THREE.Material;
  accent?: THREE.Material;
}

export function hairMaterials(b: Builder, color: string, sheen: string, accent?: string): HairMats {
  // anime hair: flat two-tone with a crisp, wide highlight band
  const shade = { shadowTint: '#5e5668', soft: 0.6 };
  return {
    base: b.mat('#' + new THREE.Color(color).multiplyScalar(0.8).getHexString(), { ...shade, rim: 0.1 }),
    strand: b.mat(color, { gloss: 0.6, shin: 22, spec: sheen, rim: 0.16, ...shade }),
    accent: accent ? b.mat(accent, { gloss: 0.6, shin: 22, spec: '#ffffff', rim: 0.16, ...shade }) : undefined,
  };
}

/** 龙哥: heavy slicked-back pompadour with a silver streak. */
export function slickBack(b: Builder, J: Joints, h: HeadOut, m: HairMats): void {
  const s = h.scalp;
  const hl = hairlineFn([
    [0, 37],
    [30, 34],
    [50, 24],
    [70, 14],
    [95, 12],
    [118, -6],
    [150, -30],
    [180, -40],
  ]);
  b.add(J.head, hairCap(s, (az) => hl(az) + 1), m.base);
  const r = rand(11);
  const main: THREE.BufferGeometry[] = [];
  const streak: THREE.BufferGeometry[] = [];
  const back = (p: THREE.Vector3) => new THREE.Vector3(-(p.x - s.c.x) * 0.15, -0.32, -1);
  const rows: Array<{ el: number; az: [number, number]; n: number; lift: number; w: number }> = [
    { el: 0, az: [-64, 64], n: 19, lift: 0.016, w: 0.0105 },
    { el: 10, az: [-80, 80], n: 17, lift: 0.01, w: 0.012 },
    { el: 24, az: [-70, 70], n: 13, lift: 0.007, w: 0.013 },
    { el: 44, az: [-50, 50], n: 7, lift: 0.005, w: 0.014 },
  ];
  for (const row of rows) {
    for (let i = 0; i < row.n; i++) {
      const az = row.az[0] + ((row.az[1] - row.az[0]) * i) / (row.n - 1) + (r() - 0.5) * 3;
      const el = hl(az) + 1.5 + row.el;
      const start = scalpPoint(s, az, el);
      const front = Math.cos((az * Math.PI) / 180);
      const pts = comb(s, start, {
        steps: 14,
        step: 0.0175 + r() * 0.002,
        flow: back,
        lift: (k) => 0.003 + row.lift * Math.exp(-k * 4.5) * (0.6 + 0.4 * front) + 0.002 * (1 - k),
      });
      const geo = strandGeometry(pts, { width: row.w * (0.85 + r() * 0.3), flat: 0.45, center: s.c });
      (az > 38 && az < 62 && row.el <= 10 ? streak : main).push(geo);
    }
  }
  // short sides swept back above the ears
  for (const side of [1, -1]) {
    for (let i = 0; i < 6; i++) {
      const az = side * (78 + i * 7);
      const start = scalpPoint(s, az, hl(az) + 3 + (i % 2) * 6);
      const pts = comb(s, start, { steps: 7, step: 0.016, flow: () => new THREE.Vector3(0, 0.1, -1), lift: () => 0.0028 });
      main.push(strandGeometry(pts, { width: 0.011, flat: 0.4, center: s.c }));
    }
  }
  b.add(J.head, mergeStrands(main), m.strand);
  if (streak.length) b.add(J.head, mergeStrands(streak), m.accent ?? m.strand);
}

/** 刃: choppy wolf-cut falling over the brow, buzzed sides. */
export function wolfCut(b: Builder, J: Joints, h: HeadOut, m: HairMats): void {
  const s = h.scalp;
  const hl = hairlineFn([
    [0, 36],
    [40, 30],
    [70, 16],
    [95, 14],
    [120, -6],
    [180, -38],
  ]);
  b.add(J.head, hairCap(s, (az) => hl(az)), m.base);
  const r = rand(7);
  const crown = scalpPoint(s, 180, 62);
  const list: THREE.BufferGeometry[] = [];
  const N = 34;
  for (let i = 0; i < N; i++) {
    // golden-angle spread over the top of the head
    const a = i * 137.5;
    const rr = Math.sqrt((i + 0.5) / N);
    const az = ((a % 360) + 360) % 360 - 180;
    const el = 78 - rr * 52;
    const start = scalpPoint(s, az, el);
    const front = Math.cos((az * Math.PI) / 180);
    const noise = new THREE.Vector3((r() - 0.5) * 0.6, 0, (r() - 0.5) * 0.6);
    const steps = 7 + Math.round(r() * 5) + (front > 0.3 ? 2 : 0);
    const pts = comb(s, start, {
      steps,
      step: 0.0145,
      flow: (p) => p.clone().sub(crown).setY(-0.02).normalize().add(noise).add(new THREE.Vector3(0, -0.35, 0)),
      lift: (k) => 0.004 + 0.009 * Math.sin(Math.PI * Math.min(1, k * 1.2)) * (0.6 + r() * 0.4),
    });
    // keep bangs above the shades
    const cut = pts.filter((p) => p.y > h.L.c.y + h.L.browY + 0.002 || p.z < h.L.c.z);
    if (cut.length < 3) continue;
    list.push(strandGeometry(cut, { width: 0.017 + r() * 0.006, flat: 0.34, center: s.c, profile: (t) => (t < 0.1 ? 0.7 + t * 3 : Math.max(0.03, 1 - Math.pow((t - 0.1) / 0.9, 1.1))) }));
  }
  b.add(J.head, mergeStrands(list), m.strand);
}

/** Strands combed from the hairline toward a gather point (bun / ponytail). */
export function gathered(b: Builder, J: Joints, h: HeadOut, m: HairMats, gather: THREE.Vector3, opts: { hairline: Array<[number, number]>; rows?: number; seed?: number; fringe?: 'left' | 'none' }): void {
  const s = h.scalp;
  const hl = hairlineFn(opts.hairline);
  b.add(J.head, hairCap(s, (az) => hl(az)), m.base);
  const r = rand(opts.seed ?? 3);
  const list: THREE.BufferGeometry[] = [];
  const rows = opts.rows ?? 3;
  for (let row = 0; row < rows; row++) {
    const n = 26 - row * 5;
    for (let i = 0; i < n; i++) {
      const az = -170 + (340 * (i + (row % 2) * 0.5)) / n;
      const el = hl(az) + 1 + row * 11;
      const start = scalpPoint(s, az, el);
      const dist = start.distanceTo(gather);
      const steps = Math.max(4, Math.round(dist / 0.016));
      const pts = comb(s, start, {
        steps,
        step: dist / steps,
        flow: (p) => gather.clone().sub(p),
        lift: (k) => 0.0024 + 0.0015 * Math.sin(Math.PI * k),
      });
      list.push(strandGeometry(pts, { width: 0.016 + r() * 0.003, flat: 0.22, center: s.c, profile: (t) => 0.8 + 0.2 * Math.sin(Math.PI * t) - t * 0.35 }));
    }
  }
  if (opts.fringe === 'left') {
    // side-swept fringe from a right parting, across the forehead to the left temple
    for (let i = 0; i < 9; i++) {
      const start = scalpPoint(s, -26 + i * 3, 52 - i * 1.5);
      const pts = comb(s, start, {
        steps: 9 + (i % 3),
        step: 0.0155,
        flow: (p, k) => new THREE.Vector3(1, -0.55 - k * 1.2, 0.15 - (p.z < s.c.z ? 0.4 : 0)),
        lift: (k) => 0.006 + 0.008 * Math.sin(Math.PI * k),
      });
      list.push(strandGeometry(pts, { width: 0.012 + r() * 0.004, flat: 0.42, center: s.c }));
    }
  }
  b.add(J.head, mergeStrands(list), m.strand);
}

/** Long flowing locks with a side part: scalp layer only (the falling part is chained). */
export function sidePart(b: Builder, J: Joints, h: HeadOut, m: HairMats): void {
  const s = h.scalp;
  const hl = hairlineFn([
    [0, 34],
    [40, 30],
    [70, 18],
    [95, 14],
    [130, -10],
    [180, -30],
  ]);
  b.add(J.head, hairCap(s, (az) => hl(az)), m.base);
  const r = rand(5);
  const list: THREE.BufferGeometry[] = [];
  const partAz = 28;
  for (let i = 0; i < 34; i++) {
    const el = 30 + (i % 17) * 3.4;
    const toLeft = i < 17;
    const az = partAz + (toLeft ? 2 : -2) + (180 - partAz) * ((el - 30) / 58) * 0.0;
    const start = scalpPoint(s, az + (r() - 0.5) * 4, el + (i >= 17 ? 1.7 : 0));
    const dir = toLeft ? 1 : -1;
    const pts = comb(s, start, {
      steps: 13,
      step: 0.016,
      flow: (p, k) => new THREE.Vector3(dir * (1 - k * 0.6), -0.4 - k * 1.6, -0.15 - (p.z < s.c.z ? 0.3 : 0)),
      lift: (k) => 0.004 + (toLeft ? 0.004 : 0.012) * Math.sin(Math.PI * Math.min(1, k * 1.4)),
    });
    list.push(strandGeometry(pts, { width: 0.014 + r() * 0.004, flat: 0.4, center: s.c, profile: (t) => 0.8 + 0.2 * Math.sin(Math.PI * t) - t * 0.2 }));
  }
  // crown → back
  for (let i = 0; i < 16; i++) {
    const az = 50 + i * 16;
    const start = scalpPoint(s, az, 66 - (i % 3) * 6);
    const pts = comb(s, start, { steps: 11, step: 0.017, flow: (p) => new THREE.Vector3((p.x - s.c.x) * 2, -1, -0.6), lift: () => 0.004 });
    list.push(strandGeometry(pts, { width: 0.016, flat: 0.4, center: s.c, profile: () => 1 }));
  }
  b.add(J.head, mergeStrands(list), m.strand);
}

/** A fluffy clump of a few tapered tubes hanging down -y (for chained locks / ponytails). */
export function clumpGeometry(len: number, width: number, seed: number, wave = 0): THREE.BufferGeometry {
  const r = rand(seed);
  const parts: THREE.BufferGeometry[] = [];
  const n = 4;
  for (let i = 0; i < n; i++) {
    const ox = (r() - 0.5) * width * 0.9;
    const oz = (r() - 0.5) * width * 0.5;
    const pts: THREE.Vector3[] = [];
    for (let k = 0; k <= 4; k++) {
      const t = k / 4;
      pts.push(new THREE.Vector3(ox * (1 - t * 0.4) + Math.sin(t * Math.PI + i) * wave, 0.01 - t * (len + 0.02), oz * (1 - t * 0.3)));
    }
    parts.push(
      strandGeometry(pts, {
        width: width * (0.42 + r() * 0.2),
        flat: 0.55,
        radial: 7,
        seg: 8,
        center: new THREE.Vector3(ox, 0, -1),
        profile: (t) => 1 - t * 0.25,
      }),
    );
  }
  return mergeStrands(parts);
}

export { DEG };
