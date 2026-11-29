import * as THREE from 'three';
import { mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

/**
 * Sculpted heads for the gekiga-style characters: one continuous mesh with
 * real facial structure (sockets, brow ridge, nose, cheekbones, lips, jaw),
 * a hand-painted face texture projected from the front and separate painted
 * eye decals so blinks / winks still work.
 *
 * All coordinates are in the head joint's local space (metres, +z = facing).
 */

export interface HeadSpec {
  female: boolean;
  /** 0 soft … 1 square jaw */
  jaw?: number;
  /** 0 young … 1 weathered */
  age?: number;
  nose?: number;
  lips?: number;
  width?: number;
  /** brow ridge strength */
  brow?: number;
}

export interface Landmarks {
  rx: number;
  ry: number;
  rz: number;
  /** head centre (chin sits at y≈0) */
  c: THREE.Vector3;
  eyeX: number;
  eyeY: number;
  browY: number;
  noseTop: number;
  noseTipY: number;
  noseBaseY: number;
  mouthY: number;
  chinY: number;
}

/** women: the lower face is compressed (shorter, softer jaw) */
const LOWER_F = 0.86;
const LOWER_M = 0.93;

export function landmarks(spec: HeadSpec): Landmarks {
  const f = spec.female;
  const rx = (f ? 0.068 : 0.075) * (spec.width ?? 1);
  const ry = f ? 0.106 : 0.112;
  const rz = f ? 0.089 : 0.095;
  if (f) {
    return {
      rx,
      ry,
      rz,
      c: new THREE.Vector3(0, ry * LOWER_F, 0.004),
      eyeX: 0.0288,
      eyeY: -0.002,
      browY: 0.019,
      noseTop: 0.001,
      noseTipY: -0.029,
      noseBaseY: -0.035,
      mouthY: -0.0535,
      chinY: -0.084,
    };
  }
  const m = LOWER_M;
  return {
    rx,
    ry,
    rz,
    c: new THREE.Vector3(0, ry * m, 0.004),
    eyeX: 0.031,
    eyeY: 0.004,
    browY: 0.0175,
    noseTop: 0.006,
    noseTipY: -0.035 * m,
    noseBaseY: -0.043 * m,
    mouthY: -0.065 * m,
    chinY: -0.1 * m,
  };
}

const smooth = (a: number, b: number, x: number) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};
const G = (x: number, y: number, cx: number, cy: number, sx: number, sy: number) => Math.exp(-(((x - cx) / sx) ** 2) - ((y - cy) / sy) ** 2);

