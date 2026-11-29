import * as THREE from 'three';

/**
 * Strand-based hair: strands are "combed" across an ellipsoidal scalp by a
 * flow field, then skinned as tapered ribbons with an elliptical section.
 * Everything lives in head-joint local space.
 */

export interface Scalp {
  c: THREE.Vector3;
  r: THREE.Vector3;
}

/** Point on the scalp. az: 0 = front (+z), +90° = character's left (+x). el: elevation (deg). */
export function scalpPoint(s: Scalp, azDeg: number, elDeg: number): THREE.Vector3 {
  const az = (azDeg * Math.PI) / 180;
  const el = (elDeg * Math.PI) / 180;
  return new THREE.Vector3(s.c.x + s.r.x * Math.sin(az) * Math.cos(el), s.c.y + s.r.y * Math.sin(el), s.c.z + s.r.z * Math.cos(az) * Math.cos(el));
}

function project(s: Scalp, p: THREE.Vector3): THREE.Vector3 {
  const q = p.clone().sub(s.c);
  const k = Math.sqrt((q.x / s.r.x) ** 2 + (q.y / s.r.y) ** 2 + (q.z / s.r.z) ** 2) || 1;
  return q.divideScalar(k).add(s.c);
}

function scalpNormal(s: Scalp, p: THREE.Vector3): THREE.Vector3 {
  const q = p.clone().sub(s.c);
  return new THREE.Vector3(q.x / s.r.x ** 2, q.y / s.r.y ** 2, q.z / s.r.z ** 2).normalize();
}

export interface CombOpts {
  steps: number;
  step: number;
  /** flow direction at a point (need not be tangent) */
  flow: (p: THREE.Vector3, k: number) => THREE.Vector3;
  /** offset above the scalp along the strand (k: 0..1) */
  lift?: (k: number) => number;
  /** once the strand drops below this y it leaves the scalp and falls freely */
  freeBelow?: number;
  /** free-fall direction (default straight down) */
  fall?: (p: THREE.Vector3, k: number) => THREE.Vector3;
}

/** Walk a strand over the scalp from `start`. */
export function comb(s: Scalp, start: THREE.Vector3, o: CombOpts): THREE.Vector3[] {
  const pts: THREE.Vector3[] = [];
  let p = project(s, start);
  let free = false;
  let lastOff = new THREE.Vector3();
  for (let i = 0; i <= o.steps; i++) {
    const k = i / o.steps;
    if (!free) {
      const n = scalpNormal(s, p);
      const off = n.clone().multiplyScalar(o.lift ? o.lift(k) : 0.004);
      lastOff = off;
      pts.push(p.clone().add(off));
      if (o.freeBelow !== undefined && p.y < o.freeBelow) {
        free = true;
        p = p.clone().add(off);
        continue;
      }
      const d = o.flow(p, k);
      d.sub(n.clone().multiplyScalar(d.dot(n)));
      if (d.lengthSq() < 1e-8) d.set(0, -1, 0);
      p = project(s, p.clone().add(d.normalize().multiplyScalar(o.step)));
    } else {
      const d = (o.fall ? o.fall(p, k) : new THREE.Vector3(0, -1, 0)).normalize().multiplyScalar(o.step);
      p = p.clone().add(d);
      pts.push(p.clone());
    }
  }
  void lastOff;
  return pts;
}

export interface StrandOpts {
  width: number;
  /** thickness as a fraction of width */
  flat?: number;
  radial?: number;
  /** samples along the strand */
  seg?: number;
  /** width profile; default swells then tapers to a point */
  profile?: (t: number) => number;
  /** reference point the "outside" of the strand faces away from */
  center: THREE.Vector3;
}

const defaultProfile = (t: number) => (t < 0.12 ? 0.6 + (t / 0.12) * 0.4 : Math.max(0.04, 1 - Math.pow((t - 0.12) / 0.88, 1.6)));

