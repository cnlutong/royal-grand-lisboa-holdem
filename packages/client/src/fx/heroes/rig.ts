import * as THREE from 'three';
import { type ToonOpts, outlineMaterial, spiritMaterial, toon } from './toon.js';

export const JOINTS = [
  'root',
  'hips',
  'spine',
  'chest',
  'neck',
  'head',
  'clavL',
  'clavR',
  'shoulderL',
  'shoulderR',
  'elbowL',
  'elbowR',
  'handL',
  'handR',
  'fingersL',
  'fingersR',
  'indexL',
  'indexR',
  'thumbL',
  'thumbR',
  'thighL',
  'thighR',
  'kneeL',
  'kneeR',
  'footL',
  'footR',
] as const;

export type JointName = (typeof JOINTS)[number];
/** Euler degrees [x, y, z]. Right-side joints are written mirrored (same sign as left) and flipped on apply. */
export type Pose = Partial<Record<JointName, [number, number, number]>> & { lift?: number };

export type Joints = Record<JointName, THREE.Object3D>;

const DEG = Math.PI / 180;

function isRight(j: JointName): boolean {
  return j.endsWith('R');
}

/** Interpolate (and extrapolate, for overshoot) between two poses. */
export function applyPose(joints: Joints, a: Pose, b: Pose, k: number): void {
  for (const j of JOINTS) {
    if (j === 'root') continue;
    const pa = a[j] ?? [0, 0, 0];
    const pb = b[j] ?? [0, 0, 0];
    const x = pa[0] + (pb[0] - pa[0]) * k;
    let y = pa[1] + (pb[1] - pa[1]) * k;
    let z = pa[2] + (pb[2] - pa[2]) * k;
    if (isRight(j)) {
      y = -y;
      z = -z;
    }
    joints[j].rotation.set(x * DEG, y * DEG, z * DEG);
  }
}

export interface Chain {
  joints: THREE.Object3D[];
  base: THREE.Euler[];
  amp: number;
  freq: number;
  phase: number;
  axis: 'x' | 'z' | 'xz';
  /** reaction to whip impulses */
  whip: number;
}

export type BuildMode = 'toon' | 'spirit';

export interface Follower {
  src: THREE.Object3D;
  dst: THREE.Object3D;
  k: number;
  /** +1 when a negative z rotation curls (left side), -1 for the right side */
  sgn: number;
}

/** Copy finger curl from driver joints to their sub-joints (curl direction only). */
export function updateFollowers(list: Follower[]): void {
  for (const f of list) {
    const curl = Math.max(0, -f.src.rotation.z * f.sgn);
    f.dst.rotation.z = -f.sgn * curl * f.k;
  }
}

/**
 * Small helper that attaches meshes to joints and automatically adds an
 * inverted-hull outline (toon mode) or swaps everything to the spirit
 * material (spirit mode).
 */
export class Builder {
  readonly materials = new Map<string, THREE.Material>();
  readonly spirit: THREE.ShaderMaterial | null;
  readonly outline: THREE.ShaderMaterial | null;
  readonly chains: Chain[] = [];
  /** finger sub-joints that copy (a fraction of) their driver's curl */
  readonly followers: Follower[] = [];

  readonly rimColor: string;

  constructor(
    readonly mode: BuildMode,
    spiritColor: string,
    outlineThick = 0.55,
  ) {
    this.rimColor = '#' + new THREE.Color(spiritColor).lerp(new THREE.Color('#fff4e6'), 0.55).getHexString();
    this.spirit = mode === 'spirit' ? spiritMaterial(spiritColor) : null;
    this.outline = mode === 'toon' ? outlineMaterial(outlineThick) : null;
  }

  mat(color: string, opts: Omit<ToonOpts, 'emissive'> & { emissive?: string } = {}): THREE.Material {
    if (this.spirit) return this.spirit;
    const { map, ...rest } = opts;
    const key = `${color}|${map?.uuid ?? ''}|${JSON.stringify(rest)}`;
    let m = this.materials.get(key);
    if (!m) {
      // anime two-tone by default; cool lilac shadows, screentone inside them
      m = toon(color, { rim: 0.3, rimColor: this.rimColor, flat: true, shadowTint: '#a89cbc', soft: 0.4, ...opts });
      this.materials.set(key, m);
    }
    return m;
  }

  /** Unlit material (eyes, gems). In spirit mode returns the spirit material. */
  basic(color: string, opacity = 1): THREE.Material {
    if (this.spirit) return this.spirit;
    const key = `basic|${color}|${opacity}`;
    let m = this.materials.get(key);
    if (!m) {
      m = new THREE.MeshBasicMaterial({ color: new THREE.Color(color), transparent: opacity < 1, opacity, depthWrite: opacity >= 1 });
      this.materials.set(key, m);
    }
    return m;
  }

  add(
    parent: THREE.Object3D,
    geo: THREE.BufferGeometry,
    material: THREE.Material,
    pos: [number, number, number] = [0, 0, 0],
    rot: [number, number, number] = [0, 0, 0],
    opts: { outline?: boolean; scale?: [number, number, number] } = {},
  ): THREE.Mesh {
    const mesh = new THREE.Mesh(geo, material);
    mesh.position.set(pos[0], pos[1], pos[2]);
    mesh.rotation.set(rot[0] * DEG, rot[1] * DEG, rot[2] * DEG);
    if (opts.scale) mesh.scale.set(opts.scale[0], opts.scale[1], opts.scale[2]);
    mesh.frustumCulled = false;
    parent.add(mesh);
    if (this.outline && opts.outline !== false) {
      const o = new THREE.Mesh(geo, this.outline);
      o.frustumCulled = false;
      o.renderOrder = -1;
      mesh.add(o);
    }
    return mesh;
  }