/** Build the sculpted head geometry (planar face UVs; back of head maps to plain skin). */
export function sculptHead(spec: HeadSpec, L = landmarks(spec)): THREE.BufferGeometry {
  const f = spec.female;
  const { rx, ry, rz } = L;
  const jaw = spec.jaw ?? 0.6;
  const age = spec.age ?? 0;
  const nose = spec.nose ?? 1;
  const lips = spec.lips ?? 1;
  const browK = spec.brow ?? 1;
  let g: THREE.BufferGeometry = new THREE.SphereGeometry(1, 150, 110);
  g.deleteAttribute('normal');
  g.deleteAttribute('uv');
  g = mergeVertices(g);
  const P = g.attributes.position as THREE.BufferAttribute;
  const uv = new Float32Array(P.count * 2);
  for (let i = 0; i < P.count; i++) {
    const dx = P.getX(i);
    const dy = P.getY(i);
    const dz = P.getZ(i);
    let x = dx * rx;
    const y0 = dy * ry * (dy < 0 ? (f ? LOWER_F : LOWER_M) : 1);
    let z = dz * rz;
    // jaw: square & wide for men, tapering V-line for women
    if (f) x *= 1 - 0.16 * smooth(-0.1, -0.85, dy) - 0.05 * smooth(0.1, -0.4, dy) - 0.22 * smooth(-0.55, -1, dy);
    else x *= 1 + 0.17 * jaw * Math.exp(-(((dy + 0.62) / 0.24) ** 2));
    // lower back of the skull tucks into the neck, occiput bulges
    if (z < 0) {
      z *= 1 - 0.4 * smooth(-0.12, -0.95, dy);
      z *= 1 + 0.07 * Math.exp(-(((dy - 0.2) / 0.35) ** 2));
    } else {
      // the forehead slopes back a little; the jaw sits behind the face plane
      z *= 1 - 0.05 * smooth(0.35, 0.95, dy);
      z *= 1 - 0.08 * smooth(-0.55, -1, dy) * (1 - Math.abs(dx));
    }
    const y = y0;
    const ax = Math.abs(x);
    const wf = smooth(0.2, 0.62, dz);
    const ws = smooth(-0.15, 0.4, dz);
    let fz = 0;
    // eye sockets + brow ridge + glabella
    fz -= (f ? 0.003 : 0.0075) * G(ax, y, L.eyeX, L.eyeY + 0.002, f ? 0.02 : 0.018, 0.0105);
    fz += (f ? 0.0018 : 0.005) * browK * G(ax, y, L.eyeX - 0.002, L.browY + 0.004, 0.025, 0.0085);
    fz += 0.0032 * G(x, y, 0, L.browY, 0.011, 0.012);
    // nose: bridge → tip, bulb, nostril wings
    {
      const t = Math.min(1, Math.max(0, (L.noseTop - y) / (L.noseTop - L.noseTipY)));
      let nh = (0.0012 + (f ? 0.0078 : 0.0125) * Math.pow(t, f ? 2.2 : 1.5)) * nose;
      if (y < L.noseTipY) nh *= Math.exp(-(((y - L.noseTipY) / 0.0068) ** 2));
      if (y > L.noseTop) nh *= Math.exp(-(((y - L.noseTop) / 0.01) ** 2));
      const sx = (f ? 0.0048 : 0.006) + (f ? 0.0036 : 0.0045) * t;
      fz += nh * Math.exp(-((x / sx) ** 2));
      fz += (f ? 0.0014 : 0.0024) * nose * G(x, y, 0, L.noseTipY + 0.002, 0.007, 0.006);
      fz += (f ? 0.0008 : 0.0038) * G(ax, y, f ? 0.0085 : 0.011, L.noseBaseY + 0.004, 0.005, 0.005);
    }
    // mouth: muzzle, lips, mouth line, mentolabial dip, chin
    fz += (f ? 0.0045 : 0.0065) * G(x, y, 0, L.mouthY + 0.006, 0.024, f ? 0.018 : 0.022);
    fz += (f ? 0.001 : 0.0014) * lips * G(x, y, 0, L.mouthY + 0.0042, f ? 0.0115 : 0.0125, 0.0036);
    fz += (f ? 0.0013 : 0.0016) * lips * G(x, y, 0, L.mouthY - 0.0058, f ? 0.0098 : 0.0105, 0.0042);
    fz -= (f ? 0.0008 : 0.0014) * G(x, y, 0, L.mouthY, f ? 0.0118 : 0.0128, 0.0012);
    fz -= 0.0022 * G(x, y, 0, L.mouthY - 0.0155, 0.012, 0.004);
    fz += (f ? 0.0038 : 0.0062) * G(x, y, 0, L.chinY + 0.009, f ? 0.012 : 0.016, 0.012);
    // radial: cheekbones, hollow cheeks, temples
    let fr = 0;
    fr += (f ? 0.0018 : 0.005) * G(ax, y, 0.047, L.eyeY - 0.019, f ? 0.02 : 0.016, 0.013);
    if (!f) fr -= (0.0018 + 0.0032 * age) * G(ax, y, 0.047, L.mouthY + 0.014, 0.013, 0.016);
    fr -= 0.0028 * G(ax, y, 0.066, L.browY + 0.012, 0.01, 0.018);
    z += fz * wf;
    const len = Math.hypot(dx, dy, dz) || 1;
    x += (dx / len) * fr * ws;
    z += (dz / len) * fr * ws;
    const yy = y + (dy / len) * fr * ws * 0.3;
    P.setXYZ(i, x + L.c.x, yy + L.c.y, z + L.c.z);
    if (dz > -0.12) {
      uv[i * 2] = 0.5 + x / 0.2;
      uv[i * 2 + 1] = 0.5 + yy / 0.24;
    } else {
      uv[i * 2] = 0.5;
      uv[i * 2 + 1] = 0.985;
    }
  }
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  g.computeVertexNormals();
  // anime normal editing: blend face normals toward the smooth base ellipsoid so the
  // cel terminator falls as one clean shape instead of blotches around nose & mouth
  const N = g.attributes.normal as THREE.BufferAttribute;
  const n = new THREE.Vector3();
  const e = new THREE.Vector3();
  for (let i = 0; i < N.count; i++) {
    const x = P.getX(i) - L.c.x;
    const y = P.getY(i) - L.c.y;
    const z = P.getZ(i) - L.c.z;
    e.set(x / (rx * rx), y / (ry * ry), z / (rz * rz)).normalize();
    n.fromBufferAttribute(N, i);
    const w = (f ? 0.86 : 0.94) * smooth(-0.2, 0.35, e.z);
    n.lerp(e, w).normalize();
    N.setXYZ(i, n.x, n.y, n.z);
  }
  return g;
}