/** Skin a strand path as a tapered elliptical ribbon. */
export function strandGeometry(path: THREE.Vector3[], o: StrandOpts): THREE.BufferGeometry {
  const curve = new THREE.CatmullRomCurve3(path, false, 'centripetal');
  const seg = o.seg ?? Math.max(8, path.length * 2);
  const radial = o.radial ?? 7;
  const flat = o.flat ?? 0.42;
  const profile = o.profile ?? defaultProfile;
  const pos: number[] = [];
  const uv: number[] = [];
  const idx: number[] = [];
  const side = new THREE.Vector3();
  const up = new THREE.Vector3();
  for (let i = 0; i <= seg; i++) {
    const t = i / seg;
    const p = curve.getPointAt(t);
    const T = curve.getTangentAt(t).normalize();
    const out = p.clone().sub(o.center).normalize();
    side.crossVectors(T, out);
    if (side.lengthSq() < 1e-6) side.set(1, 0, 0);
    side.normalize();
    up.crossVectors(side, T).normalize();
    const w = o.width * profile(t);
    const th = w * flat;
    for (let j = 0; j < radial; j++) {
      const a = (j / radial) * Math.PI * 2;
      // slightly lens-shaped section: fuller on the outside
      const ca = Math.cos(a);
      const sa = Math.sin(a);
      const bulge = sa > 0 ? 1 : 0.6;
      pos.push(p.x + side.x * ca * w + up.x * sa * th * bulge, p.y + side.y * ca * w + up.y * sa * th * bulge, p.z + side.z * ca * w + up.z * sa * th * bulge);
      uv.push(t, j / radial);
    }
  }
  for (let i = 0; i < seg; i++) {
    for (let j = 0; j < radial; j++) {
      const a = i * radial + j;
      const b = i * radial + ((j + 1) % radial);
      const c = (i + 1) * radial + j;
      const d = (i + 1) * radial + ((j + 1) % radial);
      idx.push(a, c, b, b, c, d);
    }
  }
  // cap the root
  const base = pos.length / 3;
  const p0 = curve.getPointAt(0);
  pos.push(p0.x, p0.y, p0.z);
  uv.push(0, 0);
  for (let j = 0; j < radial; j++) idx.push(base, j, (j + 1) % radial);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

/**
 * Hair cap: the scalp ellipsoid minus everything below a hairline.
 * hairline(azDeg) returns the minimum elevation (deg) that is covered.
 */
export function hairCap(s: Scalp, hairline: (azDeg: number) => number): THREE.BufferGeometry {
  // grid in (azimuth, t): t=0 sits exactly on the hairline, t=1 at the crown → smooth edge
  const NA = 96;
  const NT = 22;
  const pos: number[] = [];
  const nor: number[] = [];
  const idx: number[] = [];
  for (let i = 0; i <= NA; i++) {
    const az = -180 + (360 * i) / NA;
    const e0 = hairline(az);
    for (let j = 0; j <= NT; j++) {
      const t = j / NT;
      const el = e0 + (89.5 - e0) * (1 - (1 - t) * (1 - t));
      const p = scalpPoint(s, az, el);
      const n = scalpNormal(s, p);
      pos.push(p.x, p.y, p.z);
      nor.push(n.x, n.y, n.z);
    }
  }
  for (let i = 0; i < NA; i++) {
    for (let j = 0; j < NT; j++) {
      const a = i * (NT + 1) + j;
      const b = (i + 1) * (NT + 1) + j;
      idx.push(a, b, a + 1, b, b + 1, a + 1);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setIndex(idx);
  return g;
}

/** Merge many strand geometries into one (fewer draw calls). */
export function mergeStrands(list: THREE.BufferGeometry[]): THREE.BufferGeometry {
  let vCount = 0;
  let iCount = 0;
  for (const g of list) {
    vCount += g.attributes.position.count;
    iCount += g.index ? g.index.count : 0;
  }
  const pos = new Float32Array(vCount * 3);
  const nor = new Float32Array(vCount * 3);
  const uv = new Float32Array(vCount * 2);
  const idx = new Uint32Array(iCount);
  let vo = 0;
  let io = 0;
  for (const g of list) {
    const p = g.attributes.position.array as Float32Array;
    const n = g.attributes.normal.array as Float32Array;
    const u = g.attributes.uv.array as Float32Array;
    pos.set(p, vo * 3);
    nor.set(n, vo * 3);
    uv.set(u, vo * 2);
    const ix = g.index!.array;
    for (let i = 0; i < ix.length; i++) idx[io + i] = ix[i] + vo;
    vo += g.attributes.position.count;
    io += ix.length;
    g.dispose();
  }
  const out = new THREE.BufferGeometry();
  out.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  out.setAttribute('normal', new THREE.BufferAttribute(nor, 3));
  out.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  out.setIndex(new THREE.BufferAttribute(idx, 1));
  return out;
}