  /** A pivot joint (for chains / props) parented to `parent`. */
  pivot(parent: THREE.Object3D, pos: [number, number, number], rot: [number, number, number] = [0, 0, 0]): THREE.Object3D {
    const o = new THREE.Object3D();
    o.position.set(pos[0], pos[1], pos[2]);
    o.rotation.set(rot[0] * DEG, rot[1] * DEG, rot[2] * DEG);
    parent.add(o);
    return o;
  }

  /**
   * Build a hanging chain of segments (hair, coat tails, ribbons). Each
   * segment is created by `seg(i, joint)` and the next joint hangs at `-len`.
   */
  chain(
    parent: THREE.Object3D,
    pos: [number, number, number],
    rot: [number, number, number],
    count: number,
    len: number | ((i: number) => number),
    seg: (i: number, joint: THREE.Object3D) => void,
    motion: { amp: number; freq: number; phase?: number; axis?: 'x' | 'z' | 'xz'; whip?: number; bend?: number },
  ): THREE.Object3D[] {
    const joints: THREE.Object3D[] = [];
    let p = this.pivot(parent, pos, rot);
    for (let i = 0; i < count; i++) {
      joints.push(p);
      seg(i, p);
      if (i < count - 1) {
        const l = typeof len === 'number' ? len : len(i);
        p = this.pivot(p, [0, -l, 0], [motion.bend ?? 0, 0, 0]);
      }
    }
    this.chains.push({
      joints,
      base: joints.map((j) => j.rotation.clone()),
      amp: motion.amp,
      freq: motion.freq,
      phase: motion.phase ?? 0,
      axis: motion.axis ?? 'x',
      whip: motion.whip ?? 1,
    });
    return joints;
  }
}

/** Animate chains: idle sway + decaying whip impulse. */
export function updateChains(chains: Chain[], t: number, whip: number): void {
  for (const c of chains) {
    c.joints.forEach((j, i) => {
      const b = c.base[i];
      const k = (i + 1) / c.joints.length;
      const w = Math.sin(t * c.freq * 1.7 + c.phase - i * 0.9) * whip * c.whip * 0.6 * k;
      const s = Math.sin(t * c.freq + c.phase - i * 0.7) * c.amp * (0.4 + k);
      const v = s + w;
      if (c.axis === 'x') j.rotation.set(b.x + v, b.y, b.z);
      else if (c.axis === 'z') j.rotation.set(b.x, b.y, b.z + v);
      else j.rotation.set(b.x + v, b.y, b.z + v * 0.6);
    });
  }
}

/* ───────────────────────── geometry helpers ───────────────────────── */

/** Tapered limb hanging down from its joint: top radius r0 at y=0, bottom radius r1 at y=-len. */
export function limb(len: number, r0: number, r1: number, radial = 20, bulge = 0): THREE.BufferGeometry {
  const pts: THREE.Vector2[] = [];
  const n = 5;
  for (let i = 0; i <= n; i++) {
    const a = -Math.PI / 2 + (i / n) * (Math.PI / 2);
    pts.push(new THREE.Vector2(Math.max(0.0001, r1 * Math.cos(a)), -len + r1 * Math.sin(a)));
  }
  if (bulge > 0) {
    // muscle belly between the joints
    const m = 7;
    for (let i = 1; i < m; i++) {
      const t = i / m; // 0 bottom .. 1 top
      const r = r1 + (r0 - r1) * t + bulge * Math.sin(Math.PI * Math.pow(t, 0.8)) * (r0 + r1) * 0.5;
      pts.push(new THREE.Vector2(r, -len + len * t));
    }
  }
  for (let i = 1; i <= n; i++) {
    const a = (i / n) * (Math.PI / 2);
    pts.push(new THREE.Vector2(Math.max(0.0001, r0 * Math.cos(a)), r0 * Math.sin(a)));
  }
  return new THREE.LatheGeometry(pts, radial);
}

export function ellipsoid(rx: number, ry: number, rz: number, w = 30, h = 22): THREE.BufferGeometry {
  const g = new THREE.SphereGeometry(1, w, h);
  g.scale(rx, ry, rz);
  return g;
}

/** Flat tapered slab (coat tail / ribbon / hair strand) hanging down. */
export function slab(len: number, w0: number, w1: number, thick: number): THREE.BufferGeometry {
  const g = new THREE.BoxGeometry(1, len, thick, 1, 3, 1);
  const p = g.attributes.position as THREE.BufferAttribute;
  for (let i = 0; i < p.count; i++) {
    const y = p.getY(i); // -len/2..len/2
    const k = (len / 2 - y) / len; // 0 top .. 1 bottom
    const w = w0 + (w1 - w0) * k;
    p.setX(i, p.getX(i) * w);
  }
  g.translate(0, -len / 2, 0);
  g.computeVertexNormals();
  return g;
}

/** Spike / cone pointing along +y with its base at the origin. */
export function spike(r: number, h: number, radial = 6): THREE.BufferGeometry {
  const g = new THREE.ConeGeometry(r, h, radial);
  g.translate(0, h / 2, 0);
  return g;
}