/** Ray-probe the sculpted surface straight from the front at (x, y) (head-centre relative). */
export function makeProbe(geo: THREE.BufferGeometry, L: Landmarks): (x: number, y: number) => { p: THREE.Vector3; n: THREE.Vector3 } {
  const mesh = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ side: THREE.DoubleSide }));
  mesh.updateMatrixWorld(true);
  const rc = new THREE.Raycaster();
  return (x, y) => {
    rc.set(new THREE.Vector3(L.c.x + x, L.c.y + y, L.c.z + 0.5), new THREE.Vector3(0, 0, -1));
    const hit = rc.intersectObject(mesh, false)[0];
    if (!hit) return { p: new THREE.Vector3(L.c.x + x, L.c.y + y, L.c.z + L.rz), n: new THREE.Vector3(0, 0, 1) };
    const n = hit.face ? hit.face.normal.clone() : new THREE.Vector3(0, 0, 1);
    return { p: hit.point.clone(), n };
  };
}

/* ───────────────────────── painted face ───────────────────────── */

export interface FaceLook {
  skin: string;
  brow: string;
  browStyle: 'angry' | 'arched' | 'straight';
  browThick?: number;
  /** female lip colour; men get a tinted skin mouth */
  lips?: string;
  shadow?: string;
  stubble?: number;
  age?: number;
  scar?: boolean;
  blush?: number;
  smirk?: boolean;
  mole?: [number, number];
}

const texCache = new Map<string, THREE.CanvasTexture>();

function canvasTex(key: string, w: number, h: number, draw: (g: CanvasRenderingContext2D) => void): THREE.CanvasTexture {
  const hit = texCache.get(key);
  if (hit) return hit;
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  draw(c.getContext('2d')!);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  texCache.set(key, t);
  return t;
}

export function isFaceTexture(t: THREE.Texture): boolean {
  for (const v of texCache.values()) if (v === t) return true;
  return false;
}

function rng(seed: number): () => number {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13;
    s ^= s >>> 17;
    s ^= s << 5;
    return ((s >>> 0) % 100000) / 100000;
  };
}

function mix(a: string, b: string, k: number): string {
  return '#' + new THREE.Color(a).lerp(new THREE.Color(b), k).getHexString();
}

export function faceTexture(key: string, spec: HeadSpec, look: FaceLook, L = landmarks(spec)): THREE.CanvasTexture {
  const S = 1024;
  return canvasTex(`face|${key}`, S, S, (g) => {
    const X = (x: number) => S / 2 + (x / 0.2) * S;
    const Y = (y: number) => S / 2 - (y / 0.24) * S;
    const M = S / 0.2; // px per metre (x)
    const f = spec.female;
    const r = rng(key.length * 977 + 13);
    g.fillStyle = look.skin;
    g.fillRect(0, 0, S, S);
    const radial = (x: number, y: number, rad: number, col: string, a: number) => {
      const grd = g.createRadialGradient(X(x), Y(y), 0, X(x), Y(y), rad * M);
      grd.addColorStop(0, col.replace('A', String(a)));
      grd.addColorStop(1, col.replace('A', '0'));
      g.fillStyle = grd;
      g.fillRect(X(x) - rad * M, Y(y) - rad * M, rad * M * 2, rad * M * 2);
    };
    // warm modelling: cheeks, nose tip, ears; cool shading in the sockets
    for (const s of [1, -1]) {
      radial(0.046 * s, L.eyeY - 0.026, 0.026, f ? 'rgba(232,96,96,A)' : 'rgba(190,80,60,A)', (look.blush ?? (f ? 0.32 : 0.12)) * 1);
      if (!f) radial(L.eyeX * s, L.eyeY + 0.004, 0.02, 'rgba(70,30,40,A)', 0.34);
      if (look.shadow) {
        g.save();
        g.translate(X((L.eyeX + 0.003) * s), Y(L.eyeY + 0.0065));
        g.scale(1.9, 1);
        const rad = 0.0075 * M;
        const grd = g.createRadialGradient(0, 0, 0, 0, 0, rad);
        grd.addColorStop(0, hexA(look.shadow).replace('A', '0.5'));
        grd.addColorStop(1, hexA(look.shadow).replace('A', '0'));
        g.fillStyle = grd;
        g.fillRect(-rad, -rad, rad * 2, rad * 2);
        g.restore();
      }
    }
    radial(0, L.noseTipY, 0.01, 'rgba(210,90,80,A)', 0.16);
    if (f) {
      // anime nose: one small shadow wedge on the shaded side of the tip
      g.fillStyle = 'rgba(190,96,96,.55)';
      g.beginPath();
      g.moveTo(X(-0.0012), Y(L.noseTipY + 0.009));
      g.quadraticCurveTo(X(-0.0055), Y(L.noseTipY + 0.001), X(-0.004), Y(L.noseBaseY + 0.0012));
      g.quadraticCurveTo(X(-0.0018), Y(L.noseBaseY + 0.0024), X(-0.0012), Y(L.noseTipY + 0.009));
      g.fill();
      g.fillStyle = 'rgba(255,250,245,.3)';
      g.beginPath();
      g.ellipse(X(0.0014), Y(L.noseTipY + 0.0016), 0.0009 * M, 0.0006 * M, 0, 0, Math.PI * 2);
      g.fill();
      // blush hatching
      for (const s of [1, -1]) {
        g.strokeStyle = 'rgba(225,90,100,.35)';
        g.lineWidth = 0.0007 * M;
        g.lineCap = 'round';
        for (let i = 0; i < 4; i++) {
          const cx = (0.04 + i * 0.0045) * s;
          g.beginPath();
          g.moveTo(X(cx), Y(L.eyeY - 0.021));
          g.lineTo(X(cx - 0.003 * s), Y(L.eyeY - 0.028));
          g.stroke();
        }
      }
    }
    // stubble: flat bluish anime tone over the jaw and upper lip
    if (look.stubble) {
      g.save();
      g.fillStyle = `rgba(70,80,110,${0.1 * look.stubble})`;
      g.beginPath();
      g.moveTo(X(-0.05), Y(L.mouthY + 0.004));
      g.quadraticCurveTo(X(-0.036), Y(L.chinY - 0.006), X(0), Y(L.chinY - 0.008));
      g.quadraticCurveTo(X(0.036), Y(L.chinY - 0.006), X(0.05), Y(L.mouthY + 0.004));
      g.quadraticCurveTo(X(0.03), Y(L.mouthY - 0.004), X(0.016), Y(L.noseBaseY - 0.003));
      g.lineTo(X(-0.016), Y(L.noseBaseY - 0.003));
      g.quadraticCurveTo(X(-0.03), Y(L.mouthY - 0.004), X(-0.05), Y(L.mouthY + 0.004));
      g.fill();
      g.restore();
    }
    // brows: hair-by-hair strokes along a shaped curve
    const browPts = (s: number) => {
      const st = look.browStyle;
      const inner: [number, number] = st === 'angry' ? [0.011, L.browY - 0.003] : [0.012, L.browY - 0.001];
      const peak: [number, number] = st === 'arched' ? [0.04, L.browY + 0.009] : st === 'angry' ? [0.037, L.browY + 0.008] : [0.038, L.browY + 0.004];
      const outer: [number, number] = st === 'arched' ? [0.057, L.browY + 0.002] : [0.059, L.browY + 0.003];
      return { inner: [inner[0] * s, inner[1]], peak: [peak[0] * s, peak[1]], outer: [outer[0] * s, outer[1]] } as const;
    };
    for (const s of [1, -1]) {
      const b = browPts(s);
      const thick = (look.browThick ?? (f ? 0.7 : 1)) * (f ? 0.0044 : 0.0068);
      const pt = (t: number, off: number) => {
        const u = 1 - t;
        const bx = u * u * b.inner[0] + 2 * u * t * b.peak[0] + t * t * b.outer[0];
        const by = u * u * b.inner[1] + 2 * u * t * b.peak[1] + t * t * b.outer[1];
        return [X(bx), Y(by + off * thick * (1 - t * 0.8) * (t < 0.12 ? 0.6 + t * 3.3 : 1))] as const;
      };
      const grd = g.createLinearGradient(X(b.inner[0]), 0, X(b.outer[0]), 0);
      grd.addColorStop(0, hexA(look.brow).replace('A', f ? '0.55' : '0.75'));
      grd.addColorStop(0.3, hexA(look.brow).replace('A', '1'));
      grd.addColorStop(1, hexA(look.brow).replace('A', '1'));
      g.fillStyle = grd;
      g.beginPath();
      for (let i = 0; i <= 24; i++) {
        const [x, y] = pt(i / 24, 0.5);
        if (i === 0) g.moveTo(x, y);
        else g.lineTo(x, y);
      }
      for (let i = 24; i >= 0; i--) {
        const [x, y] = pt(i / 24, -0.5);
        g.lineTo(x, y);
      }
      g.closePath();
      g.fill();
    }
    for (const s of [1, -1]) {
      const b = browPts(s);
      const thick = (look.browThick ?? (f ? 0.6 : 1)) * 0.0062;
      const n = 0;
      for (let i = 0; i < n; i++) {
        const t = r();
        const u = 1 - t;
        const bx = u * u * b.inner[0] + 2 * u * t * b.peak[0] + t * t * b.outer[0];
        const by = u * u * b.inner[1] + 2 * u * t * b.peak[1] + t * t * b.outer[1];
        const w = thick * (1 - t * 0.68);
        const oy = (r() - 0.5) * w;
        const ang = (t < 0.25 ? 1.25 : 0.35 + (1 - t) * 0.3) * s;
        const len = (0.003 + r() * 0.0025) * M;
        g.strokeStyle = look.brow;
        g.globalAlpha = f ? 0.2 + r() * 0.3 : 0.35 + r() * 0.55;
        g.lineWidth = f ? 1.3 : 1.8;
        g.beginPath();
        g.moveTo(X(bx), Y(by + oy));
        g.lineTo(X(bx) + Math.cos(ang) * len * s, Y(by + oy) - Math.abs(Math.sin(ang)) * len);
        g.stroke();
      }
      g.globalAlpha = 1;
    }
    // nose: nostrils, a single gekiga shadow line, tip contour
    g.lineCap = 'round';
    for (const s of [1, -1]) {
      if (f) continue;
      g.fillStyle = 'rgba(90,34,30,.5)';
      g.beginPath();
      g.ellipse(X(0.0055 * s), Y(L.noseBaseY + 0.0016), 0.0022 * M, 0.0009 * M, 0.3 * s, 0, Math.PI * 2);
      g.fill();
      continue;
      g.strokeStyle = 'rgba(80,30,28,.55)';
      g.lineWidth = 2.2;
      g.beginPath();
      g.arc(X((f ? 0.0095 : 0.011) * s), Y(L.noseBaseY + 0.004), (f ? 0.0045 : 0.0055) * M, s > 0 ? -0.2 : Math.PI - 1.6, s > 0 ? 1.6 : Math.PI + 0.2);
      g.stroke();
    }
    g.strokeStyle = f ? 'rgba(0,0,0,0)' : 'rgba(80,30,28,.5)';
    g.lineWidth = 2.4;
    g.beginPath();
    g.moveTo(X(-0.0075), Y(L.noseTop - 0.006));
    g.quadraticCurveTo(X(-0.009), Y((L.noseTop + L.noseTipY) / 2), X(-0.0085), Y(L.noseTipY + 0.004));
    g.stroke();
    // nasolabial folds & age lines
    const age = look.age ?? 0;
    for (const s of f || age < 0.4 ? [] : [1, -1]) {
      g.strokeStyle = `rgba(90,36,30,${0.12 + age * 0.25})`;
      g.lineWidth = 2 + age * 1.5;
      g.beginPath();
      g.moveTo(X(0.0145 * s), Y(L.noseBaseY + 0.001));
      g.quadraticCurveTo(X(0.022 * s), Y(L.mouthY + 0.008), X(0.021 * s), Y(L.mouthY + 0.002));
      g.stroke();
      if (!f) {
        // under-eye bag line
        g.strokeStyle = `rgba(90,36,30,${0.2 + age * 0.25})`;
        g.lineWidth = 1.8;
        g.beginPath();
        g.moveTo(X(0.02 * s), Y(L.eyeY - 0.0105));
        g.quadraticCurveTo(X(0.033 * s), Y(L.eyeY - 0.014), X(0.046 * s), Y(L.eyeY - 0.008));
        g.stroke();
      }
      if (age > 0.9) {
        for (let k = 0; k < 3; k++) {
          g.strokeStyle = `rgba(90,36,30,${0.25 * age})`;
          g.lineWidth = 1.4;
          g.beginPath();
          g.moveTo(X(0.05 * s), Y(L.eyeY + 0.002 - k * 0.003));
          g.lineTo(X(0.059 * s), Y(L.eyeY + 0.004 - k * 0.0055));
          g.stroke();
        }
      }
    }
    if (age > 0.9) {
      for (let k = 0; k < 2; k++) {
        g.strokeStyle = `rgba(90,36,30,${0.22 * age})`;
        g.lineWidth = 1.6;
        g.beginPath();
        g.moveTo(X(-0.03), Y(L.browY + 0.02 + k * 0.007));
        g.quadraticCurveTo(X(0), Y(L.browY + 0.023 + k * 0.007), X(0.03), Y(L.browY + 0.02 + k * 0.007));
        g.stroke();
      }
      // frown lines between the brows
      for (const s of [1, -1]) {
        g.beginPath();
        g.moveTo(X(0.0035 * s), Y(L.browY + 0.008));
        g.lineTo(X(0.0055 * s), Y(L.browY - 0.006));
        g.stroke();
      }
    }
    // mouth
    const my = L.mouthY;
    const smirk = look.smirk ? 1 : 0;
    if (look.lips) {
      const lw = f ? 0.0108 : 0.0118;
      g.fillStyle = look.lips;
      g.beginPath();
      g.moveTo(X(-lw), Y(my - 0.0002));
      g.bezierCurveTo(X(-0.008), Y(my + 0.0035), X(-0.004), Y(my + 0.0062), X(0), Y(my + 0.0042));
      g.bezierCurveTo(X(0.004), Y(my + 0.0062), X(0.008), Y(my + 0.0035), X(lw), Y(my + 0.0002 + smirk * 0.0018));
      g.bezierCurveTo(X(0.007), Y(my - 0.0072), X(-0.007), Y(my - 0.0076), X(-lw), Y(my - 0.0002));
      g.fill();
      // gloss
      const grd = g.createRadialGradient(X(0.002), Y(my - 0.004), 0, X(0.002), Y(my - 0.004), 0.006 * M);
      grd.addColorStop(0, 'rgba(255,255,255,.55)');
      grd.addColorStop(1, 'rgba(255,255,255,0)');
      g.fillStyle = grd;
      g.fillRect(X(-0.008), Y(my - 0.001), 0.016 * M, 0.008 * M);
      g.strokeStyle = mix(look.lips, '#1a0004', 0.6);
      g.lineWidth = 2.6;
    } else {
      // lower-lip shadow + subtle tint
      g.fillStyle = 'rgba(150,60,55,.28)';
      g.beginPath();
      g.ellipse(X(0), Y(my - 0.0045), 0.0095 * M, 0.0032 * M, 0, 0, Math.PI * 2);
      g.fill();
      g.strokeStyle = 'rgba(60,20,20,.5)';
      g.lineWidth = 1.6;
      g.beginPath();
      g.moveTo(X(-0.007), Y(my - 0.0098));
      g.quadraticCurveTo(X(0), Y(my - 0.0108), X(0.007), Y(my - 0.0098));
      g.stroke();
      g.strokeStyle = '#3a1210';
      g.lineWidth = 3.4;
    }
    g.beginPath();
    g.moveTo(X(-0.0125), Y(my - 0.0004 - (f ? 0 : 0.0012)));
    g.bezierCurveTo(X(-0.005), Y(my + 0.0006), X(0.005), Y(my + 0.0003), X(0.0125), Y(my - 0.0004 + smirk * 0.0035 - (f ? 0 : 0.0012)));
    g.stroke();
    if (smirk) {
      g.lineWidth = 2;
      g.beginPath();
      g.moveTo(X(0.0125), Y(my + 0.0031));
      g.lineTo(X(0.0145), Y(my + 0.0048));
      g.stroke();
    }
    // chin cleft hint for men
    if (!f) {
      g.strokeStyle = 'rgba(90,36,30,.22)';
      g.lineWidth = 2;
      g.beginPath();
      g.moveTo(X(0), Y(L.chinY + 0.014));
      g.lineTo(X(0), Y(L.chinY + 0.006));
      g.stroke();
    }
    if (look.scar) {
      // old blade scar across the left brow and cheek
      const pts: Array<[number, number]> = [
        [0.024, L.browY + 0.03],
        [0.034, L.browY + 0.004],
        [0.041, L.eyeY - 0.016],
        [0.046, L.eyeY - 0.034],
      ];
      g.strokeStyle = 'rgba(120,30,40,.55)';
      g.lineWidth = 9;
      g.beginPath();
      g.moveTo(X(pts[0][0]), Y(pts[0][1]));
      for (const p of pts.slice(1)) g.lineTo(X(p[0]), Y(p[1]));
      g.stroke();
      g.strokeStyle = 'rgba(240,190,180,.85)';
      g.lineWidth = 3.5;
      g.stroke();
      for (let i = 0; i < 6; i++) {
        const t = (i + 0.5) / 6;
        const x = 0.024 + 0.022 * t;
        const y = L.browY + 0.03 - t * (L.browY + 0.03 - (L.eyeY - 0.034));
        g.strokeStyle = 'rgba(120,30,40,.6)';
        g.lineWidth = 2;
        g.beginPath();
        g.moveTo(X(x - 0.003), Y(y - 0.001));
        g.lineTo(X(x + 0.003), Y(y + 0.001));
        g.stroke();
      }
    }
    if (look.mole) {
      g.fillStyle = '#2a0e0c';
      g.beginPath();
      g.arc(X(look.mole[0]), Y(look.mole[1]), 3.2, 0, Math.PI * 2);
      g.fill();
    }
  });
}

function hexA(hex: string): string {
  const c = new THREE.Color(hex);
  return `rgba(${Math.round(c.r * 255)},${Math.round(c.g * 255)},${Math.round(c.b * 255)},A)`;
}

/* ───────────────────────── painted eyes ───────────────────────── */

export const EYE_W = 0.036;
export const EYE_H = 0.02;

export interface EyeLook {
  female: boolean;
  iris: string;
  /** iris radius multiplier */
  irisSize?: number;
  liner?: boolean;
  /** heavy, narrowed killer gaze */
  narrow?: number;
  lashes?: boolean;
}

export function eyeTexture(key: string, o: EyeLook): THREE.CanvasTexture {
  const W = 512;
  const H = Math.round((W * EYE_H) / EYE_W);
  return canvasTex(`eye|${key}`, W, H, (g) => {
    const M = W / EYE_W;
    const X = (x: number) => W / 2 + x * M;
    const Y = (y: number) => H / 2 - y * M;
    const f = o.female;
    const n = o.narrow ?? 0;
    const inner: [number, number] = [-0.0122, -0.0006];
    const outer: [number, number] = [0.0128, f ? 0.0026 : 0.0012];
    const up = (f ? 0.0068 : 0.006) * (1 - n * 0.3);
    const lo = f ? 0.0042 : 0.0036;
    const almond = () => {
      g.beginPath();
      g.moveTo(X(inner[0]), Y(inner[1]));
      g.bezierCurveTo(X(-0.0075), Y(up - 0.0004), X(0.0045), Y(up + 0.0014), X(outer[0]), Y(outer[1]));
      g.bezierCurveTo(X(0.0065), Y(-lo), X(-0.006), Y(-lo), X(inner[0]), Y(inner[1]));
      g.closePath();
    };
    g.save();
    almond();
    g.clip();
    // sclera: clean white with a cool shadow under the upper lid
    const sg = g.createLinearGradient(0, Y(up), 0, Y(-lo));
    sg.addColorStop(0, '#a9a3c0');
    sg.addColorStop(0.3, '#eceaf4');
    sg.addColorStop(1, '#ffffff');
    g.fillStyle = sg;
    g.fillRect(0, 0, W, H);
    // anime iris: tall oval, dark crown, bright lower crescent
    const ir = (f ? 0.0068 : 0.0052) * (o.irisSize ?? 1);
    const iry = ir * (f ? 1.2 : 1.1);
    const ix = X(0.0004);
    const iy = Y(-0.0002);
    const c = new THREE.Color(o.iris);
    const hex = (k: THREE.Color) => '#' + k.getHexString();
    const ig = g.createLinearGradient(0, iy - iry * M, 0, iy + iry * M);
    ig.addColorStop(0, hex(c.clone().multiplyScalar(0.22)));
    ig.addColorStop(0.45, hex(c.clone().multiplyScalar(0.75)));
    ig.addColorStop(0.8, hex(c.clone().lerp(new THREE.Color('#ffd9a0'), 0.3)));
    ig.addColorStop(1, hex(c.clone().lerp(new THREE.Color('#fff0c8'), 0.55)));
    g.fillStyle = ig;
    g.beginPath();
    g.ellipse(ix, iy, ir * M, iry * M, 0, 0, Math.PI * 2);
    g.fill();
    g.strokeStyle = hex(c.clone().multiplyScalar(0.18));
    g.lineWidth = 0.00055 * M;
    g.stroke();
    // lower crescent shine
    g.fillStyle = hex(c.clone().lerp(new THREE.Color('#ffffff'), 0.45));
    g.globalAlpha = 0.65;
    g.beginPath();
    g.ellipse(ix, iy + iry * M * 0.45, ir * M * 0.62, iry * M * 0.32, 0, 0, Math.PI);
    g.fill();
    g.globalAlpha = 1;
    // pupil
    g.fillStyle = hex(c.clone().multiplyScalar(0.08));
    g.beginPath();
    g.ellipse(ix, iy - iry * M * 0.05, ir * M * 0.4, iry * M * 0.44, 0, 0, Math.PI * 2);
    g.fill();
    // shadow cast by the lashes over the top of the eye
    const lg = g.createLinearGradient(0, Y(up), 0, Y(up - 0.0035));
    lg.addColorStop(0, 'rgba(30,10,30,.55)');
    lg.addColorStop(1, 'rgba(30,10,30,0)');
    g.fillStyle = lg;
    g.fillRect(0, 0, W, H);
    // highlights
    g.fillStyle = '#ffffff';
    g.beginPath();
    g.ellipse(ix + ir * M * 0.32, iy - iry * M * 0.36, ir * M * 0.3, iry * M * 0.24, -0.4, 0, Math.PI * 2);
    g.fill();
    g.beginPath();
    g.arc(ix - ir * M * 0.42, iy + iry * M * 0.36, ir * M * 0.12, 0, Math.PI * 2);
    g.fill();
    // caruncle
    g.fillStyle = 'rgba(214,120,120,.85)';
    g.beginPath();
    g.ellipse(X(inner[0] + 0.0014), Y(inner[1]), 0.0014 * M, 0.001 * M, 0, 0, Math.PI * 2);
    g.fill();
    g.restore();

    g.lineCap = 'round';
    g.lineJoin = 'round';
    // crease / double lid
    g.strokeStyle = f ? 'rgba(80,30,34,.55)' : 'rgba(60,24,24,.7)';
    g.lineWidth = f ? 2.4 : 3.2 + n * 2;
    g.beginPath();
    g.moveTo(X(-0.0095), Y(up * 0.55 + 0.0024));
    g.bezierCurveTo(X(-0.004), Y(up + 0.0034), X(0.006), Y(up + 0.0036), X(0.0125), Y(outer[1] + 0.0036));
    g.stroke();
    // upper lid: one solid tapered anime stroke, clumped lashes + wing for women
    const lashW = (f ? 0.0021 : 0.0017 + n * 0.0004) * M;
    const c1: [number, number] = [-0.0075, up - 0.0006];
    const c2: [number, number] = [0.0045, up + 0.0012];
    const bez = (t: number): [number, number] => {
      const u = 1 - t;
      return [
        u * u * u * inner[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t * t * t * outer[0],
        u * u * u * inner[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t * t * t * outer[1],
      ];
    };
    const top: Array<[number, number]> = [];
    const bot: Array<[number, number]> = [];
    const STEPS = 40;
    for (let i = 0; i <= STEPS; i++) {
      const t = i / STEPS;
      const [x, y] = bez(t);
      const [x2, y2] = bez(Math.min(1, t + 0.01));
      const [x1, y1] = bez(Math.max(0, t - 0.01));
      let nx = -(y2 - y1);
      let ny = x2 - x1;
      const nl = Math.hypot(nx, ny) || 1;
      nx /= nl;
      ny /= nl;
      if (ny < 0) {
        nx = -nx;
        ny = -ny;
      }
      const w = (lashW / M) * (0.25 + 0.75 * Math.min(1, t / 0.45)) * (f ? 1 : 0.9 + 0.2 * t);
      top.push([x + nx * w, y + ny * w]);
      bot.push([x - nx * w * 0.2, y - ny * w * 0.2]);
    }
    g.fillStyle = '#0c0408';
    g.beginPath();
    g.moveTo(X(top[0][0]), Y(top[0][1]));
    for (const p of top) g.lineTo(X(p[0]), Y(p[1]));
    if (o.liner || f) {
      // wing / flick past the outer corner
      const [ox, oy] = top[top.length - 1];
      g.lineTo(X(ox + (f ? 0.0046 : 0.0022)), Y(oy + (f ? 0.0018 : 0.0004)));
      g.lineTo(X(outer[0] + 0.0008), Y(outer[1] - 0.0004));
    }
    for (let i = bot.length - 1; i >= 0; i--) g.lineTo(X(bot[i][0]), Y(bot[i][1]));
    g.closePath();
    g.fill();
    if (o.lashes) {
      // three clumped lash spikes on the outer half
      for (const [t, len, ang] of [
        [0.62, 0.0022, 0.6],
        [0.78, 0.0028, 0.35],
        [0.92, 0.0032, 0.15],
      ] as const) {
        const [bx, by] = top[Math.round(t * STEPS)];
        g.beginPath();
        g.moveTo(X(bx - 0.0012), Y(by - 0.0004));
        g.quadraticCurveTo(X(bx + len * 0.35), Y(by + len * 0.5), X(bx + Math.cos(ang) * len), Y(by + Math.sin(ang + 0.6) * len));
        g.lineTo(X(bx + 0.0009), Y(by - 0.0004));
        g.closePath();
        g.fill();
      }
    }
    // lower lid
    g.strokeStyle = f ? 'rgba(50,16,22,.75)' : 'rgba(60,22,22,.55)';
    g.lineWidth = f ? 2.6 : 2;
    g.beginPath();
    g.moveTo(X(-0.004), Y(-lo + 0.0002));
    g.bezierCurveTo(X(0.002), Y(-lo - 0.0004), X(0.008), Y(-lo + 0.0006), X(outer[0] - 0.0004), Y(outer[1] - 0.0004));
    g.stroke();
  });
}

/** Curved eye decal geometry (front-facing, bends back toward the outer edge). */
export function eyeGeometry(): THREE.BufferGeometry {
  const g = new THREE.PlaneGeometry(EYE_W, EYE_H, 14, 6);
  const p = g.attributes.position as THREE.BufferAttribute;
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i);
    p.setZ(i, -x * x * 7 - Math.max(0, x) * 0.04);
  }
  g.computeVertexNormals();
  return g;
}
