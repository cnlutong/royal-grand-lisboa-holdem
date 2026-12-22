import * as THREE from 'three';
import { sfx } from '../../audio/sfxKit.js';
import type { HeroModel } from './models.js';
import { billTexture, cardBackTexture, cardFaceTexture, chipTexture, inkTigerTexture, scaleTexture, wingTexture } from './textures.js';
import { glowSprite, glowTexture, outlineMaterial, toon } from './toon.js';

/* Signature abilities. Each owns its meshes / DOM bits, is driven by
 * `update(t)` (seconds since ability start) and frees everything in dispose(). */

export interface AbilityCtx {
  scene: THREE.Scene;
  camera: THREE.PerspectiveCamera;
  hero: HeroModel;
  tier: 1 | 2 | 3 | 4;
  kind: 'allin' | 'win' | 'dealer';
  /** particle quantity factor (quality / reduced motion) */
  q: number;
  /** ability window in seconds */
  dur: number;
  /** visual variant (0 = original choreography), see abilityVariants() */
  variant: number;
  overlay: HTMLElement;
  /** screen side of the hero: -1 left, 1 right, 0 centre */
  side: -1 | 0 | 1;
  shake(strength: 1 | 2): void;
  flash(color: string, ms?: number): void;
  invert(frames: number): void;
  split(angleDeg: number): void;
  project(v: THREE.Vector3): { x: number; y: number };
  sfx(text: string, x: number, y: number, size: number, rot: number, color: string): void;
}

export interface Ability {
  update(t: number, dt: number): void;
  dispose(): void;
}

const rand = (a: number, b: number) => a + Math.random() * (b - a);
const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const easeOutCubic = (x: number) => 1 - Math.pow(1 - x, 3);
const easeInOut = (x: number) => (x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2);
const tmpObj = new THREE.Object3D();
const tmpV = new THREE.Vector3();
const tmpV2 = new THREE.Vector3();
const tmpQ = new THREE.Quaternion();
const UP = new THREE.Vector3(0, 1, 0);

function count(ctx: AbilityCtx, base: [number, number, number, number, number]): number {
  const n = ctx.kind !== 'win' ? base[0] : base[ctx.tier];
  return Math.max(2, Math.round(n * ctx.q));
}

function glowPlaneMat(color: string, opacity = 1): THREE.MeshBasicMaterial {
  return new THREE.MeshBasicMaterial({
    map: glowTexture(),
    color: new THREE.Color(color),
    transparent: true,
    opacity,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
    side: THREE.DoubleSide,
  });
}

/** Point in front of the camera, spread across the frame (sx, sy in -1..1). */
export function cameraPoint(cam: THREE.PerspectiveCamera, dist: number, sx: number, sy: number, out: THREE.Vector3): THREE.Vector3 {
  const dir = new THREE.Vector3(0, 0, -1).applyQuaternion(cam.quaternion);
  const right = new THREE.Vector3(1, 0, 0).applyQuaternion(cam.quaternion);
  const up = new THREE.Vector3(0, 1, 0).applyQuaternion(cam.quaternion);
  const h = Math.tan(((cam.fov / 2) * Math.PI) / 180) * dist;
  return out
    .copy(cam.position)
    .addScaledVector(dir, dist)
    .addScaledVector(right, sx * h * cam.aspect)
    .addScaledVector(up, sy * h);
}

function svgEl<K extends keyof SVGElementTagNameMap>(tag: K, attrs: Record<string, string | number>): SVGElementTagNameMap[K] {
  const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, String(v));
  return el;
}

function hide(m: THREE.InstancedMesh, i: number): void {
  tmpObj.position.set(0, -99, 0);
  tmpObj.scale.setScalar(0);
  tmpObj.updateMatrix();
  m.setMatrixAt(i, tmpObj.matrix);
}

/** Camera-plane basis (right, up) for screen-aligned bursts. */
function camBasis(cam: THREE.Camera, right: THREE.Vector3, up: THREE.Vector3): void {
  right.set(1, 0, 0).applyQuaternion(cam.quaternion);
  up.set(0, 1, 0).applyQuaternion(cam.quaternion);
}

/** Screen-space centre of the hero's half of the frame (cameraPoint units). */
function heroHalf(side: -1 | 0 | 1): { cx: number; cy: number; x0: number; x1: number } {
  if (side === 0) return { cx: 0, cy: 0.42, x0: -0.85, x1: 0.85 };
  return side < 0 ? { cx: -0.42, cy: 0, x0: -0.95, x1: 0.12 } : { cx: 0.42, cy: 0, x0: -0.12, x1: 0.95 };
}

/* ───────────────────────── shared: flying chips & bills ───────────────────────── */

const CHIP_COLORS = ['#c8102e', '#ffcf3a', '#141018', '#1d4fd0', '#f4efe4', '#0f8a4e'];

interface Body {
  p: THREE.Vector3;
  v: THREE.Vector3;
  r: THREE.Euler;
  w: THREE.Vector3;
  t0: number;
  life: number;
  s: number;
}

/** Instanced poker chips with simple ballistic motion (optionally steered to the camera). */
class ChipSwarm {
  readonly mesh: THREE.InstancedMesh;
  private geo = new THREE.CylinderGeometry(0.06, 0.06, 0.016, 20);
  private side = toon('#ffffff', { hatch: false });
  private cap = new THREE.MeshToonMaterial({ map: chipTexture(), gradientMap: null });
  readonly bodies: Body[] = [];
  constructor(
    parent: THREE.Object3D,
    n: number,
    private gravity = -3.2,
  ) {
    this.mesh = new THREE.InstancedMesh(this.geo, [this.side, this.cap, this.cap], n);
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < n; i++) {
      this.mesh.setColorAt(i, new THREE.Color(CHIP_COLORS[i % CHIP_COLORS.length]));
      this.bodies.push({ p: new THREE.Vector3(), v: new THREE.Vector3(), r: new THREE.Euler(), w: new THREE.Vector3(), t0: 99, life: 1, s: 1 });
      hide(this.mesh, i);
    }
    parent.add(this.mesh);
  }
  launch(i: number, t0: number, p: THREE.Vector3, v: THREE.Vector3, life: number, s = 1): void {
    const b = this.bodies[i];
    b.t0 = t0;
    b.p.copy(p);
    b.v.copy(v);
    b.life = life;
    b.s = s;
    b.r.set(rand(0, 6), rand(0, 6), rand(0, 6));
    b.w.set(rand(-14, 14), rand(-10, 10), rand(-14, 14));
  }
  /** Kinematic override for one chip (call after update()). */
  pose(i: number, p: THREE.Vector3, rx: number, ry: number, rz: number, s: number): void {
    tmpObj.position.copy(p);
    tmpObj.rotation.set(rx, ry, rz);
    tmpObj.scale.setScalar(s);
    tmpObj.updateMatrix();
    this.mesh.setMatrixAt(i, tmpObj.matrix);
    this.mesh.instanceMatrix.needsUpdate = true;
  }
  update(t: number, dt: number): void {
    this.bodies.forEach((b, i) => {
      const age = t - b.t0;
      if (age < 0 || age > b.life) {
        hide(this.mesh, i);
        return;
      }
      b.v.y += this.gravity * dt;
      b.p.addScaledVector(b.v, dt);
      b.r.x += b.w.x * dt;
      b.r.y += b.w.y * dt;
      b.r.z += b.w.z * dt;
      tmpObj.position.copy(b.p);
      tmpObj.rotation.copy(b.r);
      tmpObj.scale.setScalar(b.s * Math.min(1, age * 8) * (age > b.life - 0.15 ? (b.life - age) / 0.15 : 1));
      tmpObj.updateMatrix();
      this.mesh.setMatrixAt(i, tmpObj.matrix);
    });
    this.mesh.instanceMatrix.needsUpdate = true;
  }
  dispose(): void {
    this.mesh.removeFromParent();
    this.mesh.dispose();
    this.geo.dispose();
    this.side.dispose();
    this.cap.dispose();
  }
}

/** Fluttering banknotes. */
class BillSwarm {
  readonly mesh: THREE.InstancedMesh;
  private geo = new THREE.PlaneGeometry(0.22, 0.11, 4, 1);
  private mat = new THREE.MeshBasicMaterial({ map: billTexture(), side: THREE.DoubleSide });
  readonly bodies: Body[] = [];
  constructor(parent: THREE.Object3D, n: number) {
    // bend the note a little so it reads as paper
    const p = this.geo.attributes.position as THREE.BufferAttribute;
    for (let i = 0; i < p.count; i++) p.setZ(i, Math.sin((p.getX(i) / 0.22) * Math.PI) * 0.02);
    this.mesh = new THREE.InstancedMesh(this.geo, this.mat, n);
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < n; i++) {
      this.bodies.push({ p: new THREE.Vector3(), v: new THREE.Vector3(), r: new THREE.Euler(), w: new THREE.Vector3(), t0: 99, life: 1, s: 1 });
      hide(this.mesh, i);
    }
    parent.add(this.mesh);
  }
  launch(i: number, t0: number, p: THREE.Vector3, v: THREE.Vector3, life: number): void {
    const b = this.bodies[i];
    b.t0 = t0;
    b.p.copy(p);
    b.v.copy(v);
    b.life = life;
    b.s = rand(0.9, 1.4);
    b.r.set(rand(0, 6), rand(0, 6), rand(0, 6));
    b.w.set(rand(-8, 8), rand(-6, 6), rand(-8, 8));
  }
  update(t: number, dt: number): void {
    this.bodies.forEach((b, i) => {
      const age = t - b.t0;
      if (age < 0 || age > b.life) {
        hide(this.mesh, i);
        return;
      }
      b.v.multiplyScalar(1 - dt * 1.2);
      b.v.y -= dt * 0.6;
      b.p.addScaledVector(b.v, dt);
      b.p.x += Math.sin(t * 5 + i) * dt * 0.3;
      b.r.x += b.w.x * dt;
      b.r.y += b.w.y * dt;
      b.r.z += b.w.z * dt;
      tmpObj.position.copy(b.p);
      tmpObj.rotation.copy(b.r);
      tmpObj.scale.setScalar(b.s * Math.min(1, age * 6));
      tmpObj.updateMatrix();
      this.mesh.setMatrixAt(i, tmpObj.matrix);
    });
    this.mesh.instanceMatrix.needsUpdate = true;
  }
  dispose(): void {
    this.mesh.removeFromParent();
    this.mesh.dispose();
    this.geo.dispose();
    this.mat.dispose();
  }
}

/** Petals (peony / rose) drifting on the wind. */
class PetalWind {
  readonly mesh: THREE.InstancedMesh;
  private geo: THREE.ShapeGeometry;
  private mat = new THREE.MeshBasicMaterial({ side: THREE.DoubleSide, transparent: true, opacity: 0.95 });
  private items: Array<{ x: number; y: number; z: number; v: number; ph: number; s: number }> = [];
  constructor(parent: THREE.Object3D, n: number, colors: string[], private dir = 1) {
    const sh = new THREE.Shape();
    sh.moveTo(0, 0);
    sh.bezierCurveTo(0.05, 0.02, 0.06, 0.09, 0.016, 0.12);
    sh.lineTo(0, 0.105);
    sh.lineTo(-0.016, 0.12);
    sh.bezierCurveTo(-0.06, 0.09, -0.05, 0.02, 0, 0);
    this.geo = new THREE.ShapeGeometry(sh, 5);
    this.mesh = new THREE.InstancedMesh(this.geo, this.mat, n);
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < n; i++) {
      this.mesh.setColorAt(i, new THREE.Color(colors[i % colors.length]));
      this.items.push({ x: rand(-3.6, 1.4) * dir, y: rand(-0.4, 3.1), z: rand(-1, 2.6), v: rand(1.2, 2.8) * dir, ph: rand(0, 6), s: rand(0.8, 1.9) });
    }
    parent.add(this.mesh);
  }
  update(t: number): void {
    this.items.forEach((p, i) => {
      tmpObj.position.set(p.x + p.v * t + Math.sin(t * 1.5 + p.ph) * 0.2, p.y - t * 0.35 + Math.sin(t * 2.3 + p.ph) * 0.15, p.z);
      tmpObj.rotation.set(t * 3 + p.ph, t * 2.2 + p.ph, Math.sin(t * 4 + p.ph));
      tmpObj.scale.setScalar(p.s * clamp01(t / 0.2));
      tmpObj.updateMatrix();
      this.mesh.setMatrixAt(i, tmpObj.matrix);
    });
    this.mesh.instanceMatrix.needsUpdate = true;
  }
  dispose(): void {
    this.mesh.removeFromParent();
    this.mesh.dispose();
    this.geo.dispose();
    this.mat.dispose();
  }
}

/* ════════════════════════ 0 龙哥 — GOLDEN DRAGON ════════════════════════ */

interface DragonPalette {
  body: string;
  bodyEm: string;
  plate: string;
  plateEm: string;
  flame: string;
  flameEm: string;
  glow: string;
  eye: string;
  line: string;
  sfx: string;
}

/** 0 gold (helix swoop) · 1 jade (heaven dive) · 2 crimson-fire (figure-8 coil + side lunge) */
const DRAGON_PALETTES: DragonPalette[] = [
  { body: '#d8962a', bodyEm: '#3a1c00', plate: '#f2c24a', plateEm: '#4a2a00', flame: '#d8241a', flameEm: '#4a0800', glow: '#ffb020', eye: '#ff4a00', line: '#2a1200', sfx: '#ffe14d' },
  { body: '#3fbf86', bodyEm: '#00301c', plate: '#c8f5d4', plateEm: '#0a3a20', flame: '#f2c24a', flameEm: '#4a2a00', glow: '#50ffb8', eye: '#ffe14d', line: '#03200f', sfx: '#8affc8' },
  { body: '#c8281a', bodyEm: '#4a0600', plate: '#ffb02a', plateEm: '#5a2400', flame: '#ffd23a', flameEm: '#6a3a00', glow: '#ff5a1a', eye: '#ffe14d', line: '#2a0400', sfx: '#ff8a3a' },
];

/** v1: path parameter where the diving dragon hits the ground */
const DIVE_IMPACT = 0.8;
/** v2: path parameter where the figure-8 coil ends and the side lunge starts */
const COIL_END = 0.78;

class GoldenDragon implements Ability {
  private group = new THREE.Group();
  private segGeo = new THREE.SphereGeometry(1, 16, 12);
  private segMat: THREE.MeshToonMaterial;
  private segLine: THREE.ShaderMaterial;
  private segs: THREE.InstancedMesh;
  private segOut: THREE.InstancedMesh;
  private glows: THREE.InstancedMesh;
  private glowGeo = new THREE.PlaneGeometry(1, 1);
  private glowMat: THREE.MeshBasicMaterial;
  private v: number;
  private pal: DragonPalette;
  private pA = new THREE.Vector3();
  private pB = new THREE.Vector3();
  private pC = new THREE.Vector3();
  /** v1: ground shockwave at the crash point */
  private shock: THREE.Mesh | null = null;
  private shockAt = Infinity;
  private head = new THREE.Group();
  private jaw: THREE.Object3D;
  private headMats: THREE.Material[] = [];
  private n: number;
  private theta0 = rand(0, Math.PI * 2);
  private roared = false;
  private sfxDone = false;
  private chips: ChipSwarm;
  private bills: BillSwarm;
  private nextChip = 0;
  private roarAt: number;
  private dragonDur: number;

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % DRAGON_PALETTES.length;
    const pal = (this.pal = DRAGON_PALETTES[this.v]);
    this.segMat = toon(pal.body, { emissive: pal.bodyEm, map: scaleTexture() });
    this.segLine = outlineMaterial(1.0, pal.line);
    this.glowMat = glowPlaneMat(pal.glow, 0.42);
    const allin = ctx.kind !== 'win';
    this.n = ctx.tier === 1 && !allin ? 26 : 46;
    this.segs = new THREE.InstancedMesh(this.segGeo, this.segMat, this.n);
    this.segOut = new THREE.InstancedMesh(this.segGeo, this.segLine, this.n);
    this.glows = new THREE.InstancedMesh(this.glowGeo, this.glowMat, this.n);
    for (const m of [this.segs, this.segOut, this.glows]) {
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.group.add(m);
    }
    this.glows.renderOrder = 4;
    this.jaw = this.buildHead();
    this.group.add(this.head);
    this.dragonDur = ctx.dur * 0.78;
    // v1 roars on the crash (head reaches the ground at u = DIVE_IMPACT)
    this.roarAt = this.v === 1 ? this.timeForH(DIVE_IMPACT) : this.dragonDur * 0.86;
    const cn = count(ctx, [40, 18, 50, 90, 140]);
    this.chips = new ChipSwarm(this.group, cn);
    this.bills = new BillSwarm(this.group, Math.round(cn * 0.6));
    if (this.v === 1) {
      this.shock = new THREE.Mesh(
        new THREE.RingGeometry(0.8, 1, 48),
        new THREE.MeshBasicMaterial({ color: pal.glow, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }),
      );
      this.shock.rotation.x = -Math.PI / 2;
      this.shock.visible = false;
      this.group.add(this.shock);
    }
    ctx.scene.add(this.group);
  }

  /** Head progress h(t) used by update(). */
  private hAt(t: number): number {
    return Math.min(1.02, easeInOut(clamp01(t / this.dragonDur)) * 1.02);
  }

  private timeForH(target: number): number {
    let lo = 0;
    let hi = this.dragonDur;
    for (let i = 0; i < 24; i++) {
      const mid = (lo + hi) / 2;
      if (this.hAt(mid) < target) lo = mid;
      else hi = mid;
    }
    return hi;
  }

  private buildHead(): THREE.Object3D {
    const pal = this.pal;
    const scales = scaleTexture();
    const bronze = toon(pal.body, { emissive: pal.bodyEm, map: scales });
    const plate = toon(pal.plate, { emissive: pal.plateEm });
    const dark = toon('#3a1405');
    const ivory = toon('#fff1cc', { hatch: false });
    const flame = toon(pal.flame, { emissive: pal.flameEm });
    const mouth = toon('#7a0c0c', { emissive: '#2a0000' });
    const line = outlineMaterial(1.1, '#120600');
    const eyeball = toon('#fff6c0', { emissive: '#ffb000', hatch: false });
    this.headMats.push(bronze, plate, dark, ivory, flame, mouth, line, eyeball);
    const add = (
      parent: THREE.Object3D,
      g: THREE.BufferGeometry,
      m: THREE.Material,
      p: [number, number, number],
      r: [number, number, number] = [0, 0, 0],
      outline = true,
    ) => {
      const mesh = new THREE.Mesh(g, m);
      mesh.position.set(...p);
      mesh.rotation.set(r[0], r[1], r[2]);
      mesh.frustumCulled = false;
      if (outline) {
        const o = new THREE.Mesh(g, line);
        o.frustumCulled = false;
        mesh.add(o);
      }
      parent.add(mesh);
      return mesh;
    };
    const ell = (x: number, y: number, z: number) => {
      const g = new THREE.SphereGeometry(1, 16, 12);
      g.scale(x, y, z);
      return g;
    };
    /** square-section taper pointing +z (angular snout / jaw) */
    const wedge = (len: number, w0: number, w1: number, h0: number, h1: number) => {
      const g = new THREE.CylinderGeometry(1, 1, len, 4, 1);
      g.rotateY(Math.PI / 4);
      const pa = g.attributes.position as THREE.BufferAttribute;
      for (let i = 0; i < pa.count; i++) {
        const k = (pa.getY(i) + len / 2) / len; // 0 back .. 1 front
        pa.setX(i, pa.getX(i) * (w0 + (w1 - w0) * k));
        pa.setZ(i, pa.getZ(i) * (h0 + (h1 - h0) * k));
      }
      g.rotateX(Math.PI / 2);
      g.rotateZ(0);
      g.computeVertexNormals();
      // after rotateX: +y (front) -> +z, old z (height) -> -y
      return g;
    };
    // skull + angular snout (head faces +z)
    add(this.head, ell(0.15, 0.12, 0.17), bronze, [0, 0, -0.02]);
    add(this.head, wedge(0.38, 0.1, 0.055, 0.075, 0.04), bronze, [0, 0.025, 0.25]);
    add(this.head, wedge(0.3, 0.06, 0.03, 0.02, 0.012), plate, [0, 0.075, 0.24]); // nose ridge plate
    for (const s of [1, -1]) {
      // angry brow ridges overhanging small eyes
      add(this.head, wedge(0.16, 0.035, 0.015, 0.03, 0.012), plate, [0.075 * s, 0.085, 0.09], [0.35, -0.35 * s, 0.35 * s]);
      add(this.head, ell(0.024, 0.011, 0.012), eyeball, [0.085 * s, 0.06, 0.12], [0, 0.5 * s, 0.25 * s], false);
      const eye = glowSprite(pal.eye, 0.075, 1);
      eye.position.set(0.088 * s, 0.06, 0.135);
      this.head.add(eye);
      // nostrils
      add(this.head, ell(0.012, 0.009, 0.01), dark, [0.03 * s, 0.05, 0.43], [0, 0, 0], false);
      // cheek spikes
      const cs = new THREE.ConeGeometry(0.022, 0.16, 5);
      cs.translate(0, 0.08, 0);
      add(this.head, cs, plate, [0.12 * s, -0.02, 0.02], [-1.9, 0, -0.9 * s]);
      // swept-back antlers with tines
      const ant = new THREE.Object3D();
      ant.position.set(0.07 * s, 0.11, -0.06);
      ant.rotation.set(-1.15, 0, -0.32 * s);
      this.head.add(ant);
      const main = new THREE.CylinderGeometry(0.008, 0.022, 0.42, 6);
      main.translate(0, 0.21, 0);
      add(ant, main, ivory, [0, 0, 0]);
      for (const [h, ang] of [
        [0.14, 0.9],
        [0.26, -0.8],
        [0.34, 0.7],
      ] as const) {
        const tine = new THREE.CylinderGeometry(0.004, 0.012, 0.13, 5);
        tine.translate(0, 0.065, 0);
        add(ant, tine, ivory, [0, h, 0], [0, 0, ang * s]);
      }
      // flowing barbels (whiskers)
      const pts: THREE.Vector3[] = [];
      for (let i = 0; i <= 8; i++) {
        const k = i / 8;
        pts.push(new THREE.Vector3(s * (0.06 + k * 0.32 + Math.sin(k * 5) * 0.04), -0.02 - k * 0.22 + Math.sin(k * 6) * 0.05, 0.36 - k * 0.5));
      }
      const wh = new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 24, 0.008, 5);
      const whisker = add(this.head, wh, plate, [0, 0, 0], [0, 0, 0], false);
      whisker.userData.whisker = s;
    }
    // upper fang row
    for (let i = 0; i < 7; i++) {
      const z = 0.12 + i * 0.045;
      for (const s of [1, -1]) {
        const fang = new THREE.ConeGeometry(i === 1 ? 0.016 : 0.009, i === 1 ? 0.08 : 0.04, 5);
        fang.translate(0, -0.02, 0);
        add(this.head, fang, ivory, [0.042 * s * (1 - i * 0.06), -0.012, z], [Math.PI, 0, 0], false);
      }
    }
    // spiky flame mane down the back of the head
    for (let k = 0; k < 9; k++) {
      for (const s of [1, -1, 0]) {
        if (s === 0 && k % 2) continue;
        const sp = new THREE.ConeGeometry(0.03, 0.22 - k * 0.012, 5);
        sp.translate(0, 0.1, 0);
        add(this.head, sp, flame, [0.09 * s, 0.06 - k * 0.012, -0.12 - k * 0.05], [-1.9 + k * 0.05, 0, -0.75 * s]);
      }
    }
    // open jaw: angular, lined with lower fangs and a tongue
    const jaw = new THREE.Object3D();
    jaw.position.set(0, -0.04, 0.04);
    this.head.add(jaw);
    add(jaw, wedge(0.34, 0.085, 0.04, 0.035, 0.02), bronze, [0, -0.025, 0.2]);
    add(jaw, wedge(0.3, 0.065, 0.03, 0.012, 0.01), mouth, [0, 0.006, 0.19], [0, 0, 0], false);
    for (let i = 0; i < 5; i++) {
      for (const s of [1, -1]) {
        const f = new THREE.ConeGeometry(i === 0 ? 0.014 : 0.008, i === 0 ? 0.07 : 0.035, 5);
        f.translate(0, 0.02, 0);
        add(jaw, f, ivory, [0.035 * s * (1 - i * 0.08), 0.01, 0.1 + i * 0.05], [0, 0, 0], false);
      }
    }
    this.head.scale.setScalar(1.5);
    return jaw;
  }

  private path(u: number, out: THREE.Vector3): THREE.Vector3 {
    if (this.v === 1) return this.divePath(u, out);
    if (this.v === 2) return this.coilPath(u, out);
    return this.helixPath(u, out);
  }

  /** v1: corkscrew dive from high above that crashes in front of the hero, then rears up at the camera. */
  private divePath(u: number, out: THREE.Vector3): THREE.Vector3 {
    const side = this.ctx.side;
    const cx = side === 0 ? 0 : -side * 0.8;
    const cz = side === 0 ? 0.7 : 0.35;
    const k = Math.min(u, DIVE_IMPACT) / DIVE_IMPACT;
    const th = this.theta0 + k * Math.PI * 3.2;
    const R = 1.05 * (1 - k) + 0.1;
    out.set(cx + Math.cos(th) * R * 1.1, 5.4 - Math.pow(k, 1.7) * 5.05, cz - 0.9 * (1 - k) + Math.sin(th) * R * 0.6);
    if (u > DIVE_IMPACT) {
      const e = clamp01((u - DIVE_IMPACT) / (1 - DIVE_IMPACT));
      const target = cameraPoint(this.ctx.camera, 3.2, side === 0 ? 0.5 : -side * 0.2, 0.45, this.pA);
      const lift = Math.sin(Math.PI * Math.min(1, e)) * 0.7;
      out.lerp(target, easeOutCubic(e)).y += lift;
    }
    return out;
  }

  /** v2: figure-8 coil wrapped around the hero, then a lunge from the frame edge at the camera. */
  private coilPath(u: number, out: THREE.Vector3): THREE.Vector3 {
    const k = Math.min(u, COIL_END) / COIL_END;
    const th = k * Math.PI * 4 + (this.theta0 > Math.PI ? Math.PI : 0);
    const amp = 0.35 + 0.65 * Math.min(1, k * 3);
    // front pass kept just ahead of the hero (not at the lens) so it never buries the titles
    out.set(Math.sin(th) * 1.2 * amp, 1.1 + Math.sin(2 * th) * 0.55 * amp + k * 0.25, Math.cos(th) * 0.5 - 0.5);
    if (u > COIL_END) {
      const side = this.ctx.side;
      const ls = side === 0 ? (this.theta0 > Math.PI ? 1 : -1) : -side;
      const e = easeInOut(clamp01((u - COIL_END) / (1 - COIL_END)));
      const p0 = this.pB.copy(out);
      const s = this.pC.set(ls * 2.2, 1.55, 0.55);
      const target = cameraPoint(this.ctx.camera, 3.1, ls * 0.12, 0.42, this.pA);
      // quadratic bezier p0 → s → target
      out
        .copy(p0)
        .multiplyScalar((1 - e) * (1 - e))
        .addScaledVector(s, 2 * (1 - e) * e)
        .addScaledVector(target, e * e);
    }
    return out;
  }

  /** v0: helix around the hero that finally swoops at the camera. */
  private helixPath(u: number, out: THREE.Vector3): THREE.Vector3 {
    const cam = this.ctx.camera;
    const h = Math.min(u, 0.8);
    const th = this.theta0 + h * Math.PI * 2.8;
    const R = 1.15 - h * 0.3;
    out.set(Math.cos(th) * R * 1.05, -0.3 + h * 2.9, Math.sin(th) * R * 0.55 - 0.85);
    if (u > 0.8) {
      const k = easeInOut((u - 0.8) / 0.2);
      const target = cameraPoint(cam, 3.3, this.ctx.side === 0 ? 0.55 : -this.ctx.side * 0.18, this.ctx.side === 0 ? 0.62 : 0.5, tmpV2);
      out.lerp(target, Math.min(1, k));
    }
    return out;
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    if (!this.sfxDone && t > 0.05) {
      this.sfxDone = true;
      const p = ctx.project(tmpV.set(0, 1.25, 0));
      ctx.sfx(['ドドドド', 'ゴォォォ', 'グオォォ'][this.v], p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 64, -10, this.pal.sfx);
    }
    const h = this.hAt(t);
    const spacing = 0.021;
    const fade = 1 - clamp01((t - ctx.dur * 0.86) / (ctx.dur * 0.14));
    for (let i = 0; i < this.n; i++) {
      const u = h - (i + 1) * spacing;
      if (u < 0 || fade <= 0) {
        hide(this.segs, i);
        hide(this.segOut, i);
        hide(this.glows, i);
        continue;
      }
      this.path(u, tmpObj.position);
      const r = (0.13 - (i / this.n) * 0.09) * 1.25 * fade;
      tmpObj.rotation.set(t * 0.5 + i, i * 0.4, 0);
      tmpObj.scale.set(r, r, r * 1.3);
      tmpObj.updateMatrix();
      this.segs.setMatrixAt(i, tmpObj.matrix);
      this.segOut.setMatrixAt(i, tmpObj.matrix);
      tmpObj.lookAt(ctx.camera.position);
      tmpObj.scale.setScalar(r * 5);
      tmpObj.updateMatrix();
      this.glows.setMatrixAt(i, tmpObj.matrix);
    }
    this.segs.instanceMatrix.needsUpdate = true;
    this.segOut.instanceMatrix.needsUpdate = true;
    this.glows.instanceMatrix.needsUpdate = true;

    // head follows the path, looking along its tangent
    this.path(Math.max(0, h), this.head.position);
    const ahead = this.path(Math.min(1.05, h + 0.02), tmpV.clone());
    if (h < 0.995) this.head.lookAt(ahead);
    else this.head.lookAt(ctx.camera.position);
    this.head.visible = h > 0.01 && fade > 0;
    this.head.scale.setScalar(1.5 * fade * (0.6 + 0.4 * h));
    const open = t > this.roarAt ? Math.min(1, (t - this.roarAt) / 0.12) : 0.1 + Math.sin(t * 9) * 0.08;
    this.jaw.rotation.x = open * 0.75;
    this.head.children.forEach((ch) => {
      const w = ch.userData.whisker as number | undefined;
      if (w) ch.rotation.set(Math.sin(t * 4 + w) * 0.12, Math.sin(t * 3) * 0.1 * w, 0);
    });
    if (!this.roared && t > this.roarAt) {
      this.roared = true;
      sfx.dragonRoar(ctx.tier);
      ctx.flash('#ffe9a0', 160);
      ctx.shake(2);
      if (ctx.tier >= 3 && ctx.kind === 'win') ctx.invert(2);
      const mouth = this.head.position.clone();
      if (this.v === 1) this.crashBurst(t, mouth);
      else if (this.v === 2) this.ringBurst(t, mouth);
      else {
        // cash explosion out of the roar
        for (let i = 0; i < this.chips.bodies.length; i++) {
          const d = new THREE.Vector3(rand(-1, 1), rand(-0.3, 1.2), rand(-0.6, 0.35)).normalize().multiplyScalar(rand(2.5, 5.5));
          this.chips.launch(i, t + rand(0, 0.12), mouth, d, rand(0.8, 1.3), rand(0.8, 1.3));
        }
        for (let i = 0; i < this.bills.bodies.length; i++) {
          const d = new THREE.Vector3(rand(-1, 1), rand(-0.3, 1), rand(-0.5, 0.4)).normalize().multiplyScalar(rand(2, 4));
          this.bills.launch(i, t + rand(0, 0.15), mouth, d, rand(1, 1.6));
        }
      }
    }
    if (!this.roared && t > this.nextChip) {
      const i = Math.floor(Math.random() * this.chips.bodies.length);
      if (this.v === 1) {
        // pre-crash: coins shaken loose from the diving body rain down
        this.nextChip = t + 0.04;
        this.chips.launch(i, t, tmpV.copy(this.head.position).add(tmpV2.set(rand(-0.3, 0.3), rand(0, 0.4), rand(-0.3, 0.3))), new THREE.Vector3(rand(-0.7, 0.7), rand(-1.2, 0.3), rand(-0.3, 0.4)), 1.0, 1.1);
      } else if (this.v === 2) {
        // pre-lunge: a comet tail of chips flung off the coil
        this.nextChip = t + 0.035;
        if (h > 0.02) this.chips.launch(i, t, this.head.position, new THREE.Vector3(rand(-0.9, 0.9), rand(0.2, 1.4), rand(-0.6, 0.6)), 0.75, 0.9);
      } else {
        // pre-roar: a vortex of chips around the hero
        this.nextChip = t + 0.05;
        const a = rand(0, Math.PI * 2);
        this.chips.launch(i, t, tmpV.set(Math.cos(a) * 1.1, rand(0.1, 1.2), Math.sin(a) * 0.9), new THREE.Vector3(-Math.sin(a) * 2, rand(2.5, 4), Math.cos(a) * 2), 1.1, 1.2);
      }
    }
    if (this.shock) {
      const k = (t - this.shockAt) / 0.55;
      this.shock.visible = k >= 0 && k < 1;
      if (this.shock.visible) {
        this.shock.scale.setScalar(0.2 + easeOutCubic(k) * 2.6);
        (this.shock.material as THREE.MeshBasicMaterial).opacity = 0.9 * (1 - k);
      }
    }
    this.chips.update(t, dt);
    this.bills.update(t, dt);
  }

  /** v1: the crash throws a fountain of chips & bills straight up plus a ground shockwave. */
  private crashBurst(t: number, at: THREE.Vector3): void {
    const ctx = this.ctx;
    const ground = tmpV2.copy(at);
    ground.y = Math.min(ground.y, 0.4);
    for (let i = 0; i < this.chips.bodies.length; i++) {
      const v = new THREE.Vector3(rand(-1.4, 1.4), rand(3.8, 7), rand(-0.6, 1.1));
      this.chips.launch(i, t + rand(0, 0.1), ground, v, rand(1.0, 1.5), rand(0.9, 1.4));
    }
    for (let i = 0; i < this.bills.bodies.length; i++) {
      this.bills.launch(i, t + rand(0, 0.15), ground, new THREE.Vector3(rand(-1.6, 1.6), rand(3, 5.5), rand(-0.4, 0.8)), rand(1.1, 1.7));
    }
    if (this.shock) {
      this.shock.position.copy(ground);
      this.shockAt = t;
    }
    const p = ctx.project(ground);
    ctx.sfx('ドゴォン', p.x - 120, p.y - 120, 72, 6, this.pal.sfx);
  }

  /** v2: the roar blows chips out in a flat ring across the screen plane. */
  private ringBurst(t: number, at: THREE.Vector3): void {
    const right = this.pA;
    const up = this.pB;
    camBasis(this.ctx.camera, right, up);
    const n = this.chips.bodies.length;
    for (let i = 0; i < n; i++) {
      const a = (i / n) * Math.PI * 2;
      const sp = rand(3.2, 4.6);
      const v = new THREE.Vector3().addScaledVector(right, Math.cos(a) * sp).addScaledVector(up, Math.sin(a) * sp + 1.2);
      this.chips.launch(i, t + rand(0, 0.05), at, v, rand(0.8, 1.1), rand(1.0, 1.4));
    }
    const nb = this.bills.bodies.length;
    for (let i = 0; i < nb; i++) {
      const a = (i / nb) * Math.PI * 2 + 0.2;
      const v = new THREE.Vector3().addScaledVector(right, Math.cos(a) * 2.6).addScaledVector(up, Math.sin(a) * 2.6 + 0.8);
      this.bills.launch(i, t + rand(0, 0.1), at, v, rand(1, 1.5));
    }
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.chips.dispose();
    this.bills.dispose();
    this.segGeo.dispose();
    this.segMat.dispose();
    this.segLine.dispose();
    this.glowGeo.dispose();
    this.glowMat.dispose();
    this.segs.dispose();
    this.segOut.dispose();
    this.glows.dispose();
    if (this.shock) {
      this.shock.geometry.dispose();
      (this.shock.material as THREE.Material).dispose();
    }
    this.head.traverse((o) => {
      const m = o as THREE.Mesh;
      if (m.geometry) m.geometry.dispose();
      if ((o as THREE.Sprite).isSprite) ((o as THREE.Sprite).material as THREE.Material).dispose();
    });
    for (const m of this.headMats) m.dispose();
  }
}

/* ════════════════════════ 1 刃 — INK TIGER ════════════════════════ */

const ARC_VERT = /* glsl */ `
varying vec2 vP;
void main() {
  vP = position.xy;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
}
`;
const ARC_FRAG = /* glsl */ `
uniform float uProg;
uniform float uFade;
uniform float uStart;
uniform float uLen;
uniform float uR0;
uniform float uR1;
uniform vec3 uColor;
uniform vec3 uEdge;
varying vec2 vP;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void main() {
  float a = atan(vP.y, vP.x);
  float n = (a - uStart) / uLen;
  if (n < 0.0) n += 6.28318 / uLen;
  if (n > uProg || n < 0.0 || n > 1.0) discard;
  float r = (length(vP) - uR0) / (uR1 - uR0);
  float taper = sin(3.14159 * n);
  // dry-brush streaks
  float streak = step(0.28, hash(vec2(floor(r * 26.0), 1.0)));
  float body = smoothstep(1.0 - taper, 1.0 - taper + 0.12, r) * smoothstep(1.0, 0.86, r) * mix(0.55, 1.0, streak);
  float edge = smoothstep(0.75, 1.0, r);
  vec3 c = mix(uColor, uEdge, edge * 0.6);
  float alpha = body * (1.0 - uFade);
  if (alpha < 0.05) discard;
  gl_FragColor = vec4(c, alpha);
}
`;

class InkTiger implements Ability {
  private group = new THREE.Group();
  private tiger = new THREE.Group();
  private jaw: THREE.Object3D;
  private paws: THREE.Object3D[] = [];
  private mats: THREE.Material[] = [];
  private arcs: Array<{ mesh: THREE.Mesh; mat: THREE.ShaderMaterial; t0: number; spin: number; hold: number }> = [];
  private drops: THREE.InstancedMesh;
  private dropGeo = new THREE.SphereGeometry(0.03, 8, 6);
  private dropMat = new THREE.MeshBasicMaterial({ color: '#06060c' });
  private dItems: Body[] = [];
  private leapAt: number;
  private leapSfx = false;
  private leapDur = 0.42;
  private hit = false;
  private sfxDone = false;
  private aura: THREE.Mesh;
  private splitAt = Infinity;
  /** 0 slash arcs · 1 X cross-slash · 2 triple claw rake · 3 ink whirlwind */
  private v: number;
  private pA = new THREE.Vector3();
  private pB = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % 4;
    this.jaw = this.buildTiger();
    this.tiger.visible = false;
    this.group.add(this.tiger);
    this.leapAt = ctx.dur * 0.2;
    if (this.v === 3) {
      // the whirlwind circles the hero before pouncing: start earlier, leap longer
      this.leapAt = ctx.dur * 0.1;
      this.leapDur = Math.min(0.85, ctx.dur * 0.5);
    }
    const win = ctx.kind === 'win';
    const arcAt = this.leapAt + this.leapDur * 0.7;
    if (this.v === 1) {
      // X cross-slash: two long near-straight strokes crossing at the hit point (more X's at high tiers)
      const nX = !win ? 1 : [0, 1, 1, 2, 2][ctx.tier];
      for (let x = 0; x < nX; x++) {
        const c = new THREE.Vector3(x ? rand(-0.5, 0.5) : rand(-0.15, 0.15), 1.15 + (x ? rand(-0.3, 0.3) : 0), 0.9);
        const tilt = rand(-0.12, 0.12) + x * 0.35;
        for (let j = 0; j < 2; j++) this.straightArc(c, (j ? -1 : 1) * (Math.PI / 4) + tilt, 7, 0.34, 0.44, 0, j, arcAt + x * 0.22 + j * 0.1);
      }
    } else if (this.v === 2) {
      // triple claw rake: three thin parallel strokes, a crossed second rake at high tiers
      const nR = !win ? 1 : [0, 1, 1, 2, 2][ctx.tier];
      const dir = ctx.side || 1;
      for (let r = 0; r < nR; r++) {
        const c = new THREE.Vector3(rand(-0.2, 0.2), 1.15 + rand(-0.15, 0.15), 0.9);
        const ang = (r ? -1 : 1) * dir * 1.05 + rand(-0.1, 0.1);
        for (let j = 0; j < 3; j++) this.straightArc(c, ang, 8, 0.15, 0.36, (j - 1) * 0.22, j + r, arcAt + r * 0.2 + j * 0.045);
      }
    } else if (this.v === 3) {
      // whirlwind: concentric spinning ink rings around the hero
      const nW = !win ? 4 : [0, 3, 4, 6, 8][ctx.tier];
      for (let j = 0; j < nW; j++) {
        const R1 = 0.7 + (j / Math.max(1, nW - 1)) * 1.7;
        const len = rand(2.4, 3.6);
        // keep the start inside atan's range so the arc shader's wrap works
        const start = ((j * 1.3) % (Math.PI * 2)) - Math.PI;
        const mesh = this.arcMesh(R1 * 0.8, R1, start, len, j);
        mesh.position.set(0, 1.15, 0.9);
        mesh.rotation.set(rand(-0.25, 0.25), rand(-0.25, 0.25), rand(0, Math.PI * 2));
        this.group.add(mesh);
        const t0 = this.leapAt + this.leapDur * 0.2 + j * 0.07;
        // spin up during the lap and hang on until just after the hit
        this.arcs.push({ mesh, mat: mesh.material as THREE.ShaderMaterial, t0, spin: -(3.2 - j * 0.2), hold: this.leapAt + this.leapDur * 0.85 + 0.2 - t0 });
      }
    } else {
      const nArcs = !win ? 2 : [0, 1, 2, 3, 5][ctx.tier];
      for (let j = 0; j < nArcs; j++) {
        const R1 = rand(1.6, 2.4);
        const mesh = this.arcMesh(R1 * 0.78, R1, rand(-0.3, 0.3), rand(2.0, 2.6), j);
        mesh.position.set(rand(-0.3, 0.3), 1.15 + rand(-0.25, 0.25), 0.9);
        mesh.rotation.set(rand(-0.3, 0.3), rand(-0.3, 0.3), (j % 2 ? 1 : -1) * rand(0.3, 1.2) + Math.PI * (j % 2));
        this.group.add(mesh);
        this.arcs.push({ mesh, mat: mesh.material as THREE.ShaderMaterial, t0: this.leapAt + this.leapDur * 0.7 + j * 0.12, spin: 0, hold: 0.3 });
      }
    }
    const dn = count(ctx, [40, 20, 50, 90, 130]);
    this.drops = new THREE.InstancedMesh(this.dropGeo, this.dropMat, dn);
    this.drops.frustumCulled = false;
    this.drops.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < dn; i++) {
      this.dItems.push({ p: new THREE.Vector3(), v: new THREE.Vector3(), r: new THREE.Euler(), w: new THREE.Vector3(), t0: 99, life: 1, s: rand(0.5, 1.3) });
      hide(this.drops, i);
    }
    this.group.add(this.drops);
    this.aura = new THREE.Mesh(new THREE.PlaneGeometry(3.6, 3.6), glowPlaneMat(this.v === 3 ? '#e0162f' : '#2b3fa8', 0));
    this.aura.position.set(0, 1.1, -0.8);
    this.group.add(this.aura);
    ctx.scene.add(this.group);
  }

  /** Brush-stroke ring segment (sumi arc shader). */
  private arcMesh(R0: number, R1: number, start: number, len: number, j: number): THREE.Mesh {
    const mat = new THREE.ShaderMaterial({
      vertexShader: ARC_VERT,
      fragmentShader: ARC_FRAG,
      uniforms: {
        uProg: { value: 0 },
        uFade: { value: 0 },
        uStart: { value: start },
        uLen: { value: len },
        uR0: { value: R0 },
        uR1: { value: R1 },
        uColor: { value: new THREE.Color('#06060c') },
        uEdge: { value: new THREE.Color(j % 2 ? '#e0162f' : '#2b3fa8') },
      },
      transparent: true,
      depthWrite: false,
      depthTest: false,
      side: THREE.DoubleSide,
    });
    const mesh = new THREE.Mesh(new THREE.RingGeometry(R0, R1, 96, 1, start, len), mat);
    mesh.renderOrder = 9;
    return mesh;
  }

  /** Near-straight stroke: a short slice of a huge ring whose middle sits on `c`,
   *  rotated by `ang` in the screen plane and shifted `off` across its own direction. */
  private straightArc(c: THREE.Vector3, ang: number, R: number, width: number, len: number, off: number, j: number, t0: number): void {
    const pivot = new THREE.Group();
    pivot.position.copy(c);
    pivot.rotation.z = ang;
    const mesh = this.arcMesh(R - width, R, Math.PI / 2 - len / 2, len, j);
    mesh.position.set(0, -(R - width / 2) + off, 0);
    pivot.add(mesh);
    this.group.add(pivot);
    this.arcs.push({ mesh, mat: mesh.material as THREE.ShaderMaterial, t0, spin: 0, hold: 0.3 });
  }

  /** Tiger position along its pounce (k = 0..1+). */
  private tigerPos(k: number, out: THREE.Vector3): THREE.Vector3 {
    const ctx = this.ctx;
    const s = ctx.side || 1;
    const kc = clamp01(k);
    if (this.v === 1) {
      // low horizontal sweep in from the empty side of the frame
      const start = this.pA.set(-s * 2.6, 0.35, -0.4);
      const end = cameraPoint(ctx.camera, 2.5, 0, -0.05, this.pB);
      out.lerpVectors(start, end, easeOutCubic(kc));
      out.y += Math.sin(Math.PI * kc) * 0.25;
      return out;
    }
    if (this.v === 2) {
      // straight drop from directly above, accelerating like a falling blade
      const start = this.pA.set(0.2 * s, 4.6, -1.0);
      const end = cameraPoint(ctx.camera, 2.5, 0, 0.1, this.pB);
      return out.lerpVectors(start, end, kc * kc);
    }
    if (this.v === 3) {
      // circle the hero inside the whirlwind, then pounce
      const orbit = (kk: number, o: THREE.Vector3) => {
        const a = Math.PI / 2 + (kk / 0.55) * Math.PI * 2.4;
        return o.set(Math.cos(a) * 1.45, 0.7 + kk * 1.3, Math.sin(a) * 1.15 - 0.3);
      };
      if (kc < 0.55) return orbit(kc, out);
      const from = orbit(0.55, this.pA);
      const end = cameraPoint(ctx.camera, 2.5, 0, 0, this.pB);
      return out.lerpVectors(from, end, easeOutCubic((kc - 0.55) / 0.45));
    }
    const start = this.pA.set(s * 1.1, 2.7, -1.5);
    const end = cameraPoint(ctx.camera, 2.5, 0, 0.0, this.pB);
    out.lerpVectors(start, end, easeOutCubic(kc));
    out.y += Math.sin(Math.PI * kc) * 0.5;
    return out;
  }

  private buildTiger(): THREE.Object3D {
    const ink = toon('#ffffff', { map: inkTigerTexture() });
    const black = toon('#0b0b12');
    const ivory = toon('#f4ecd8', { hatch: false });
    const red = new THREE.MeshBasicMaterial({ color: '#e0162f' });
    const line = outlineMaterial(1.3, '#000000');
    this.mats.push(ink, black, ivory, red, line);
    const add = (parent: THREE.Object3D, g: THREE.BufferGeometry, m: THREE.Material, p: [number, number, number], r: [number, number, number] = [0, 0, 0], outline = true) => {
      const mesh = new THREE.Mesh(g, m);
      mesh.position.set(...p);
      mesh.rotation.set(...r);
      mesh.frustumCulled = false;
      if (outline) {
        const o = new THREE.Mesh(g, line);
        o.frustumCulled = false;
        mesh.add(o);
      }
      parent.add(mesh);
      return mesh;
    };
    const ell = (x: number, y: number, z: number) => {
      const g = new THREE.SphereGeometry(1, 18, 14);
      g.scale(x, y, z);
      return g;
    };
    // head (+z forward)
    add(this.tiger, ell(0.32, 0.27, 0.3), ink, [0, 0, 0]);
    add(this.tiger, ell(0.2, 0.13, 0.18), ink, [0, -0.06, 0.24]);
    add(this.tiger, ell(0.06, 0.04, 0.04), black, [0, 0.0, 0.41]);
    for (const s of [1, -1]) {
      add(this.tiger, ell(0.09, 0.1, 0.04), ink, [0.21 * s, 0.24, -0.04], [0, 0, -0.4 * s]);
      add(this.tiger, ell(0.11, 0.035, 0.03), black, [0.12 * s, 0.1, 0.26], [0, 0.3 * s, 0.35 * s]);
      add(this.tiger, ell(0.045, 0.025, 0.02), red, [0.11 * s, 0.07, 0.27], [0, 0.3 * s, 0.25 * s], false);
      const g = glowSprite('#ff2030', 0.26, 0.95);
      g.position.set(0.11 * s, 0.07, 0.3);
      this.tiger.add(g);
      // whisker cheeks
      add(this.tiger, ell(0.14, 0.11, 0.12), ink, [0.13 * s, -0.08, 0.17]);
    }
    const jaw = new THREE.Object3D();
    jaw.position.set(0, -0.12, 0.08);
    this.tiger.add(jaw);
    add(jaw, ell(0.16, 0.06, 0.18), ink, [0, -0.03, 0.12]);
    add(jaw, ell(0.12, 0.03, 0.14), red, [0, 0.02, 0.12], [0, 0, 0], false);
    for (const s of [1, -1]) {
      const fang = new THREE.ConeGeometry(0.025, 0.12, 5);
      add(this.tiger, fang, ivory, [0.07 * s, -0.14, 0.33], [Math.PI, 0, 0]);
      add(jaw, fang.clone(), ivory, [0.07 * s, 0.03, 0.24]);
    }
    // forelegs with claws reaching forward
    for (const s of [1, -1]) {
      const paw = new THREE.Object3D();
      paw.position.set(0.3 * s, -0.25, 0.05);
      this.tiger.add(paw);
      const leg = new THREE.CapsuleGeometry(0.065, 0.42, 4, 10);
      leg.rotateX(Math.PI / 2);
      leg.translate(0, 0, 0.25);
      add(paw, leg, ink, [0, 0, 0]);
      add(paw, ell(0.09, 0.06, 0.1), ink, [0, 0, 0.52]);
      for (let k = 0; k < 4; k++) {
        const claw = new THREE.ConeGeometry(0.018, 0.09, 5);
        claw.rotateX(Math.PI / 2);
        add(paw, claw, ivory, [-0.06 + k * 0.04, -0.02, 0.67]);
      }
      this.paws.push(paw);
    }
    // body hint
    add(this.tiger, ell(0.36, 0.3, 0.55), ink, [0, -0.15, -0.55]);
    return jaw;
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    const cam = ctx.camera;
    (this.aura.material as THREE.MeshBasicMaterial).opacity = 0.45 * clamp01(t / 0.3) * (1 - clamp01((t - ctx.dur * 0.8) / 0.3));
    if (!this.sfxDone && t > 0.05) {
      this.sfxDone = true;
      const p = ctx.project(tmpV.set(0, 1.25, 0));
      ctx.sfx('ゴゴゴゴ', p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 62, 8, '#c9d2ff');
    }
    const k = (t - this.leapAt) / this.leapDur;
    if (k >= 0 && !this.leapSfx) {
      this.leapSfx = true;
      sfx.tigerLeap();
    }
    if (k >= 0 && k < 1.6) {
      this.tiger.visible = k < 1.15;
      this.tigerPos(k, this.tiger.position);
      // v3 runs a lap of the whirlwind first: grow only once the pounce starts
      const e = this.v === 3 ? easeOutCubic(clamp01((k - 0.55) / 0.45)) : this.v === 2 ? clamp01(k) * clamp01(k) : easeOutCubic(clamp01(k));
      if (this.v === 3 && k < 0.55) this.tiger.lookAt(this.tigerPos(k + 0.03, tmpV2));
      else this.tiger.lookAt(cam.position);
      // the low side-sweep banks into the turn
      if (this.v === 1) this.tiger.rotateZ(-(ctx.side || 1) * 0.6 * (1 - e));
      this.tiger.scale.setScalar(0.55 + e * 0.75);
      this.jaw.rotation.x = 0.2 + e * 0.75;
      this.paws.forEach((p, i) => {
        p.rotation.x = -0.6 + e * 0.9 + Math.sin(t * 18 + i) * 0.05;
        p.rotation.y = (i ? -1 : 1) * 0.25 * e;
      });
      if (k >= 0.85 && !this.hit) {
        this.hit = true;
        sfx.tigerHit();
        ctx.flash('#f4ecd8', 120);
        ctx.shake(2);
        if (ctx.tier >= 3 && ctx.kind === 'win') ctx.invert(2);
        this.inkSplash();
        if (this.v > 0) {
          const hp = ctx.project(this.tiger.position);
          ctx.sfx(['', 'ズバッ', 'ザシュッ', 'ビュオォ'][this.v], hp.x - 100, hp.y - 140, 70, this.v === 1 ? -14 : 10, '#f4ecd8');
        }
        const c = this.tiger.position.clone();
        this.dItems.forEach((d) => {
          d.t0 = t + rand(0, 0.06);
          d.p.copy(c);
          d.life = rand(0.5, 0.9);
          if (this.v === 1) d.v.set(rand(-1, 1) * 1.8, rand(-0.3, 0.6), rand(-1, -0.1)).normalize().multiplyScalar(rand(2.5, 5.5));
          else if (this.v === 2) d.v.set(rand(-0.6, 0.6), rand(-1, -0.15), rand(-0.9, 0.2)).normalize().multiplyScalar(rand(2, 4.5));
          else if (this.v === 3) {
            const a = rand(0, Math.PI * 2);
            d.p.add(tmpV2.set(Math.cos(a) * 0.2, Math.sin(a) * 0.2, 0));
            d.v.set(-Math.sin(a), Math.cos(a), rand(-0.4, 0.4)).multiplyScalar(rand(2.5, 5));
            d.life = rand(0.6, 1.0);
          } else d.v.set(rand(-1, 1), rand(-0.6, 1), rand(-1.2, -0.1)).normalize().multiplyScalar(rand(2, 5));
        });
        if (ctx.tier >= 3 && ctx.kind === 'win') this.splitAt = t + 0.26;
      }
    } else this.tiger.visible = false;

    if (t >= this.splitAt) {
      this.splitAt = Infinity;
      ctx.split([-28, -45, -60, -28][this.v]);
    }
    for (const a of this.arcs) {
      const kk = (t - a.t0) / (a.spin ? 0.3 : 0.13);
      a.mat.uniforms.uProg.value = clamp01(kk);
      a.mat.uniforms.uFade.value = clamp01((t - a.t0 - a.hold) / 0.45);
      if (a.spin && kk > 0) a.mesh.rotation.z += a.spin * dt;
    }
    this.dItems.forEach((d, i) => {
      const age = t - d.t0;
      if (age < 0 || age > d.life) {
        hide(this.drops, i);
        return;
      }
      d.v.y -= 6 * dt;
      d.p.addScaledVector(d.v, dt);
      tmpObj.position.copy(d.p);
      tmpObj.rotation.set(0, 0, 0);
      const st = 1 + d.v.length() * 0.12;
      tmpObj.scale.set(d.s, d.s, d.s * st);
      tmpObj.lookAt(tmpV.copy(d.p).add(d.v));
      tmpObj.updateMatrix();
      this.drops.setMatrixAt(i, tmpObj.matrix);
    });
    this.drops.instanceMatrix.needsUpdate = true;
  }

  /** Big sumi brush slashes across the whole screen (DOM), shaped per variant. */
  private inkSplash(): void {
    const ov = this.ctx.overlay;
    const W = ov.clientWidth || innerWidth;
    const H = ov.clientHeight || innerHeight;
    const svg = svgEl('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}` });
    svg.style.cssText = 'position:absolute;inset:0;pointer-events:none';
    const big = this.ctx.tier >= 3 && this.ctx.kind === 'win';
    const m = Math.min(W, H);
    const line = (x0: number, y0: number, x1: number, y1: number): Array<[number, number]> => {
      const pts: Array<[number, number]> = [];
      for (let i = 0; i <= 40; i++) pts.push([x0 + (x1 - x0) * (i / 40), y0 + (y1 - y0) * (i / 40)]);
      return pts;
    };
    if (this.v === 1) {
      // X: two corner-to-corner diagonals, the second wiping back the other way
      const j = () => rand(-0.08, 0.08);
      this.brush(svg, line(-W * 0.08, H * (0.02 + j()), W * 1.08, H * (0.98 + j())), m * 0.09, 0, '#2b3fa8', 'inset(0 100% 0 0)');
      this.brush(svg, line(W * 1.08, H * (0.02 + j()), -W * 0.08, H * (0.98 + j())), m * 0.09, 0.1, '#e0162f', 'inset(0 0 0 100%)');
      if (big) this.brush(svg, line(-W * 0.08, H * rand(0.4, 0.6), W * 1.08, H * rand(0.4, 0.6)), m * 0.05, 0.2, '#e0162f', 'inset(0 100% 0 0)');
    } else if (this.v === 2) {
      // claw rake: three thin parallel diagonal tears raked top → bottom
      const sets = big ? 2 : 1;
      const dir = this.ctx.side || 1;
      for (let r = 0; r < sets; r++) {
        const d = r ? -dir : dir;
        const cx = W * (0.5 + rand(-0.12, 0.12));
        const gap = m * 0.075;
        for (let c = 0; c < 3; c++) {
          const off = (c - 1) * gap;
          const x0 = cx - d * H * 0.45 + off;
          const x1 = cx + d * H * 0.45 + off;
          this.brush(svg, line(x0, -H * 0.05, x1, H * 1.05), m * 0.045, r * 0.18 + c * 0.04, c === 1 ? '#e0162f' : '#2b3fa8', 'inset(0 0 100% 0)');
        }
      }
    } else if (this.v === 3) {
      // whirlwind: a widening spiral stroke unfurling from the centre
      const cx = W * (0.5 + (this.ctx.side === 0 ? 0 : -this.ctx.side * 0.08));
      const cy = H * 0.5;
      const turns = big ? 2.6 : 2.0;
      const pts: Array<[number, number]> = [];
      const a0 = rand(0, Math.PI * 2);
      for (let i = 0; i <= 90; i++) {
        const k = i / 90;
        const a = a0 + k * turns * Math.PI * 2;
        const r = m * (0.04 + k * 0.62);
        pts.push([cx + Math.cos(a) * r * (W / m) * 0.75, cy + Math.sin(a) * r]);
      }
      this.brush(svg, pts, m * 0.1, 0, '#e0162f', 'inset(50% 50% 50% 50%)', 0.28);
    } else {
      const strokes = big ? 3 : 2;
      for (let s = 0; s < strokes; s++) {
        const y0 = H * rand(0.25, 0.75);
        const ang = rand(-0.5, 0.5);
        const x0 = -W * 0.1;
        const x1 = W * 1.1;
        const y1 = y0 + Math.tan(ang) * (x1 - x0);
        this.brush(svg, line(x0, y0, x1, y1), m * rand(0.06, 0.1), s * 0.08, s % 2 ? '#e0162f' : '#2b3fa8', 'inset(0 100% 0 0)');
      }
    }
    ov.appendChild(svg);
  }

  /** One tapered, ragged sumi stroke along a polyline, revealed by a clip-path wipe. */
  private brush(svg: SVGSVGElement, pts: Array<[number, number]>, thick: number, delay: number, edgeColor: string, clipFrom: string, wipe = 0.16): void {
    const top: string[] = [];
    const bot: string[] = [];
    const n = pts.length - 1;
    for (let i = 0; i <= n; i++) {
      const k = i / n;
      const [x, y] = pts[i];
      const [ax, ay] = pts[Math.max(0, i - 1)];
      const [bx, by] = pts[Math.min(n, i + 1)];
      const tl = Math.hypot(bx - ax, by - ay) || 1;
      // normal to the stroke (points "up" for a left→right stroke)
      const nx = (by - ay) / tl;
      const ny = -(bx - ax) / tl;
      const w = thick * Math.sin(Math.PI * Math.min(1, k * 1.15)) * (0.75 + Math.random() * 0.35);
      top.push(`${(x + (nx * w) / 2).toFixed(1)},${(y + (ny * w) / 2).toFixed(1)}`);
      const j = rand(-3, 3);
      bot.unshift(`${(x - (nx * (w / 2 + j))).toFixed(1)},${(y - ny * (w / 2 + j)).toFixed(1)}`);
    }
    const anim = `heroes-wipe ${wipe}s ${delay}s ease-out forwards`;
    const poly = svgEl('polygon', { points: [...top, ...bot].join(' '), fill: '#06060c', opacity: 0.92 });
    poly.style.clipPath = clipFrom;
    poly.style.animation = anim;
    svg.appendChild(poly);
    // coloured edge line
    const edge = svgEl('polyline', { points: top.join(' '), fill: 'none', stroke: edgeColor, 'stroke-width': 3 });
    edge.style.clipPath = clipFrom;
    edge.style.animation = anim;
    svg.appendChild(edge);
    // ink splatter along the stroke
    for (let d = 0; d < 14; d++) {
      const [x, y] = pts[Math.floor(Math.random() * pts.length)];
      const c = svgEl('circle', { cx: (x + rand(-30, 30)).toFixed(1), cy: (y + rand(-thick * 1.4, thick * 1.4)).toFixed(1), r: rand(2, 9).toFixed(1), fill: '#06060c' });
      svg.appendChild(c);
    }
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    for (const a of this.arcs) {
      a.mesh.geometry.dispose();
      a.mat.dispose();
    }
    this.tiger.traverse((o) => {
      const m = o as THREE.Mesh;
      if (m.geometry) m.geometry.dispose();
      if ((o as THREE.Sprite).isSprite) ((o as THREE.Sprite).material as THREE.Material).dispose();
    });
    for (const m of this.mats) m.dispose();
    this.dropGeo.dispose();
    this.dropMat.dispose();
    this.drops.dispose();
    this.aura.geometry.dispose();
    (this.aura.material as THREE.Material).dispose();
  }
}

/* ════════════════════════ 2 蝶姐 — BLOOD BUTTERFLIES ════════════════════════ */

function wingShape(): THREE.Shape {
  const s = new THREE.Shape();
  s.moveTo(0, 0);
  s.bezierCurveTo(0.06, 0.1, 0.16, 0.12, 0.17, 0.05);
  s.bezierCurveTo(0.18, 0.0, 0.1, -0.02, 0.06, -0.02);
  s.bezierCurveTo(0.11, -0.05, 0.11, -0.12, 0.06, -0.12);
  s.bezierCurveTo(0.03, -0.12, 0.01, -0.06, 0, 0);
  return s;
}

function wingGeometry(): THREE.BufferGeometry {
  const g = new THREE.ShapeGeometry(wingShape(), 8);
  // normalise UVs to the wing's bounding box
  g.computeBoundingBox();
  const bb = g.boundingBox!;
  const uv = g.attributes.uv as THREE.BufferAttribute;
  const pos = g.attributes.position as THREE.BufferAttribute;
  for (let i = 0; i < uv.count; i++) {
    uv.setXY(i, (pos.getX(i) - bb.min.x) / (bb.max.x - bb.min.x), (pos.getY(i) - bb.min.y) / (bb.max.y - bb.min.y));
  }
  return g;
}

interface Fly {
  a0: number;
  r: number;
  y0: number;
  w: number;
  ph: number;
  shootAt: number;
  to: THREE.Vector3;
  s: number;
  /** v1: burst direction / reach */
  dir: THREE.Vector3;
  R: number;
  /** v2: position along the ribbon / cross-section offset */
  lag: number;
  ox: number;
  oy: number;
  /** v3: scatter start, slot on the giant wing, wing side, arrival delay */
  from: THREE.Vector3;
  sx: number;
  sy: number;
  wingSide: number;
  delay: number;
}

/** v1 sphere centre (chest height, slightly in front of the hero) */
const FLY_CORE = new THREE.Vector3(0, 1.25, 0.3);
/** v3 giant wing: centre behind the hero and scale of the wing outline */
const BIG_WING_C = new THREE.Vector3(0, 1.3, -0.75);
const BIG_WING_S = 9;

class BloodButterflies implements Ability {
  private group = new THREE.Group();
  private geo = wingGeometry();
  private mat = new THREE.MeshBasicMaterial({ map: wingTexture(), side: THREE.DoubleSide, transparent: true });
  private left: THREE.InstancedMesh;
  private right: THREE.InstancedMesh;
  private items: Fly[] = [];
  private petals: PetalWind;
  private rings: Array<{ mesh: THREE.Mesh; t0: number }> = [];
  private ringGeo = new THREE.TorusGeometry(0.1, 0.022, 8, 32);
  private ringMat = new THREE.MeshBasicMaterial({ color: '#d8d2dc', transparent: true, opacity: 0.6, depthWrite: false });
  private nextRing = 0.05;
  private sfxDone = false;
  private split = false;
  private aura: THREE.Mesh;
  private wing = new THREE.Matrix4();
  private body = new THREE.Matrix4();
  private mOut = new THREE.Matrix4();
  private sVec = new THREE.Vector3();
  private pFrom = new THREE.Vector3();
  private pTo = new THREE.Vector3();
  private pTmp = new THREE.Vector3();
  /** 0 orbit → dart · 1 spherical burst · 2 streaming ribbon · 3 giant wing formation */
  private v: number;
  private beatAt: number;
  private beatDone = false;
  private dirX: number;

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % 4;
    const n = count(ctx, [36, 18, 40, 64, 96]);
    this.dirX = ctx.side >= 0 ? -1 : 1;
    this.beatAt = this.v === 1 ? ctx.dur * 0.3 : this.v === 3 ? ctx.dur * 0.42 : Infinity;
    this.left = new THREE.InstancedMesh(this.geo, this.mat, n);
    this.right = new THREE.InstancedMesh(this.geo, this.mat, n);
    for (const m of [this.left, this.right]) {
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.group.add(m);
    }
    const outline = this.v === 3 ? wingShape().getSpacedPoints(Math.ceil(n / 2)) : [];
    for (let i = 0; i < n; i++) {
      // fibonacci sphere, biased toward the camera so the burst comes at the viewer
      const fy = 1 - (2 * (i + 0.5)) / n;
      const fr = Math.sqrt(1 - fy * fy);
      const fp = i * 2.39996;
      const dir = new THREE.Vector3(Math.cos(fp) * fr, fy, Math.sin(fp) * fr + 0.35).normalize();
      const o = outline.length ? outline[Math.floor(i / 2) % outline.length] : new THREE.Vector2();
      const fill = i % 5 < 3 ? 1 : rand(0.3, 0.9);
      this.items.push({
        a0: rand(0, Math.PI * 2),
        r: rand(0.75, 1.6),
        y0: rand(0, 2.3),
        w: rand(1.6, 3) * (i % 2 ? 1 : -1),
        ph: rand(0, 6),
        shootAt: this.v === 0 ? ctx.dur * rand(0.45, 0.78) : this.v === 3 ? ctx.dur * rand(0.64, 0.82) : Infinity,
        to: new THREE.Vector3(rand(-1.4, 1.4), rand(-1.2, 1.2), 0),
        s: rand(0.45, 0.95),
        dir,
        R: rand(1.3, 2.8),
        lag: (i / n) * 0.6 + rand(0, 0.02),
        ox: rand(-0.3, 0.3),
        oy: rand(-0.18, 0.18),
        from: new THREE.Vector3(rand(-3, 3), rand(-0.6, 3.2), rand(-1.2, 2)),
        sx: o.x * fill,
        sy: o.y * fill,
        wingSide: i % 2 ? 1 : -1,
        delay: rand(0, ctx.dur * 0.14),
      });
    }
    this.petals = new PetalWind(this.group, count(ctx, [40, 30, 60, 110, 160]), ['#c8102e', '#ff4d6d', '#ffd1dc', '#7a0418'], this.dirX);
    this.aura = new THREE.Mesh(new THREE.PlaneGeometry(3.6, 3.6), glowPlaneMat('#c8102e', 0));
    this.aura.position.set(0, 1.1, -0.8);
    this.group.add(this.aura);
    ctx.scene.add(this.group);
  }

  /** v2 ribbon centreline, tau 0..1 across the frame. */
  private ribbon(tau: number, out: THREE.Vector3): THREE.Vector3 {
    return out.set(this.dirX * (-3.0 + 6.0 * tau), 1.2 + 0.55 * Math.sin(tau * Math.PI * 3), 0.45 + 0.5 * Math.sin(tau * Math.PI * 2 + 0.5));
  }

  /** Position on the flapping giant wing (v3). */
  private wingSlot(b: Fly, t: number, out: THREE.Vector3): THREE.Vector3 {
    const beat = clamp01((t - this.beatAt + 0.25) / 0.3);
    const flap = (0.15 + 0.5 * (0.5 + 0.5 * Math.sin(t * 8))) * beat;
    const x = b.sx * BIG_WING_S;
    return out.set(b.wingSide * x * Math.cos(flap), b.sy * BIG_WING_S, x * Math.sin(flap)).add(BIG_WING_C);
  }

  /** Formation position / heading before a butterfly darts at the camera. Returns false when hidden. */
  private formPos(b: Fly, t: number, pos: THREE.Vector3, vel: THREE.Vector3): boolean {
    const ctx = this.ctx;
    if (this.v === 1) {
      if (t < this.beatAt) {
        const a = b.a0 + b.w * 2.5 * t;
        const r = 0.12 + 0.22 * clamp01(t / this.beatAt);
        pos.set(Math.cos(a) * r, Math.sin(a * 0.7 + b.ph) * r * 0.8, Math.sin(a) * r).add(FLY_CORE);
        vel.set(-Math.sin(a), 0.3, Math.cos(a));
      } else {
        const k = (t - this.beatAt) / 0.8;
        const R = 0.3 + easeOutCubic(Math.min(1, k)) * b.R + Math.max(0, k - 1) * 0.6;
        pos.copy(FLY_CORE).addScaledVector(b.dir, R);
        pos.y += Math.sin(t * 6 + b.ph) * 0.06;
        vel.copy(b.dir);
      }
      return true;
    }
    if (this.v === 2) {
      const tau = (t / (ctx.dur * 0.92)) * 1.65 - b.lag;
      if (tau < 0 || tau > 1) return false;
      this.ribbon(tau, pos);
      this.ribbon(tau + 0.01, vel).sub(pos);
      const th = tau * Math.PI * 4 + t * 2;
      const c = Math.cos(th);
      const s = Math.sin(th);
      pos.y += c * b.ox - s * b.oy;
      pos.z += s * b.ox + c * b.oy;
      return true;
    }
    if (this.v === 3) {
      const e = easeOutCubic(clamp01((t - b.delay) / 0.6));
      this.wingSlot(b, t, this.pTmp);
      if (e < 1) vel.copy(this.pTmp).sub(b.from);
      else vel.set(Math.sin(t * 5 + b.ph) * 0.3, 1, 0.2);
      pos.lerpVectors(b.from, this.pTmp, e);
      return true;
    }
    const a = b.a0 + b.w * t;
    const r = b.r * (0.5 + 0.5 * clamp01(t / 0.4));
    pos.set(Math.cos(a) * r, b.y0 + Math.sin(t * 2 + b.ph) * 0.2, Math.sin(a) * r * 0.8);
    vel.set(-Math.sin(a) * b.w, 0.2, Math.cos(a) * b.w * 0.8);
    return true;
  }

  update(t: number): void {
    const ctx = this.ctx;
    const cam = ctx.camera;
    const auraO = this.v === 3 ? 0.5 + 0.25 * clamp01((t - this.beatAt) / 0.2) * (0.5 + 0.5 * Math.sin(t * 8)) : 0.5;
    (this.aura.material as THREE.MeshBasicMaterial).opacity = auraO * clamp01(t / 0.3) * (1 - clamp01((t - ctx.dur * 0.8) / 0.3));
    if (this.v === 3) this.aura.scale.setScalar(1 + 0.4 * clamp01((t - this.beatAt) / 0.3));
    if (!this.sfxDone && t > 0.05) {
      this.sfxDone = true;
      const p = ctx.project(tmpV.set(0, 1.25, 0));
      ctx.sfx('ザワ…ザワ…', p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 52, -6, '#ffd1dc');
      sfx.butterflies();
    }
    if (!this.beatDone && t >= this.beatAt) {
      this.beatDone = true;
      const p = ctx.project(this.v === 1 ? FLY_CORE : BIG_WING_C);
      if (this.v === 1) {
        // the swarm bursts out of her chest
        ctx.flash('#ffd1dc', 90);
        ctx.shake(1);
        ctx.sfx('バッ', p.x - 60, p.y - 160, 74, -8, '#ff4d6d');
      } else {
        // the giant wing is complete: first beat
        ctx.flash('#ff4d6d', 80);
        ctx.sfx('ファサッ', p.x - 140, p.y - 220, 60, 6, '#ffd1dc');
      }
    }
    const pos = tmpV;
    const vel = tmpV2;
    this.items.forEach((b, i) => {
      if (t < b.shootAt) {
        if (!this.formPos(b, t, pos, vel)) {
          hide(this.left, i);
          hide(this.right, i);
          return;
        }
      } else {
        const k = clamp01((t - b.shootAt) / 0.45);
        if (k >= 1) {
          hide(this.left, i);
          hide(this.right, i);
          return;
        }
        this.formPos(b, b.shootAt, this.pFrom, vel);
        cameraPoint(cam, 1.1, b.to.x, b.to.y, this.pTo);
        pos.lerpVectors(this.pFrom, this.pTo, k * k);
        vel.copy(this.pTo).sub(this.pFrom);
      }
      if (vel.lengthSq() < 1e-8) vel.copy(UP);
      tmpQ.setFromUnitVectors(UP, vel.normalize());
      const flap = Math.sin(t * 22 + b.ph) * 1.1;
      let s = b.s * clamp01(t / 0.25);
      if (this.v === 1 && t > this.beatAt) s *= 1 + 0.5 * clamp01((t - this.beatAt) / 0.8);
      this.body.compose(pos, tmpQ, this.sVec.set(s, s, s));
      this.wing.makeRotationY(flap);
      this.left.setMatrixAt(i, this.mOut.multiplyMatrices(this.body, this.wing));
      this.wing.makeRotationY(Math.PI - flap);
      this.right.setMatrixAt(i, this.mOut.multiplyMatrices(this.body, this.wing));
    });
    this.left.instanceMatrix.needsUpdate = true;
    this.right.instanceMatrix.needsUpdate = true;
    this.petals.update(t);

    // smoke rings from the kiseru
    if (t > this.nextRing && t < ctx.dur * 0.7 && ctx.hero.smoke) {
      this.nextRing = t + 0.42;
      const m = new THREE.Mesh(this.ringGeo, this.ringMat.clone());
      ctx.hero.smoke.getWorldPosition(m.position);
      this.group.add(m);
      this.rings.push({ mesh: m, t0: t });
    }
    for (const r of this.rings) {
      const age = t - r.t0;
      // rings drift up and away from her face
      r.mesh.position.y += 0.014;
      r.mesh.position.x += (ctx.side || 1) * 0.01;
      r.mesh.position.z -= 0.004;
      r.mesh.lookAt(cam.position);
      r.mesh.scale.setScalar(0.5 + age * 1.8);
      (r.mesh.material as THREE.MeshBasicMaterial).opacity = Math.max(0, 0.45 - age * 0.4);
    }
    if (!this.split && ctx.kind === 'win' && ctx.tier >= 3 && t > ctx.dur * 0.7) {
      this.split = true;
      ctx.flash('#ffd1dc', 100);
      ctx.split(-32);
    }
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.petals.dispose();
    for (const r of this.rings) (r.mesh.material as THREE.Material).dispose();
    this.ringGeo.dispose();
    this.ringMat.dispose();
    this.geo.dispose();
    this.mat.dispose();
    this.left.dispose();
    this.right.dispose();
    this.aura.geometry.dispose();
    (this.aura.material as THREE.Material).dispose();
  }
}

/* ════════════════════════ 3 红玫 — TWIN-PISTOL BARRAGE ════════════════════════ */

class GunBarrage implements Ability {
  private group = new THREE.Group();
  private flashGeo: THREE.ShapeGeometry;
  private flashMat = new THREE.MeshBasicMaterial({ color: '#fff1b0', transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false, side: THREE.DoubleSide });
  private flashes: THREE.Mesh[] = [];
  private flashGlow: THREE.Sprite[] = [];
  private tracerGeo = new THREE.BoxGeometry(0.012, 0.012, 0.6);
  private tracerMat = new THREE.MeshBasicMaterial({ color: '#ffd34d', transparent: true, blending: THREE.AdditiveBlending, depthWrite: false });
  private tracers: THREE.InstancedMesh;
  private tItems: Array<{ t0: number; from: THREE.Vector3; to: THREE.Vector3 }> = [];
  private shellGeo = new THREE.CylinderGeometry(0.008, 0.008, 0.03, 6);
  private shellMat = toon('#e0a52a', { emissive: '#3a2000', hatch: false });
  private shells: THREE.InstancedMesh;
  private sItems: Body[] = [];
  private chips: ChipSwarm;
  private shots = 0;
  private nextShot = 0.12;
  private rate: number;
  private end: number;
  private sfxDone = false;
  private holes = 0;
  private kick = [0, 0];
  /** 0 random spray · 1 fan sweep in triple-tap bursts · 2 360° ring, accelerating · 3 heart of bullet holes */
  private v: number;
  /** expected number of shots in the window (pattern layout) */
  private total: number;
  private holeCap: number;
  private heartDone = false;

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % 4;
    const star = new THREE.Shape();
    for (let i = 0; i < 16; i++) {
      const a = (i / 16) * Math.PI * 2;
      const r = i % 2 ? 0.04 : 0.16;
      if (i === 0) star.moveTo(Math.cos(a) * r, Math.sin(a) * r);
      else star.lineTo(Math.cos(a) * r, Math.sin(a) * r);
    }
    this.flashGeo = new THREE.ShapeGeometry(star);
    for (let g = 0; g < 2; g++) {
      const m = new THREE.Mesh(this.flashGeo, this.flashMat);
      m.renderOrder = 10;
      m.visible = false;
      this.group.add(m);
      this.flashes.push(m);
      const gl = glowSprite('#ffb030', 0.6, 0);
      this.group.add(gl);
      this.flashGlow.push(gl);
    }
    const tn = 48;
    this.tracers = new THREE.InstancedMesh(this.tracerGeo, this.tracerMat, tn);
    this.tracers.frustumCulled = false;
    for (let i = 0; i < tn; i++) {
      this.tItems.push({ t0: 99, from: new THREE.Vector3(), to: new THREE.Vector3() });
      hide(this.tracers, i);
    }
    const sn = 60;
    this.shells = new THREE.InstancedMesh(this.shellGeo, this.shellMat, sn);
    this.shells.frustumCulled = false;
    for (let i = 0; i < sn; i++) {
      this.sItems.push({ p: new THREE.Vector3(), v: new THREE.Vector3(), r: new THREE.Euler(), w: new THREE.Vector3(), t0: 99, life: 0.9, s: 1 });
      hide(this.shells, i);
    }
    for (const m of [this.tracers, this.shells]) {
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.group.add(m);
    }
    this.chips = new ChipSwarm(this.group, count(ctx, [30, 14, 40, 70, 110]), -4);
    this.rate = ctx.kind !== 'win' ? 12 : [0, 7, 11, 15, 20][ctx.tier];
    this.end = ctx.dur * 0.82;
    const win = ctx.kind === 'win';
    this.holeCap = win ? 4 + ctx.tier * 2 : 6;
    if (this.v === 1) this.holeCap += 2;
    if (this.v === 2) this.holeCap = win ? 6 + ctx.tier * 3 : 10;
    // the heart is drawn at a steadier, slightly slower cadence
    this.total = Math.max(8, Math.floor((this.end - this.nextShot) * this.rate * (this.v === 3 ? 0.85 : 1)));
    this.tracerMat.color.set(['#ffd34d', '#ffd34d', '#fff1b0', '#ff5a7a'][this.v]);
    ctx.scene.add(this.group);
  }

  /** Seconds until the next shot (per-variant cadence). */
  private interval(t: number): number {
    if (this.v === 1) return this.shots % 3 === 0 ? 2.4 / this.rate : 1 / (this.rate * 1.8);
    if (this.v === 2) return 1 / (this.rate * (0.55 + 1.1 * clamp01(t / this.end)));
    if (this.v === 3) return this.shots >= this.total - 2 ? 0.5 / this.rate : 1 / (this.rate * 0.85);
    return 1 / this.rate;
  }

  /** Heart curve point for s in 0..1 (screen units, y up, ~-1..1). */
  private heart(s: number): { x: number; y: number } {
    const a = s * Math.PI * 2;
    const x = 16 * Math.pow(Math.sin(a), 3);
    const y = 13 * Math.cos(a) - 5 * Math.cos(2 * a) - 2 * Math.cos(3 * a) - Math.cos(4 * a);
    return { x: x / 17, y: (y + 2) / 17 };
  }

  /** Impact point (cameraPoint sx, sy) for shot number `n` (1-based) and whether it leaves a hole. */
  private aim(n: number): { sx: number; sy: number; hole: boolean; size: number } {
    const ctx = this.ctx;
    const hh = heroHalf(ctx.side);
    const aspect = ctx.camera.aspect || 1;
    if (this.v === 1) {
      // sweep across the hero's half and back, along a shallow arc
      const p = (n - 1) / Math.max(1, this.total - 1);
      const tri = p < 0.5 ? p * 2 : 2 - p * 2;
      const sx = hh.x0 + (hh.x1 - hh.x0) * tri;
      const u = (sx - hh.cx) / ((hh.x1 - hh.x0) / 2);
      const sy = hh.cy - 0.1 + 0.45 * (1 - u * u) + rand(-0.04, 0.04);
      return { sx, sy, hole: n % 2 === 0, size: 0.85 };
    }
    if (this.v === 2) {
      // a ring of fire spinning round the hero, spiralling outward each lap
      const lap = Math.floor((n - 1) / 12);
      const a = ((n - 1) / 12) * Math.PI * 2 * (ctx.side > 0 ? -1 : 1) + Math.PI / 2;
      const r = (ctx.side === 0 ? 0.38 : 0.5) + lap * 0.14;
      return { sx: hh.cx + (Math.cos(a) * r) / aspect, sy: hh.cy + Math.sin(a) * r, hole: n % 2 === 1, size: 0.8 };
    }
    if (this.v === 3) {
      if (n <= this.total) {
        const h = this.heart((n - 1) / this.total);
        const k = ctx.side === 0 ? 0.42 : 0.55;
        const every = Math.max(1, Math.ceil(this.total / 24));
        return { sx: hh.cx + (h.x * k) / aspect, sy: hh.cy + h.y * k, hole: (n - 1) % every === 0, size: 0.6 };
      }
      return { sx: rand(hh.x0, hh.x1), sy: rand(-0.8, 0.8), hole: false, size: 0.6 };
    }
    // keep impacts on the hero's half so titles stay readable
    const sx = ctx.side === 0 ? rand(-0.9, 0.9) : ctx.side < 0 ? rand(-1, 0.15) : rand(-0.15, 1);
    const sy = ctx.side === 0 ? rand(-0.05, 0.9) : rand(-0.9, 0.9);
    return { sx, sy, hole: n % 3 === 0, size: 1 };
  }

  /** v3 finale: a crimson heart drawn through the bullet holes. */
  private heartOutline(): void {
    const ctx = this.ctx;
    const hh = heroHalf(ctx.side);
    const aspect = ctx.camera.aspect || 1;
    const k = ctx.side === 0 ? 0.42 : 0.55;
    let d = '';
    for (let i = 0; i <= 64; i++) {
      const h = this.heart(i / 64);
      const p = ctx.project(cameraPoint(ctx.camera, 0.6, hh.cx + (h.x * k) / aspect, hh.cy + h.y * k, tmpV));
      d += `${i ? 'L' : 'M'}${p.x.toFixed(1)} ${p.y.toFixed(1)} `;
    }
    const W = ctx.overlay.clientWidth || innerWidth;
    const H = ctx.overlay.clientHeight || innerHeight;
    const svg = svgEl('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}` });
    svg.style.cssText = 'position:absolute;inset:0;pointer-events:none;overflow:visible';
    for (const [stroke, width] of [
      ['#140306', 9],
      ['#e0162f', 4.5],
    ] as const) {
      const path = svgEl('path', { d: d + 'Z', stroke, 'stroke-width': width, fill: 'none', 'stroke-linejoin': 'round', pathLength: 1 });
      path.style.strokeDasharray = '1';
      path.style.strokeDashoffset = '1';
      path.style.animation = 'heroes-draw 0.32s ease-out forwards';
      svg.appendChild(path);
    }
    ctx.overlay.appendChild(svg);
    const c = ctx.project(cameraPoint(ctx.camera, 0.6, hh.cx, hh.cy + 0.1, tmpV));
    ctx.sfx('ズキューン', c.x - 150, c.y - 40, 64, -8, '#ff4d6d');
    ctx.flash('#ff4d6d', 90);
    ctx.shake(2);
  }

  private fire(t: number): void {
    const ctx = this.ctx;
    const g = this.shots % 2;
    this.shots++;
    const tip = g === 0 ? ctx.hero.tip : (ctx.hero.tip2 ?? ctx.hero.tip);
    const from = tip.getWorldPosition(new THREE.Vector3());
    // muzzle flash
    const fl = this.flashes[g];
    fl.visible = true;
    fl.position.copy(from);
    fl.lookAt(ctx.camera.position);
    fl.rotation.z = rand(0, Math.PI);
    fl.scale.setScalar(rand(0.9, 1.5));
    fl.userData.t = t;
    this.flashGlow[g].position.copy(from);
    this.flashGlow[g].material.opacity = 1;
    this.kick[g] = 1;
    // tracer
    const ti = this.shots % this.tItems.length;
    const aim = this.aim(this.shots);
    const to = cameraPoint(ctx.camera, 0.6, aim.sx, aim.sy, new THREE.Vector3());
    this.tItems[ti] = { t0: t, from, to };
    // ejected shell
    const si = this.shots % this.sItems.length;
    const b = this.sItems[si];
    b.t0 = t;
    b.p.copy(from);
    b.v.set(rand(-0.8, 0.8) + (g ? 1 : -1) * 0.9, rand(1.4, 2.4), rand(-0.3, 0.3));
    b.w.set(rand(-20, 20), rand(-20, 20), rand(-20, 20));
    b.life = 0.9;
    // every few shots: a bullet hole on the "screen" + exploding chips
    if (aim.hole && (this.v === 3 || this.holes < this.holeCap)) {
      this.holes++;
      this.bulletHole(to, aim.size);
      // the heart leaves lots of small holes: only every third one sprays chips
      if (this.v === 3 && this.holes % 3 !== 1) return;
      const c0 = (this.holes * 7) % this.chips.bodies.length;
      for (let k = 0; k < 6; k++) {
        const i = (c0 + k) % this.chips.bodies.length;
        const v = new THREE.Vector3(rand(-1, 1), rand(0, 1.4), rand(-1.4, -0.2)).multiplyScalar(rand(1.5, 3));
        this.chips.launch(i, t, cameraPoint(ctx.camera, 1.4, rand(-0.7, 0.7), rand(-0.6, 0.6), new THREE.Vector3()), v, 0.8, 1.4);
      }
    }
  }

  private bulletHole(world: THREE.Vector3, size = 1): void {
    const p = this.ctx.project(world);
    const r = rand(10, 16) * size;
    const svg = svgEl('svg', { width: 160, height: 160, viewBox: '-80 -80 160 160' });
    svg.style.cssText = `position:absolute;left:${p.x - 80}px;top:${p.y - 80}px;pointer-events:none;overflow:visible`;
    let d = '';
    for (let i = 0; i < 9; i++) {
      const a = (i / 9) * Math.PI * 2 + rand(-0.2, 0.2);
      const l = rand(30, 70) * size;
      d += `M${(Math.cos(a) * r).toFixed(1)} ${(Math.sin(a) * r).toFixed(1)} L${(Math.cos(a + 0.1) * l * 0.5).toFixed(1)} ${(Math.sin(a + 0.1) * l * 0.5).toFixed(1)} L${(Math.cos(a) * l).toFixed(1)} ${(Math.sin(a) * l).toFixed(1)} `;
    }
    svg.appendChild(svgEl('path', { d, stroke: '#140306', 'stroke-width': 4, fill: 'none' }));
    svg.appendChild(svgEl('path', { d, stroke: '#fff3d0', 'stroke-width': 1.6, fill: 'none' }));
    svg.appendChild(svgEl('circle', { r: r + 4, fill: '#fff3d0', stroke: '#140306', 'stroke-width': 3 }));
    svg.appendChild(svgEl('circle', { r, fill: '#140306' }));
    svg.style.animation = 'heroes-pop 0.14s ease-out';
    this.ctx.overlay.appendChild(svg);
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    if (!this.sfxDone && t > 0.05) {
      this.sfxDone = true;
      const p = ctx.project(tmpV.set(0, 1.25, 0));
      ctx.sfx('バババババ', p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 60, -8, '#ffe14d');
    }
    while (t > this.nextShot && t < this.end) {
      this.fire(t);
      sfx.gunshot();
      this.nextShot += this.interval(t);
      if (this.shots % 6 === 0) ctx.shake(1);
    }
    if (this.v === 3 && !this.heartDone && (this.shots >= this.total || t >= this.end)) {
      this.heartDone = true;
      this.heartOutline();
    }
    // recoil on the arms (pose is re-applied every frame before this)
    for (let g = 0; g < 2; g++) {
      this.kick[g] = Math.max(0, this.kick[g] - dt * 14);
      const sh = g === 0 ? ctx.hero.joints.shoulderR : ctx.hero.joints.shoulderL;
      sh.rotation.x -= this.kick[g] * 0.22;
      const fl = this.flashes[g];
      if (fl.visible && t - (fl.userData.t as number) > 0.05) fl.visible = false;
      this.flashGlow[g].material.opacity = Math.max(0, this.flashGlow[g].material.opacity - dt * 12);
    }
    this.tItems.forEach((it, i) => {
      const k = (t - it.t0) / 0.09;
      if (k < 0 || k > 1) {
        hide(this.tracers, i);
        return;
      }
      tmpObj.position.lerpVectors(it.from, it.to, k);
      tmpObj.lookAt(it.to);
      tmpObj.scale.set(1, 1, 1 - k * 0.5);
      tmpObj.updateMatrix();
      this.tracers.setMatrixAt(i, tmpObj.matrix);
    });
    this.tracers.instanceMatrix.needsUpdate = true;
    this.sItems.forEach((b, i) => {
      const age = t - b.t0;
      if (age < 0 || age > b.life) {
        hide(this.shells, i);
        return;
      }
      b.v.y -= 7 * dt;
      b.p.addScaledVector(b.v, dt);
      b.r.x += b.w.x * dt;
      b.r.y += b.w.y * dt;
      tmpObj.position.copy(b.p);
      tmpObj.rotation.copy(b.r);
      tmpObj.scale.setScalar(1.6);
      tmpObj.updateMatrix();
      this.shells.setMatrixAt(i, tmpObj.matrix);
    });
    this.shells.instanceMatrix.needsUpdate = true;
    this.chips.update(t, dt);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.chips.dispose();
    this.flashGeo.dispose();
    this.flashMat.dispose();
    for (const g of this.flashGlow) g.material.dispose();
    this.tracerGeo.dispose();
    this.tracerMat.dispose();
    this.shellGeo.dispose();
    this.shellMat.dispose();
    this.tracers.dispose();
    this.shells.dispose();
  }
}

/* ════════════════════════ 99 莉莎 — DEALER GLAM ════════════════════════ */

/** Ace-of-hearts face and casino card back (shared, cached textures). */
function cardTextures(): { face: THREE.CanvasTexture; back: THREE.CanvasTexture } {
  return { face: cardFaceTexture('A', '♥'), back: cardBackTexture() };
}

interface Ribbon {
  mesh: THREE.Mesh;
  pos: THREE.BufferAttribute;
  x0: number;
  z0: number;
  t0: number;
  ph: number;
}

const RIBBON_SEG = 36;

class DealerGlam implements Ability {
  private group = new THREE.Group();
  /** 0 petals + chips · 1 card fan → flung cards · 2 chip double-helix fountain · 3 confetti cannons + gold streamers */
  private v: number;
  private petals: PetalWind | null = null;
  private chips: ChipSwarm | null = null;
  private glitter: THREE.Points;
  private gGeo = new THREE.BufferGeometry();
  private gMat: THREE.PointsMaterial;
  private launched = false;
  private disposables: Array<THREE.BufferGeometry | THREE.Material> = [];
  // v1: cards
  private faces: THREE.InstancedMesh | null = null;
  private backs: THREE.InstancedMesh | null = null;
  private cards: Array<{ a: number; flingAt: number; to: THREE.Vector3; spin: number }> = [];
  private flungSfx = false;
  // v2: chip helix
  private helix: Array<{ start: number; strand: number; done: boolean }> = [];
  private crown: THREE.Sprite | null = null;
  // v3: confetti + ribbons
  private conf: THREE.InstancedMesh | null = null;
  private cItems: Array<Body & { ph: number }> = [];
  private ribbons: Ribbon[] = [];
  private pA = new THREE.Vector3();
  private pB = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % 4;
    if (this.v === 0) {
      this.petals = new PetalWind(this.group, Math.round(70 * ctx.q), ['#c8102e', '#e8243f', '#7a0418', '#ffd1dc'], ctx.side >= 0 ? -1 : 1);
      this.chips = new ChipSwarm(this.group, Math.round(36 * ctx.q), -2.4);
    } else if (this.v === 1) this.buildCards();
    else if (this.v === 2) {
      const n = Math.max(14, Math.round(44 * ctx.q));
      this.chips = new ChipSwarm(this.group, n, -2.6);
      for (let i = 0; i < n; i++) this.helix.push({ start: 0.12 + (i / n) * ctx.dur * 0.5, strand: i % 2, done: false });
      this.crown = glowSprite('#ffcf3a', 0.9, 0);
      this.crown.position.set(0, 2.62, 0.1);
      this.group.add(this.crown);
    } else this.buildConfetti();
    const n = Math.round(220 * ctx.q);
    const pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      pos[i * 3] = rand(-2.5, 2.5);
      pos[i * 3 + 1] = rand(0, 3);
      pos[i * 3 + 2] = rand(-1, 2.5);
    }
    this.gGeo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.gMat = new THREE.PointsMaterial({ map: glowTexture(), color: this.v === 1 ? '#fff1b0' : '#ffd34d', size: 0.06, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
    this.glitter = new THREE.Points(this.gGeo, this.gMat);
    this.group.add(this.glitter);
    ctx.scene.add(this.group);
  }

  private buildCards(): void {
    const ctx = this.ctx;
    const n = Math.max(7, Math.round(17 * ctx.q) | 1);
    const tex = cardTextures();
    const faceGeo = new THREE.PlaneGeometry(0.3, 0.42);
    const backGeo = new THREE.PlaneGeometry(0.3, 0.42).rotateY(Math.PI);
    const faceMat = new THREE.MeshBasicMaterial({ map: tex.face });
    const backMat = new THREE.MeshBasicMaterial({ map: tex.back });
    this.disposables.push(faceGeo, backGeo, faceMat, backMat);
    this.faces = new THREE.InstancedMesh(faceGeo, faceMat, n);
    this.backs = new THREE.InstancedMesh(backGeo, backMat, n);
    for (const m of [this.faces, this.backs]) {
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.group.add(m);
    }
    const flip = ctx.side > 0;
    for (let i = 0; i < n; i++) {
      const order = flip ? n - 1 - i : i;
      this.cards.push({
        a: (-1 + (2 * i) / (n - 1)) * 1.3,
        flingAt: ctx.dur * 0.46 + (order / n) * ctx.dur * 0.3,
        to: new THREE.Vector3(rand(-1.1, 1.1), rand(-0.9, 0.9), 0),
        spin: rand(4, 8) * (i % 2 ? 1 : -1),
      });
    }
  }

  private buildConfetti(): void {
    const ctx = this.ctx;
    const n = Math.max(40, Math.round(240 * ctx.q));
    const geo = new THREE.PlaneGeometry(0.035, 0.06);
    const mat = new THREE.MeshBasicMaterial({ side: THREE.DoubleSide });
    this.disposables.push(geo, mat);
    this.conf = new THREE.InstancedMesh(geo, mat, n);
    this.conf.frustumCulled = false;
    this.conf.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    const cols = ['#ffd34d', '#fff1b0', '#c8102e', '#ffffff', '#e8b030'];
    for (let i = 0; i < n; i++) {
      this.conf.setColorAt(i, new THREE.Color(cols[i % cols.length]));
      this.cItems.push({ p: new THREE.Vector3(), v: new THREE.Vector3(), r: new THREE.Euler(), w: new THREE.Vector3(), t0: 99, life: 1, s: rand(0.8, 1.4), ph: rand(0, 6) });
      hide(this.conf, i);
    }
    this.group.add(this.conf);
    // gold / crimson streamers unfurling from above
    const nR = ctx.q >= 0.5 ? 5 : 3;
    const rCols = ['#ffcf3a', '#c8102e', '#fff1b0'];
    const idx: number[] = [];
    for (let j = 0; j < RIBBON_SEG; j++) {
      const a = j * 2;
      idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
    }
    for (let j = 0; j < nR; j++) {
      const geo2 = new THREE.BufferGeometry();
      const pos = new THREE.BufferAttribute(new Float32Array((RIBBON_SEG + 1) * 2 * 3), 3);
      pos.setUsage(THREE.DynamicDrawUsage);
      geo2.setAttribute('position', pos);
      geo2.setIndex(idx);
      const m2 = new THREE.MeshBasicMaterial({ color: rCols[j % rCols.length], side: THREE.DoubleSide });
      this.disposables.push(geo2, m2);
      const mesh = new THREE.Mesh(geo2, m2);
      mesh.frustumCulled = false;
      this.group.add(mesh);
      const x0 = -1.8 + (3.6 * j) / Math.max(1, nR - 1);
      const edge = Math.abs(x0) > 1.2;
      this.ribbons.push({ mesh, pos, x0, z0: edge ? rand(0.5, 0.9) : rand(-0.75, -0.35), t0: 0.18 + j * 0.09, ph: rand(0, 6) });
    }
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    if (!this.launched && t > 0.15) {
      this.launched = true;
      sfx.dealerGlam();
      if (this.v === 0 && this.chips) {
        this.chips.bodies.forEach((_b, i) => {
          const to = cameraPoint(ctx.camera, 0.8, rand(-1.2, 1.2), rand(-1, 1), new THREE.Vector3());
          const from = new THREE.Vector3(rand(-0.6, 0.6), rand(0.6, 1.2), 0.4);
          const v = to.sub(from).multiplyScalar(rand(1.6, 2.4));
          v.y += 1.2;
          this.chips!.launch(i, t + rand(0, 0.35), from, v, 0.9, 1.3);
        });
      } else if (this.v === 3) this.popConfetti(t);
      else if (this.v === 2) {
        const p = ctx.project(tmpV.set(0, 1.6, 0));
        ctx.sfx('ジャラララ', p.x + (ctx.side || 1) * 110 - 90, p.y - 60, 52, -6, '#ffd34d');
      }
    }
    this.gMat.size = 0.05 + Math.abs(Math.sin(t * 14)) * 0.04;
    this.glitter.rotation.y = t * (this.v === 2 ? 1.2 : 0.3);
    this.petals?.update(t);
    if (this.v === 1) this.updateCards(t);
    this.chips?.update(t, dt);
    if (this.v === 2) this.updateHelix(t);
    if (this.v === 3) this.updateConfetti(t, dt);
  }

  private updateCards(t: number): void {
    const ctx = this.ctx;
    const faces = this.faces!;
    const backs = this.backs!;
    const open = easeOutCubic(clamp01((t - 0.1) / 0.5));
    const P = this.pA.set(0, 0.95, -0.35);
    const Rf = 1.2;
    this.cards.forEach((c, i) => {
      const a = c.a * open;
      const fan = this.pB.set(P.x + Math.sin(a) * Rf, P.y + Math.cos(a) * Rf * 0.95, P.z + i * 0.004);
      let ry = Math.PI;
      let rz = a + Math.sin(t * 3 + i) * 0.03;
      let s = clamp01((t - 0.05 - i * 0.012) / 0.2);
      if (t >= c.flingAt) {
        const k = (t - c.flingAt) / 0.5;
        if (k >= 1) {
          hide(faces, i);
          hide(backs, i);
          return;
        }
        if (!this.flungSfx) {
          this.flungSfx = true;
          const p = ctx.project(fan);
          ctx.sfx('シャッ', p.x - 40, p.y - 80, 56, -10, '#ffd34d');
        }
        const to = cameraPoint(ctx.camera, 0.9, c.to.x, c.to.y, tmpV2);
        fan.lerp(to, k * k);
        fan.y += Math.sin(Math.PI * k) * 0.3;
        ry = Math.PI * (1 - Math.min(1, k * 1.6));
        rz = a + k * c.spin;
        s = 1 + k * 0.4;
      }
      tmpObj.position.copy(fan);
      tmpObj.rotation.set(0, ry, rz);
      tmpObj.scale.setScalar(Math.max(0.0001, s));
      tmpObj.updateMatrix();
      faces.setMatrixAt(i, tmpObj.matrix);
      backs.setMatrixAt(i, tmpObj.matrix);
    });
    faces.instanceMatrix.needsUpdate = true;
    backs.instanceMatrix.needsUpdate = true;
  }

  /** v2: chips ride a golden double helix up around her, then fountain out at the top. */
  private updateHelix(t: number): void {
    const chips = this.chips!;
    let active = 0;
    this.helix.forEach((h, i) => {
      if (h.done) return;
      const k = (t - h.start) / 0.7;
      if (k < 0) return;
      const kk = Math.min(1, k);
      const y = 0.15 + kk * 2.5;
      const ang = h.strand * Math.PI + y * 3.2 + t * 2.2;
      const r = 0.65 - kk * 0.2;
      const p = this.pA.set(Math.cos(ang) * r, y, Math.sin(ang) * r * 0.85 + 0.1);
      if (k >= 1) {
        h.done = true;
        chips.launch(i, t, p, new THREE.Vector3(Math.cos(ang) * rand(1.5, 2.5), rand(2, 3.5), Math.sin(ang) * 1.2 + rand(0.6, 1.4)), 1.1, 1.3);
        return;
      }
      active++;
      chips.pose(i, p, 1.2, -ang, t * 6 + i, 1.3 * clamp01(k * 6));
    });
    if (this.crown) this.crown.material.opacity = (active > 0 ? 0.85 : Math.max(0, this.crown.material.opacity - 0.05)) * (0.8 + 0.2 * Math.sin(t * 20));
  }

  /** v3: two confetti cannons fire from the bottom corners. */
  private popConfetti(t: number): void {
    this.cItems.forEach((c, i) => {
      const left = i % 2 === 0;
      const sgn = left ? 1 : -1;
      c.t0 = t + (left ? 0 : 0.12) + rand(0, 0.08);
      c.p.set(-sgn * 1.6, 0.1, 0.9);
      c.v.set(sgn * rand(0.6, 2.2), rand(4.2, 6.4), rand(-1.2, 0.2));
      c.r.set(rand(0, 6), rand(0, 6), rand(0, 6));
      c.w.set(rand(-12, 12), rand(-12, 12), rand(-12, 12));
      c.life = this.ctx.dur + 1;
    });
    const p = this.ctx.project(tmpV.set(0, 1.4, 0));
    this.ctx.sfx('パパーン', p.x - 120, p.y - 120, 60, -6, '#ffd34d');
  }

  private updateConfetti(t: number, dt: number): void {
    const ctx = this.ctx;
    const conf = this.conf!;
    const out = 1 - clamp01((t - ctx.dur * 0.85) / (ctx.dur * 0.15));
    this.cItems.forEach((c, i) => {
      const age = t - c.t0;
      if (age < 0 || age > c.life) {
        hide(conf, i);
        return;
      }
      c.v.y -= 4 * dt;
      c.v.multiplyScalar(1 - Math.min(0.5, dt * 3));
      c.p.addScaledVector(c.v, dt);
      c.p.x += Math.sin(t * 7 + c.ph) * dt * 0.5;
      c.r.x += c.w.x * dt;
      c.r.y += c.w.y * dt;
      c.r.z += c.w.z * dt;
      tmpObj.position.copy(c.p);
      tmpObj.rotation.copy(c.r);
      tmpObj.scale.setScalar(c.s * Math.min(1, age * 10) * out);
      tmpObj.updateMatrix();
      conf.setMatrixAt(i, tmpObj.matrix);
    });
    conf.instanceMatrix.needsUpdate = true;
    const L = 3.0;
    const w = 0.045;
    for (const r of this.ribbons) {
      const u = easeOutCubic(clamp01((t - r.t0) / 0.8));
      const top = 3.3 - Math.max(0, t - r.t0 - 0.5) * 0.5;
      for (let j = 0; j <= RIBBON_SEG; j++) {
        const s = j / RIBBON_SEG;
        const y = top - s * L * u;
        const amp = 0.05 + 0.25 * s;
        const x = r.x0 + Math.sin(s * 6 + t * 4 + r.ph) * amp;
        const z = r.z0 + Math.cos(s * 5 + t * 3.5 + r.ph) * 0.12;
        const th = s * 7 + t * 3 + r.ph;
        const cx = Math.cos(th) * w * out;
        const cz = Math.sin(th) * w * out;
        r.pos.setXYZ(j * 2, x - cx, y, z - cz);
        r.pos.setXYZ(j * 2 + 1, x + cx, y, z + cz);
      }
      r.pos.needsUpdate = true;
    }
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.petals?.dispose();
    this.chips?.dispose();
    this.faces?.dispose();
    this.backs?.dispose();
    this.conf?.dispose();
    this.crown?.material.dispose();
    for (const d of this.disposables) d.dispose();
    this.gGeo.dispose();
    this.gMat.dispose();
  }
}

/* ════════════════════════ 4 莉莎 — CARD MAGIC ════════════════════════ */

type Suit = '♥' | '♦' | '♠' | '♣';
const CARD_W = 0.3;
const CARD_H = 0.42;
const MIXED_DECK: Array<[string, Suit]> = [
  ['A', '♠'],
  ['A', '♥'],
  ['K', '♥'],
  ['Q', '♠'],
  ['J', '♥'],
  ['10', '♦'],
];
const ROYAL_FLUSH: Array<[string, Suit]> = [
  ['10', '♥'],
  ['J', '♥'],
  ['Q', '♥'],
  ['K', '♥'],
  ['A', '♥'],
];

/** Instanced two-sided playing cards: card i shows face kinds[i % kinds.length]. */
class CardDeck {
  private faces: THREE.InstancedMesh[] = [];
  private back: THREE.InstancedMesh;
  private faceGeo = new THREE.PlaneGeometry(CARD_W, CARD_H);
  private backGeo = new THREE.PlaneGeometry(CARD_W, CARD_H).rotateY(Math.PI);
  private mats: THREE.Material[] = [];
  constructor(
    parent: THREE.Object3D,
    readonly n: number,
    private kinds: Array<[string, Suit]>,
  ) {
    const T = kinds.length;
    kinds.forEach(([rank, suit], k) => {
      const mat = new THREE.MeshBasicMaterial({ map: cardFaceTexture(rank, suit) });
      this.mats.push(mat);
      const m = new THREE.InstancedMesh(this.faceGeo, mat, Math.max(1, Math.ceil((n - k) / T)));
      this.faces.push(m);
    });
    const backMat = new THREE.MeshBasicMaterial({ map: cardBackTexture() });
    this.mats.push(backMat);
    this.back = new THREE.InstancedMesh(this.backGeo, backMat, n);
    for (const m of [...this.faces, this.back]) {
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      for (let i = 0; i < m.count; i++) hide(m, i);
      parent.add(m);
    }
  }
  /** Place card i at tmpObj's current transform. */
  set(i: number): void {
    tmpObj.updateMatrix();
    const T = this.kinds.length;
    this.back.setMatrixAt(i, tmpObj.matrix);
    this.faces[i % T].setMatrixAt(Math.floor(i / T), tmpObj.matrix);
  }
  hide(i: number): void {
    const T = this.kinds.length;
    hide(this.back, i);
    hide(this.faces[i % T], Math.floor(i / T));
  }
  commit(): void {
    this.back.instanceMatrix.needsUpdate = true;
    for (const f of this.faces) f.instanceMatrix.needsUpdate = true;
  }
  dispose(): void {
    for (const m of [...this.faces, this.back]) {
      m.removeFromParent();
      m.dispose();
    }
    this.faceGeo.dispose();
    this.backGeo.dispose();
    for (const m of this.mats) m.dispose();
  }
}

interface FlyCard {
  /** launch time (ability seconds) */
  t0: number;
  from: THREE.Vector3;
  /** screen-space target (cameraPoint units) or orbit params, per variant */
  sx: number;
  sy: number;
  spin: number;
  tilt: number;
  yaw: number;
  stuck: boolean;
  /** v2: orbit phase, height, radius · v3: fall speed */
  a: number;
  h: number;
  r: number;
  ph: number;
  /** v2/v3: free flight after the burst */
  p: THREE.Vector3;
  v: THREE.Vector3;
  launched: boolean;
}

class CardMagic implements Ability {
  private group = new THREE.Group();
  /** 0 thrown cards stick in the screen · 1 royal flush dealt and flipped · 2 card cyclone bursts outward · 3 card spring over her head, then card rain */
  private v: number;
  private deck: CardDeck;
  private cards: FlyCard[] = [];
  private chips: ChipSwarm | null = null;
  private glitter: THREE.Points;
  private gGeo = new THREE.BufferGeometry();
  private gMat: THREE.PointsMaterial;
  private glows: THREE.Sprite[] = [];
  private petals: PetalWind;
  private kissed = false;
  private announced = false;
  private finale = false;
  private stuckCount = 0;
  /** v3: cards in the spring (the rest rain) */
  private nSpring = 0;
  private right = new THREE.Vector3();
  private up = new THREE.Vector3();
  private pA = new THREE.Vector3();
  private pB = new THREE.Vector3();
  private pC = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % 4;
    const blank = (): FlyCard => ({
      t0: 99,
      from: new THREE.Vector3(),
      sx: 0,
      sy: 0,
      spin: 0,
      tilt: 0,
      yaw: 0,
      stuck: false,
      a: 0,
      h: 0,
      r: 0,
      ph: rand(0, 6),
      p: new THREE.Vector3(),
      v: new THREE.Vector3(),
      launched: false,
    });
    const hh = heroHalf(ctx.side);
    if (this.v === 0) {
      const n = count(ctx, [9, 5, 8, 12, 16]);
      this.deck = new CardDeck(this.group, n, MIXED_DECK);
      const span = ctx.dur * 0.62;
      for (let i = 0; i < n; i++) {
        const c = blank();
        c.t0 = 0.08 + (i / n) * span;
        // aim inside the hero's half so the titles stay readable
        c.sx = rand(hh.x0 + 0.08, hh.x1 - 0.08);
        c.sy = ctx.side === 0 ? rand(-0.1, 0.85) : rand(-0.8, 0.8);
        c.spin = rand(18, 26) * (i % 2 ? 1 : -1);
        c.tilt = rand(-0.9, 0.9);
        c.yaw = rand(-0.35, 0.35);
        this.cards.push(c);
      }
      this.chips = new ChipSwarm(this.group, count(ctx, [24, 12, 24, 40, 60]), -4);
    } else if (this.v === 1) {
      this.deck = new CardDeck(this.group, 5, ROYAL_FLUSH);
      for (let k = 0; k < 5; k++) {
        const c = blank();
        c.t0 = 0.04 + k * 0.1;
        c.h = ctx.dur * 0.36 + k * Math.min(0.14, ctx.dur * 0.05); // flip time
        c.spin = rand(10, 14) * (k % 2 ? 1 : -1);
        this.cards.push(c);
        const g = glowSprite('#ffd34d', 0.7, 0);
        this.group.add(g);
        this.glows.push(g);
      }
      this.chips = new ChipSwarm(this.group, count(ctx, [40, 20, 36, 60, 90]), -3.4);
    } else if (this.v === 2) {
      const n = count(ctx, [34, 20, 30, 44, 60]);
      this.deck = new CardDeck(this.group, n, MIXED_DECK);
      for (let i = 0; i < n; i++) {
        const c = blank();
        const u = i / n;
        c.t0 = 0.04 + u * Math.min(0.4, ctx.dur * 0.4);
        c.a = u * Math.PI * 2 * 3.2;
        c.h = 0.15 + u * 2.3;
        c.r = 0.7 + Math.sin(u * Math.PI) * 0.25;
        c.spin = rand(-3, 3);
        this.cards.push(c);
      }
    } else {
      this.nSpring = count(ctx, [26, 16, 24, 32, 44]);
      const nRain = count(ctx, [22, 10, 18, 30, 44]);
      this.deck = new CardDeck(this.group, this.nSpring + nRain, MIXED_DECK);
      for (let i = 0; i < this.nSpring; i++) {
        const c = blank();
        c.t0 = 0.08 + (i / this.nSpring) * ctx.dur * 0.42;
        this.cards.push(c);
      }
      for (let i = 0; i < nRain; i++) {
        const c = blank();
        c.t0 = ctx.dur * 0.52 + rand(0, ctx.dur * 0.25);
        c.sx = rand(hh.x0, hh.x1);
        c.a = rand(2.2, 3.2); // fall speed (screen units / s)
        c.spin = rand(-6, 6);
        c.tilt = rand(0, 6);
        this.cards.push(c);
      }
      this.chips = new ChipSwarm(this.group, count(ctx, [24, 10, 20, 36, 56]), -3.6);
    }
    // red-rose petals drifting through every variant
    this.petals = new PetalWind(this.group, Math.round(56 * ctx.q) + 6, ['#c8102e', '#e8243f', '#ff6b8b', '#ffd1dc'], ctx.side >= 0 ? -1 : 1);
    const n = Math.round(200 * ctx.q);
    const pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      pos[i * 3] = rand(-2.5, 2.5);
      pos[i * 3 + 1] = rand(0, 3);
      pos[i * 3 + 2] = rand(-1, 2.5);
    }
    this.gGeo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.gMat = new THREE.PointsMaterial({ map: glowTexture(), color: this.v === 1 ? '#ffd34d' : '#ffb0c8', size: 0.06, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
    this.glitter = new THREE.Points(this.gGeo, this.gMat);
    this.group.add(this.glitter);
    ctx.scene.add(this.group);
  }

  /** Slow sensual sway layered on the cut-in pose (applied after poseHero each frame). */
  private sway(t: number): void {
    const J = this.ctx.hero.joints;
    const s = Math.sin(t * 2.6);
    J.hips.rotation.z += s * 0.07;
    J.hips.rotation.y += Math.sin(t * 1.3) * 0.05;
    J.chest.rotation.z -= s * 0.05;
    J.head.rotation.z += Math.sin(t * 2.6 + 0.6) * 0.04;
  }

  /** A lipstick kiss stamped on the screen, with a "chu♡". */
  private kiss(x: number, y: number, size = 1): void {
    if (this.kissed) return;
    this.kissed = true;
    const ctx = this.ctx;
    sfx.kiss();
    const rot = rand(-24, 24);
    const s = svgEl('svg', { width: 220, height: 160, viewBox: '-60 -45 120 90' });
    s.style.cssText = `position:absolute;left:${x - 110 * size}px;top:${y - 80 * size}px;width:${220 * size}px;height:${160 * size}px;pointer-events:none;overflow:visible;transform:rotate(${rot.toFixed(1)}deg);opacity:.95;filter:drop-shadow(0 0 6px #ffd1dc) drop-shadow(2px 3px 0 rgba(0,0,0,.55));--r:${rot.toFixed(1)}deg`;
    const upper = 'M-48 2 C-38 -8 -24 -22 -11 -19 C-5 -17 -2 -12 0 -10 C2 -12 5 -17 11 -19 C24 -22 38 -8 48 2 C30 5 14 1 0 5 C-14 1 -30 5 -48 2 Z';
    const lower = 'M-48 5 C-30 9 -14 5 0 9 C14 5 30 9 48 5 C38 25 18 33 0 33 C-18 33 -38 25 -48 5 Z';
    for (const d of [upper, lower]) s.appendChild(svgEl('path', { d, fill: '#c4002a', stroke: '#7a0014', 'stroke-width': 1.2 }));
    // lip creases + gloss
    let crease = '';
    for (let i = -4; i <= 4; i++) crease += `M${i * 9} ${i === 0 ? 12 : 10} L${i * 9 + rand(-2, 2)} ${rand(22, 30).toFixed(1)} `;
    s.appendChild(svgEl('path', { d: crease, stroke: '#8a0018', 'stroke-width': 0.9, fill: 'none', opacity: 0.7 }));
    s.appendChild(svgEl('ellipse', { cx: -12, cy: 18, rx: 10, ry: 3.5, fill: '#ffffff', opacity: 0.35 }));
    s.appendChild(svgEl('ellipse', { cx: 14, cy: -10, rx: 6, ry: 2, fill: '#ffffff', opacity: 0.3 }));
    s.style.animation = 'heroes-slam .22s ease-out both';
    ctx.overlay.appendChild(s);
    ctx.sfx('チュッ♡', x + 40 * size, y - 110 * size, 48, 10, '#ff4d8d');
  }

  /** Kiss mark beside her, on the screen-centre side (hero-space point, projected). */
  private kissNear(y: number, size = 1): void {
    const ctx = this.ctx;
    const x = ctx.side === 0 ? 0.5 : -ctx.side * 0.42;
    const p = ctx.project(tmpV2.set(x, y, 0.5));
    this.kiss(p.x, p.y, size * 0.8);
  }

  private tipPos(out: THREE.Vector3): THREE.Vector3 {
    return this.ctx.hero.tip.getWorldPosition(out);
  }

  /** Orient tmpObj to face the camera, then roll by `roll` and turn by `yaw`. */
  private faceCamera(roll: number, yaw = 0, pitch = 0): void {
    tmpObj.quaternion.copy(this.ctx.camera.quaternion);
    if (yaw) tmpObj.rotateY(yaw);
    if (pitch) tmpObj.rotateX(pitch);
    tmpObj.rotateZ(roll);
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    if (!this.announced && t > 0.04) {
      this.announced = true;
      const p = ctx.project(tmpV.set(0, 1.5, 0));
      const x = p.x + (ctx.side || 1) * 110 - 90;
      if (this.v === 0) ctx.sfx('シュパパッ', x, p.y - 60, 56, -8, '#ffd34d');
      else if (this.v === 2) {
        sfx.cardStorm();
        ctx.sfx('バラララ', x, p.y - 80, 56, -6, '#ffd34d');
      } else if (this.v === 3) {
        sfx.cardStorm();
        ctx.sfx('シャララ', x, p.y - 80, 52, -6, '#fff1b0');
      }
    }
    camBasis(ctx.camera, this.right, this.up);
    this.gMat.size = 0.05 + Math.abs(Math.sin(t * 14)) * 0.04;
    this.glitter.rotation.y = t * (this.v === 2 ? 1.4 : 0.3);
    this.petals.update(t);
    this.sway(t);
    if (this.v === 0) this.updateThrow(t);
    else if (this.v === 1) this.updateFlush(t);
    else if (this.v === 2) this.updateCyclone(t, dt);
    else this.updateSpring(t);
    this.deck.commit();
    this.chips?.update(t, dt);
  }

  /** v0: cards flicked from her fingers spin like shuriken and bury themselves in the screen. */
  private updateThrow(t: number): void {
    const ctx = this.ctx;
    const FLY = 0.17;
    const out = clamp01((t - ctx.dur * 0.9) / (ctx.dur * 0.1));
    this.cards.forEach((c, i) => {
      const age = t - c.t0;
      if (age < 0) {
        this.deck.hide(i);
        return;
      }
      if (!c.launched) {
        c.launched = true;
        this.tipPos(c.from);
        sfx.cardThrow();
        ctx.hero.joints.shoulderR.rotation.x -= 0.18;
      }
      const to = cameraPoint(ctx.camera, 0.95, c.sx, c.sy, this.pA);
      const k = clamp01(age / FLY);
      if (k < 1) {
        tmpObj.position.lerpVectors(c.from, to, k * k * (3 - 2 * k));
        tmpObj.position.addScaledVector(this.up, Math.sin(Math.PI * k) * 0.12);
        this.faceCamera(c.tilt + age * c.spin, c.yaw * k, (1 - k) * 1.1);
        tmpObj.scale.setScalar(0.12 + 0.13 * k);
      } else {
        if (!c.stuck) {
          c.stuck = true;
          this.stuckCount++;
          sfx.cardStab();
          this.slit(to, c.tilt);
          if (this.stuckCount % 3 === 1) {
            const p = ctx.project(to);
            ctx.sfx('ザクッ', p.x - 30, p.y - 70, 42, rand(-12, 12), '#ffffff');
            ctx.shake(1);
            this.burstChips(t, to, 5);
          }
        }
        // embedded: a short decaying wobble, pushed a hair "into" the glass
        const wob = Math.exp(-(age - FLY) * 9) * Math.sin((age - FLY) * 60) * 0.12;
        tmpObj.position.copy(to);
        this.faceCamera(c.tilt, c.yaw + wob, 0.35);
        tmpObj.scale.setScalar(0.25 * (1 - out));
      }
      this.deck.set(i);
    });
    if (!this.finale && this.cards.every((c) => c.stuck)) {
      this.finale = true;
      if (ctx.kind === 'win' && ctx.tier >= 3) {
        ctx.flash('#ffd1dc', 90);
        ctx.shake(2);
      }
      this.kissNear(1.25);
    }
  }

  /** v1: the five hearts of a royal flush dealt face-down in a row, flipped one by one. */
  private updateFlush(t: number): void {
    const ctx = this.ctx;
    const scale = 0.42;
    const gap = CARD_W * scale * 1.1;
    // a row floating in front of her hips, pushed back far enough that all five fit the frame (portrait!)
    const cam = ctx.camera;
    const fit = (gap * 5) / (0.84 * 2 * Math.tan(((cam.fov / 2) * Math.PI) / 180) * (cam.aspect || 1));
    const center = this.pB.set(0, 1.0, 0.2);
    const far = center.distanceTo(cam.position);
    center.lerp(cam.position, 1 - Math.min(far - 0.1, Math.max(1.6, fit)) / far);
    // nudge toward the middle of the screen so the ace never clips the edge
    center.addScaledVector(this.right, -ctx.side * CARD_W * 0.42 * 1.3);
    const out = clamp01((t - ctx.dur * 0.9) / (ctx.dur * 0.1));
    let flipped = 0;
    this.cards.forEach((c, k) => {
      const age = t - c.t0;
      if (age < 0) {
        this.deck.hide(k);
        this.glows[k].material.opacity = 0;
        return;
      }
      if (!c.launched) {
        c.launched = true;
        this.tipPos(c.from);
        sfx.cardThrow();
      }
      const d = k - 2;
      const slot = this.pC
        .copy(center)
        .addScaledVector(this.right, d * gap)
        .addScaledVector(this.up, -d * d * 0.012);
      const kf = clamp01(age / 0.3);
      const e = easeOutCubic(kf);
      tmpObj.position.lerpVectors(c.from, slot, e);
      tmpObj.position.addScaledVector(this.up, Math.sin(Math.PI * kf) * 0.25);
      // face-down until its flip, then a quick turn with a pop
      const fk = clamp01((t - c.h) / 0.18);
      if (fk > 0 && !c.stuck) {
        c.stuck = true;
        sfx.cardFlip(k);
        const p = ctx.project(slot);
        if (k === 4) ctx.sfx('キラッ', p.x + 10, p.y - 90, 44, 8, '#fff1b0');
      }
      if (fk >= 1) flipped++;
      const roll = -d * 0.07 + (1 - e) * c.spin * 0.3;
      this.faceCamera(roll, Math.PI * (1 - fk) + (1 - e) * 2.4, 0);
      const pop = 1 + Math.sin(Math.PI * fk) * 0.25 + (this.finale ? Math.sin(t * 9 + k) * 0.03 : 0);
      tmpObj.scale.setScalar(Math.max(0.0001, scale * (0.35 + 0.65 * e) * pop * (1 - out)));
      this.deck.set(k);
      const g = this.glows[k];
      // just behind the card
      g.position.copy(slot).lerp(ctx.camera.position, -0.02);
      g.scale.setScalar(0.55 * scale + (this.finale ? 0.12 * Math.sin(t * 8 + k) : 0));
      g.material.opacity = (fk > 0 ? 0.25 + 0.5 * (this.finale ? 1 : Math.sin(Math.PI * fk)) : 0) * (1 - out);
    });
    if (!this.finale && flipped === 5) {
      this.finale = true;
      sfx.royalFlush();
      ctx.flash('#ffd34d', 110);
      ctx.shake(ctx.kind === 'win' && ctx.tier >= 3 ? 2 : 1);
      const p = ctx.project(center);
      ctx.sfx('ROYAL FLUSH', p.x - 170, p.y - 150, 54, -6, '#ffd34d');
      this.burstChips(t, tmpV.set(0, 1.2, -0.3), this.chips?.bodies.length ?? 0);
      // she seals the ace of hearts with a kiss
      const ace = ctx.project(this.pC.copy(center).addScaledVector(this.right, 2 * CARD_W * 0.42 * 1.1));
      window.setTimeout(() => this.kiss(ace.x, ace.y + 10, 0.55), 260);
    }
  }

  /** v2: a tornado of cards whirls round her, rising, then bursts at the camera. */
  private updateCyclone(t: number, dt: number): void {
    const ctx = this.ctx;
    const burstAt = ctx.dur * 0.66;
    if (!this.finale && t >= burstAt) {
      this.finale = true;
      sfx.cardBurst();
      ctx.shake(2);
      ctx.flash('#fff1b0', 80);
      const p = ctx.project(tmpV.set(0, 1.3, 0));
      ctx.sfx('バッ', p.x - 40, p.y - 40, 76, -10, '#ffffff');
      this.kissNear(1.6, 1.1);
    }
    const w = 3.2 + (ctx.kind === 'win' ? ctx.tier * 0.4 : 1);
    this.cards.forEach((c, i) => {
      const age = t - c.t0;
      if (age < 0) {
        this.deck.hide(i);
        return;
      }
      if (!c.launched) {
        c.launched = true;
        this.tipPos(c.from);
      }
      const ang = c.a + t * w;
      const rise = c.h + Math.min(0.5, t * 0.25) + Math.sin(t * 3 + c.ph) * 0.05;
      const r = c.r;
      const orbit = this.pA.set(Math.cos(ang) * r, rise, Math.sin(ang) * r * 0.85 + 0.1);
      if (t < burstAt) {
        const k = easeOutCubic(clamp01(age / 0.28));
        tmpObj.position.lerpVectors(c.from, orbit, k);
        tmpObj.rotation.set(0.3 * Math.sin(t * 4 + c.ph), -ang + Math.PI / 2, c.spin * 0.1 + Math.sin(t * 5 + c.ph) * 0.3);
        tmpObj.scale.setScalar(0.32 * k);
        c.p.copy(tmpObj.position);
        // tangential velocity carried into the burst, plus a kick outward and toward the camera
        c.v.set(-Math.sin(ang) * r * w, 0.4, Math.cos(ang) * r * w * 0.85);
      } else {
        if (t - dt < burstAt) {
          const outward = this.pB.set(c.p.x, 0, c.p.z - 0.1).normalize();
          c.v.addScaledVector(outward, rand(2.5, 4)).add(this.pC.set(0, rand(-0.5, 1.2), rand(2.5, 4.5)));
        }
        c.p.addScaledVector(c.v, dt);
        tmpObj.position.copy(c.p);
        tmpObj.rotation.set(t * c.spin * 3 + c.ph, -ang + Math.PI / 2 + t * 4, t * 6 + c.ph);
        tmpObj.scale.setScalar(0.32 * (1 - clamp01((t - burstAt) / (ctx.dur - burstAt + 0.0001))));
      }
      this.deck.set(i);
    });
  }

  /** v3: a card spring arcs from hand to hand over her head, then cards rain down. */
  private updateSpring(t: number): void {
    const ctx = this.ctx;
    const handL = ctx.hero.joints.handL.getWorldPosition(this.pB);
    const tip = this.tipPos(this.pC);
    const ctrl = this.pA.set((tip.x + handL.x) / 2, Math.max(tip.y, handL.y) + 0.55, 0.35);
    const FLY = 0.42;
    this.cards.forEach((c, i) => {
      const age = t - c.t0;
      if (age < 0) {
        this.deck.hide(i);
        return;
      }
      if (i < this.nSpring) {
        const k = age / FLY;
        if (k >= 1) {
          this.deck.hide(i);
          return;
        }
        const a = (1 - k) * (1 - k);
        const b2 = 2 * (1 - k) * k;
        const cc = k * k;
        tmpObj.position.set(tip.x * a + ctrl.x * b2 + handL.x * cc, tip.y * a + ctrl.y * b2 + handL.y * cc, tip.z * a + ctrl.z * b2 + handL.z * cc);
        // the cards fan along the arc, tangent to it
        const tx = 2 * (1 - k) * (ctrl.x - tip.x) + 2 * k * (handL.x - ctrl.x);
        const ty = 2 * (1 - k) * (ctrl.y - tip.y) + 2 * k * (handL.y - ctrl.y);
        tmpObj.rotation.set(0.25, 0.2, Math.atan2(ty, tx) - Math.PI / 2);
        tmpObj.scale.setScalar(0.24);
      } else {
        if (!c.launched) {
          c.launched = true;
          if (!this.finale) {
            this.finale = true;
            sfx.cardBurst();
            ctx.shake(1);
            const p = ctx.project(tmpV.set(0, 2.2, 0));
            ctx.sfx('ドサァッ', p.x - 80, p.y - 20, 56, -8, '#ffd34d');
            this.kissNear(1.1);
            this.burstChips(t, tmpV.set(0, 2.4, 0.4), this.chips?.bodies.length ?? 0);
          }
        }
        // falls in screen space from above the frame, fluttering
        const sy = 1.25 - age * c.a;
        if (sy < -1.3) {
          this.deck.hide(i);
          return;
        }
        cameraPoint(ctx.camera, 1.4 + (i % 3) * 0.5, c.sx + Math.sin(age * 4 + c.ph) * 0.08, sy, tmpObj.position);
        this.faceCamera(c.tilt + age * c.spin, Math.sin(age * 5 + c.ph) * 0.9, Math.cos(age * 4 + c.ph) * 0.6);
        tmpObj.scale.setScalar(0.3);
      }
      this.deck.set(i);
    });
  }

  private burstChips(t: number, at: THREE.Vector3, n: number): void {
    const chips = this.chips;
    if (!chips || n <= 0) return;
    const start = (this.stuckCount * 5) % chips.bodies.length;
    for (let k = 0; k < Math.min(n, chips.bodies.length); k++) {
      const i = (start + k) % chips.bodies.length;
      const v = new THREE.Vector3(rand(-1.4, 1.4), rand(0.4, 2.2), rand(-1.6, -0.2)).multiplyScalar(rand(1.2, 2.4));
      chips.launch(i, t, at.clone(), v, 0.9, 1.2);
    }
  }

  /** A thin dark slit with splinter cracks where a card bit into the "glass". */
  private slit(world: THREE.Vector3, roll: number): void {
    const p = this.ctx.project(world);
    const deg = (-roll * 180) / Math.PI + 90;
    const s = svgEl('svg', { width: 200, height: 200, viewBox: '-100 -100 200 200' });
    s.style.cssText = `position:absolute;left:${p.x - 100}px;top:${p.y - 100}px;pointer-events:none;overflow:visible;transform:rotate(${deg.toFixed(1)}deg)`;
    let d = '';
    for (let i = 0; i < 6; i++) {
      const sgn = i % 2 ? 1 : -1;
      const x = rand(-34, 34);
      d += `M${x.toFixed(1)} ${(sgn * 3).toFixed(1)} L${(x + rand(-14, 14)).toFixed(1)} ${(sgn * rand(16, 34)).toFixed(1)} `;
    }
    s.appendChild(svgEl('path', { d, stroke: '#140306', 'stroke-width': 3.2, fill: 'none' }));
    s.appendChild(svgEl('path', { d, stroke: '#fff3d0', 'stroke-width': 1.2, fill: 'none' }));
    s.appendChild(svgEl('rect', { x: -44, y: -3.5, width: 88, height: 7, rx: 3, fill: '#140306' }));
    s.style.animation = 'heroes-pop 0.12s ease-out';
    this.ctx.overlay.appendChild(s);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.deck.dispose();
    this.chips?.dispose();
    this.petals.dispose();
    for (const g of this.glows) g.material.dispose();
    this.gGeo.dispose();
    this.gMat.dispose();
  }
}

/* ════════════════════════ 5 白石 — NIGHT SAKURA ════════════════════════ */

const SAKURA_THEMES = [
  { petals: ['#ffb7cf', '#ff4d7d', '#ffe5ee', '#8fb4ff'], shard: '#9ec4ff', ringA: '#ff4d7d', ringB: '#70a8ff', flash: '#ff9ec0', sfx: '満開!!', sfxCol: '#ffb7cf' },
  { petals: ['#ffd0e4', '#ff2a68', '#ffffff', '#6d9cff'], shard: '#ffd6e8', ringA: '#ff2a68', ringB: '#a2c2ff', flash: '#ffd6e8', sfx: 'ヒラッ', sfxCol: '#ff709e' },
  { petals: ['#e8f2ff', '#9ec4ff', '#ffb7cf', '#ffffff'], shard: '#c8e4ff', ringA: '#8fb4ff', ringB: '#ff6e99', flash: '#c8e4ff', sfx: '終電!!', sfxCol: '#a6c8ff' },
  { petals: ['#ff7ca8', '#ff3070', '#ffdfeb', '#7aa4ff'], shard: '#ffb7cf', ringA: '#ff5c8a', ringB: '#ffe29a', flash: '#ffb7cf', sfx: 'ドキッ', sfxCol: '#ffe2ee' },
];

class NightSakura implements Ability {
  private group = new THREE.Group();
  private petals: PetalWind;
  private chips: ChipSwarm;
  private bills: BillSwarm;
  private shardGeo = new THREE.PlaneGeometry(0.11, 0.2);
  private shardMat: THREE.MeshBasicMaterial;
  private shards: THREE.InstancedMesh;
  private shardItems: Array<{ a: number; r: number; y: number; spd: number; ph: number; s: number; p: THREE.Vector3; v: THREE.Vector3 }> = [];
  private ringGeo = new THREE.TorusGeometry(0.95, 0.045, 10, 44);
  private rings: Array<{ m: THREE.Mesh; mat: THREE.MeshBasicMaterial; t0: number }> = [];
  private v: number;
  private theme: (typeof SAKURA_THEMES)[number];
  private burstDone = false;
  private pTmp = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % SAKURA_THEMES.length;
    this.theme = SAKURA_THEMES[this.v];
    ctx.scene.add(this.group);

    this.petals = new PetalWind(this.group, count(ctx, [36, 26, 40, 56, 72]), this.theme.petals, ctx.side === 0 ? 1 : -ctx.side);
    this.chips = new ChipSwarm(this.group, count(ctx, [26, 16, 26, 36, 48]), -3.2);
    this.bills = new BillSwarm(this.group, count(ctx, [16, 10, 16, 22, 30]));

    const nShards = count(ctx, [22, 16, 24, 32, 42]);
    this.shardMat = new THREE.MeshBasicMaterial({
      color: new THREE.Color(this.theme.shard),
      transparent: true,
      opacity: 0.9,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    });
    this.shards = new THREE.InstancedMesh(this.shardGeo, this.shardMat, nShards);
    this.shards.frustumCulled = false;
    this.shards.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < nShards; i++) {
      this.shardItems.push({
        a: (i / nShards) * Math.PI * 2 + rand(-0.2, 0.2),
        r: rand(0.55, 1.65),
        y: rand(0.35, 2.25),
        spd: rand(2.2, 4.2) * (this.v % 2 === 0 ? 1 : -1),
        ph: rand(0, Math.PI * 2),
        s: rand(0.65, 1.35),
        p: new THREE.Vector3(),
        v: new THREE.Vector3(),
      });
      hide(this.shards, i);
    }
    this.group.add(this.shards);

    for (let k = 0; k < 3; k++) {
      const mat = new THREE.MeshBasicMaterial({
        color: new THREE.Color(k % 2 === 0 ? this.theme.ringA : this.theme.ringB),
        transparent: true,
        opacity: 0,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
        side: THREE.DoubleSide,
      });
      const m = new THREE.Mesh(this.ringGeo, mat);
      m.position.set(0, 1.0 + k * 0.26, 0.2);
      m.rotation.set(1.18 + (k - 1) * 0.25, (k - 1) * 0.3, k * 0.6);
      this.group.add(m);
      this.rings.push({ m, mat, t0: 0.08 + k * 0.16 });
    }
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    const out = clamp01((t - (ctx.dur - 0.22)) / 0.22);
    const burstAt = Math.min(0.42, ctx.dur * 0.32);

    this.petals.update(t);

    if (!this.burstDone && t >= burstAt) {
      this.burstDone = true;
      ctx.flash(this.theme.flash, 95);
      ctx.shake(ctx.kind === 'win' && ctx.tier >= 3 ? 2 : 1);
      const p = ctx.project(this.pTmp.set(0, 1.45, 0));
      ctx.sfx(this.theme.sfx, p.x + (ctx.side <= 0 ? 45 : -210), p.y - 70, 56, -8, this.theme.sfxCol);
      this.spawnSakuraBloom(p.x, p.y);
      this.chips.bodies.forEach((_, i) => {
        const a = rand(0, Math.PI * 2);
        this.chips.launch(i, t + rand(0, 0.14), new THREE.Vector3(rand(-0.5, 0.5), rand(0.9, 1.6), 0.1), new THREE.Vector3(Math.cos(a) * rand(1.2, 2.8), rand(1.1, 3.1), rand(-0.6, 1.4)), 1.3, rand(0.85, 1.2));
      });
      this.bills.bodies.forEach((_, i) => {
        this.bills.launch(i, t + rand(0, 0.18), new THREE.Vector3(rand(-0.7, 0.7), rand(1.1, 2.0), 0.15), new THREE.Vector3(rand(-2.1, 2.1), rand(0.5, 2.0), rand(-0.4, 1.1)), 1.6);
      });
    }

    this.rings.forEach((r) => {
      const age = t - r.t0;
      if (age < 0 || age > 0.75) {
        r.m.visible = false;
        return;
      }
      r.m.visible = true;
      const k = age / 0.75;
      r.m.scale.setScalar(0.3 + easeOutCubic(k) * 1.45);
      r.m.rotation.z += dt * 3.8;
      r.mat.opacity = Math.sin(k * Math.PI) * 0.85 * (1 - out);
    });

    this.shardItems.forEach((s, i) => {
      const ang = s.a + t * s.spd;
      const rad = s.r * (0.35 + 0.65 * easeOutCubic(clamp01(t / 0.35))) * (t >= burstAt ? 1 + (t - burstAt) * 0.9 : 1);
      tmpObj.position.set(Math.cos(ang) * rad, s.y + Math.sin(t * 2.5 + s.ph) * 0.22 + t * 0.25, Math.sin(ang) * rad * 0.65 + 0.1);
      tmpObj.rotation.set(t * 3.5 + s.ph, -ang, Math.sin(t * 6 + s.ph) * 0.7);
      tmpObj.scale.setScalar(Math.max(0.0001, s.s * clamp01(t / 0.18) * (1 - out)));
      tmpObj.updateMatrix();
      this.shards.setMatrixAt(i, tmpObj.matrix);
    });
    this.shards.instanceMatrix.needsUpdate = true;

    this.chips.update(t, dt);
    this.bills.update(t, dt);
  }

  private spawnSakuraBloom(x: number, y: number): void {
    const s = svgEl('svg', { width: 220, height: 220, viewBox: '-110 -110 220 220' });
    s.style.cssText = `position:absolute;left:${x - 110}px;top:${y - 110}px;pointer-events:none;overflow:visible;animation:heroes-pop 0.24s ease-out`;
    for (let i = 0; i < 5; i++) {
      const deg = i * 72 - 18;
      const g = svgEl('g', { transform: `rotate(${deg})` });
      g.appendChild(
        svgEl('path', {
          d: 'M0 -14 C24 -30 34 -74 8 -92 L0 -80 L-8 -92 C-34 -74 -24 -30 0 -14 Z',
          fill: this.theme.ringA,
          'fill-opacity': '0.32',
          stroke: '#fff2f7',
          'stroke-width': '2.4',
        }),
      );
      s.appendChild(g);
    }
    this.ctx.overlay.appendChild(s);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.petals.dispose();
    this.chips.dispose();
    this.bills.dispose();
    this.shards.dispose();
    this.shardGeo.dispose();
    this.shardMat.dispose();
    for (const r of this.rings) r.mat.dispose();
    this.ringGeo.dispose();
  }
}

/* ════════════════════════ 6 浅田美 — FINAL INTERVIEW ════════════════════════ */

const INTERVIEW_THEMES = [
  { slashA: '#e61e6e', slashB: '#ff9e3d', spark: '#ff9e3d', flash: '#ff6ba8', stamp: '不合格!!', stampCol: '#ff3b8d', sfx: 'バツッ!!' },
  { slashA: '#ff3b8d', slashB: '#ffe29a', spark: '#ff5b2e', flash: '#ffd39a', stamp: '全員淘汰', stampCol: '#ff9e3d', sfx: 'ドォン!!' },
  { slashA: '#c8102e', slashB: '#ff4d94', spark: '#ffcf3a', flash: '#ff5278', stamp: '即・却下', stampCol: '#ff2a55', sfx: 'ズバッ!!' },
  { slashA: '#ff2a7a', slashB: '#ffa84c', spark: '#ffd34d', flash: '#ff8ec0', stamp: '終面支配', stampCol: '#ffe29a', sfx: 'バシッ!!' },
];

class FinalInterview implements Ability {
  private group = new THREE.Group();
  private chips: ChipSwarm;
  private bills: BillSwarm;
  private pageGeo = new THREE.PlaneGeometry(0.2, 0.28, 3, 2);
  private pageMat: THREE.MeshBasicMaterial;
  private pages: THREE.InstancedMesh;
  private pageItems: Array<{ p: THREE.Vector3; v: THREE.Vector3; ph: number; s: number }> = [];
  private sparkGeo = new THREE.PlaneGeometry(0.14, 0.14);
  private sparkMat: THREE.MeshBasicMaterial;
  private sparks: THREE.InstancedMesh;
  private sparkItems: Array<{ a: number; r: number; y: number; spd: number; ph: number; s: number }> = [];
  private slashGeo = new THREE.TorusGeometry(1.05, 0.06, 10, 44);
  private slashes: Array<{ m: THREE.Mesh; mat: THREE.MeshBasicMaterial; t0: number; fired: boolean }> = [];
  private v: number;
  private theme: (typeof INTERVIEW_THEMES)[number];
  private stamped = false;
  private pTmp = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % INTERVIEW_THEMES.length;
    this.theme = INTERVIEW_THEMES[this.v];
    ctx.scene.add(this.group);

    // gently curl the flying resume sheets so they catch silhouette depth
    const pos = this.pageGeo.attributes.position as THREE.BufferAttribute;
    for (let i = 0; i < pos.count; i++) {
      pos.setZ(i, Math.sin((pos.getY(i) / 0.28) * Math.PI) * 0.025);
    }
    this.pageMat = new THREE.MeshBasicMaterial({ color: '#fff4f8', side: THREE.DoubleSide, transparent: true, opacity: 0.94 });
    const nPages = count(ctx, [24, 16, 24, 34, 44]);
    this.pages = new THREE.InstancedMesh(this.pageGeo, this.pageMat, nPages);
    this.pages.frustumCulled = false;
    this.pages.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    const dir = ctx.side === 0 ? 1 : -ctx.side;
    for (let i = 0; i < nPages; i++) {
      this.pages.setColorAt(i, new THREE.Color(i % 4 === 0 ? '#ffd8e8' : '#fff8fa'));
      this.pageItems.push({
        p: new THREE.Vector3(rand(-2.8, 1.0) * dir, rand(0.15, 2.65), rand(-0.6, 1.4)),
        v: new THREE.Vector3(rand(1.8, 3.6) * dir, rand(-0.35, 0.45), rand(-0.2, 0.3)),
        ph: rand(0, Math.PI * 2),
        s: rand(0.75, 1.35),
      });
    }
    this.group.add(this.pages);

    const nSparks = count(ctx, [24, 16, 24, 34, 46]);
    this.sparkMat = glowPlaneMat(this.theme.spark, 0.95);
    this.sparks = new THREE.InstancedMesh(this.sparkGeo, this.sparkMat, nSparks);
    this.sparks.frustumCulled = false;
    this.sparks.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < nSparks; i++) {
      this.sparkItems.push({
        a: rand(0, Math.PI * 2),
        r: rand(0.6, 1.85),
        y: rand(0.35, 2.2),
        spd: rand(2.8, 5.2),
        ph: rand(0, Math.PI * 2),
        s: rand(0.7, 1.45),
      });
    }
    this.group.add(this.sparks);

    for (let k = 0; k < 3; k++) {
      const mat = new THREE.MeshBasicMaterial({
        color: new THREE.Color(k % 2 === 0 ? this.theme.slashA : this.theme.slashB),
        transparent: true,
        opacity: 0,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
        side: THREE.DoubleSide,
      });
      const m = new THREE.Mesh(this.slashGeo, mat);
      m.position.set(0, 1.25 + (k - 1) * 0.16, 0.42);
      m.rotation.set(rand(-0.4, 0.4), rand(-0.4, 0.4), k % 2 === 0 ? Math.PI / 4 : -Math.PI / 4);
      this.group.add(m);
      this.slashes.push({ m, mat, t0: 0.1 + k * 0.14, fired: false });
    }

    this.chips = new ChipSwarm(this.group, count(ctx, [30, 18, 28, 40, 52]), -3.4);
    this.bills = new BillSwarm(this.group, count(ctx, [18, 12, 18, 24, 32]));
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    const out = clamp01((t - (ctx.dur - 0.22)) / 0.22);

    this.slashes.forEach((sl, idx) => {
      const age = t - sl.t0;
      if (age < 0 || age > 0.56) {
        sl.m.visible = false;
        return;
      }
      if (!sl.fired) {
        sl.fired = true;
        ctx.shake(1);
        if (idx === 1) ctx.flash(this.theme.flash, 85);
      }
      sl.m.visible = true;
      const k = age / 0.56;
      sl.m.scale.setScalar(0.26 + easeOutCubic(k) * 1.45);
      sl.m.rotation.z += dt * 5.2;
      sl.mat.opacity = (1 - k) * 0.95 * (1 - out);
    });

    const stampAt = Math.min(0.46, ctx.dur * 0.36);
    if (!this.stamped && t >= stampAt) {
      this.stamped = true;
      ctx.shake(ctx.kind === 'win' && ctx.tier >= 3 ? 2 : 1);
      ctx.flash(this.theme.flash, 100);
      const p = ctx.project(this.pTmp.set(0, 1.38, 0));
      this.spawnRedMark(p.x, p.y);
      ctx.sfx(this.theme.sfx, p.x + (ctx.side <= 0 ? 50 : -220), p.y - 80, 58, -10, this.theme.stampCol);
      this.chips.bodies.forEach((_, i) => {
        const a = rand(0, Math.PI * 2);
        this.chips.launch(i, t + rand(0, 0.14), new THREE.Vector3(rand(-0.55, 0.55), rand(0.95, 1.7), 0.12), new THREE.Vector3(Math.cos(a) * rand(1.4, 3.0), rand(1.2, 3.2), rand(-0.6, 1.4)), 1.3, rand(0.85, 1.25));
      });
      this.bills.bodies.forEach((_, i) => {
        this.bills.launch(i, t + rand(0, 0.18), new THREE.Vector3(rand(-0.75, 0.75), rand(1.15, 2.05), 0.15), new THREE.Vector3(rand(-2.3, 2.3), rand(0.5, 2.2), rand(-0.4, 1.2)), 1.6);
      });
    }

    this.pageItems.forEach((pg, i) => {
      pg.p.addScaledVector(pg.v, dt);
      if (pg.p.x > 3.0) pg.p.x = -2.6;
      if (pg.p.x < -3.0) pg.p.x = 2.6;
      tmpObj.position.set(pg.p.x, pg.p.y + Math.sin(t * 3.2 + pg.ph) * 0.12, pg.p.z);
      tmpObj.rotation.set(t * 3.4 + pg.ph, t * 2.6 + pg.ph, Math.sin(t * 4.5 + pg.ph));
      tmpObj.scale.setScalar(Math.max(0.0001, pg.s * clamp01(t / 0.18) * (1 - out)));
      tmpObj.updateMatrix();
      this.pages.setMatrixAt(i, tmpObj.matrix);
    });
    this.pages.instanceMatrix.needsUpdate = true;

    this.sparkItems.forEach((sp, i) => {
      const ang = sp.a + t * sp.spd;
      const rad = sp.r * (0.4 + 0.6 * clamp01(t / 0.3));
      tmpObj.position.set(Math.cos(ang) * rad, sp.y + Math.sin(ang * 2) * 0.24, Math.sin(ang) * rad * 0.65);
      tmpObj.rotation.set(0, 0, t * 5 + sp.ph);
      tmpObj.scale.setScalar(Math.max(0.0001, sp.s * clamp01(t / 0.2) * (1 - out)));
      tmpObj.updateMatrix();
      this.sparks.setMatrixAt(i, tmpObj.matrix);
    });
    this.sparks.instanceMatrix.needsUpdate = true;

    this.chips.update(t, dt);
    this.bills.update(t, dt);
  }

  private spawnRedMark(x: number, y: number): void {
    const s = svgEl('svg', { width: 260, height: 260, viewBox: '-130 -130 260 260' });
    s.style.cssText = `position:absolute;left:${x - 130}px;top:${y - 130}px;pointer-events:none;overflow:visible;animation:heroes-pop 0.18s ease-out`;
    // bold crimson scoring slash cross (X) + circular stamp ring
    s.appendChild(svgEl('circle', { cx: 0, cy: 0, r: 86, fill: 'none', stroke: this.theme.slashA, 'stroke-width': 7, 'stroke-dasharray': '18 10', opacity: '0.78' }));
    s.appendChild(svgEl('path', { d: 'M-64 -64 L64 64 M64 -64 L-64 64', stroke: '#140208', 'stroke-width': 20, 'stroke-linecap': 'round', opacity: '0.65' }));
    s.appendChild(svgEl('path', { d: 'M-64 -64 L64 64 M64 -64 L-64 64', stroke: this.theme.slashA, 'stroke-width': 11, 'stroke-linecap': 'round' }));
    s.appendChild(svgEl('path', { d: 'M-64 -64 L64 64 M64 -64 L-64 64', stroke: '#fff2f7', 'stroke-width': 3, 'stroke-linecap': 'round', opacity: '0.85' }));
    this.ctx.overlay.appendChild(s);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.chips.dispose();
    this.bills.dispose();
    this.pages.dispose();
    this.pageGeo.dispose();
    this.pageMat.dispose();
    this.sparks.dispose();
    this.sparkGeo.dispose();
    this.sparkMat.dispose();
    for (const sl of this.slashes) sl.mat.dispose();
    this.slashGeo.dispose();
  }
}

/* ════════════════════════ 7 银成文 — COLD RAIN ════════════════════════ */

const RAIN_THEMES = [
  { rain: '#9bd4ea', ringA: '#5fa8c4', ringB: '#dce7f2', flash: '#b9e3f5', stamp: '계산 완료', stampCol: '#9bd4ea', sfx: 'シーン…' },
  { rain: '#b8d8e8', ringA: '#7fc2dc', ringB: '#eef5fa', flash: '#d8eef8', stamp: '오차 제로', stampCol: '#dce7f2', sfx: 'ポツン…' },
  { rain: '#7ebad2', ringA: '#4e91ad', ringB: '#c8d0dc', flash: '#9fd4e8', stamp: '정산 끝', stampCol: '#7fc2dc', sfx: 'スッ…' },
  { rain: '#cbe6f2', ringA: '#6ab4cf', ringB: '#ffffff', flash: '#e4f3fa', stamp: '雨停散场', stampCol: '#dce7f2', sfx: '静寂…' },
];

class ColdRain implements Ability {
  private group = new THREE.Group();
  private chips: ChipSwarm;
  private bills: BillSwarm;
  private rainGeo = new THREE.PlaneGeometry(0.018, 0.56);
  private rainMat: THREE.MeshBasicMaterial;
  private drops: THREE.InstancedMesh;
  private rainItems: Array<{ p: THREE.Vector3; spd: number; s: number }> = [];
  private ringGeo = new THREE.RingGeometry(0.72, 0.78, 48);
  private rings: Array<{ m: THREE.Mesh; mat: THREE.MeshBasicMaterial; t0: number; fired: boolean }> = [];
  private v: number;
  private theme: (typeof RAIN_THEMES)[number];
  private settled = false;
  private pTmp = new THREE.Vector3();

  constructor(private ctx: AbilityCtx) {
    this.v = ctx.variant % RAIN_THEMES.length;
    this.theme = RAIN_THEMES[this.v];
    ctx.scene.add(this.group);

    this.rainMat = new THREE.MeshBasicMaterial({
      color: new THREE.Color(this.theme.rain),
      transparent: true,
      opacity: 0.76,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    });
    const nRain = count(ctx, [46, 32, 48, 64, 80]);
    this.drops = new THREE.InstancedMesh(this.rainGeo, this.rainMat, nRain);
    this.drops.frustumCulled = false;
    this.drops.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    for (let i = 0; i < nRain; i++) {
      this.rainItems.push({
        p: new THREE.Vector3(rand(-2.8, 2.8), rand(-0.2, 3.2), rand(-0.9, 1.5)),
        spd: rand(4.2, 6.8),
        s: rand(0.65, 1.35),
      });
    }
    this.group.add(this.drops);

    for (let k = 0; k < 3; k++) {
      const mat = new THREE.MeshBasicMaterial({
        color: new THREE.Color(k % 2 === 0 ? this.theme.ringA : this.theme.ringB),
        transparent: true,
        opacity: 0,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
        side: THREE.DoubleSide,
      });
      const m = new THREE.Mesh(this.ringGeo, mat);
      m.position.set(0, 0.08 + k * 0.03, 0.15);
      m.rotation.set(-Math.PI / 2, 0, 0);
      this.group.add(m);
      this.rings.push({ m, mat, t0: 0.12 + k * 0.18, fired: false });
    }

    this.chips = new ChipSwarm(this.group, count(ctx, [26, 16, 24, 34, 44]), -3.1);
    this.bills = new BillSwarm(this.group, count(ctx, [14, 10, 14, 20, 26]));
  }

  update(t: number, dt: number): void {
    const ctx = this.ctx;
    const out = clamp01((t - (ctx.dur - 0.24)) / 0.24);

    this.rings.forEach((rg, idx) => {
      const age = t - rg.t0;
      if (age < 0 || age > 0.72) {
        rg.m.visible = false;
        return;
      }
      if (!rg.fired) {
        rg.fired = true;
        if (idx === 0) ctx.flash(this.theme.flash, 65);
      }
      rg.m.visible = true;
      const k = age / 0.72;
      rg.m.scale.setScalar(0.35 + easeOutCubic(k) * 2.15);
      rg.mat.opacity = (1 - k) * 0.8 * (1 - out);
    });

    const settleAt = Math.min(0.46, ctx.dur * 0.36);
    if (!this.settled && t >= settleAt) {
      this.settled = true;
      ctx.shake(1);
      ctx.flash(this.theme.flash, 75);
      const p = ctx.project(this.pTmp.set(0, 1.42, 0));
      this.spawnReticle(p.x, p.y);
      ctx.sfx(this.theme.sfx, p.x + (ctx.side <= 0 ? 52 : -210), p.y - 72, 48, -4, this.theme.stampCol);
      this.chips.bodies.forEach((_, i) => {
        const a = rand(0, Math.PI * 2);
        this.chips.launch(i, t + rand(0, 0.16), new THREE.Vector3(rand(-0.5, 0.5), rand(1.0, 1.75), 0.12), new THREE.Vector3(Math.cos(a) * rand(1.0, 2.2), rand(0.9, 2.3), rand(-0.45, 1.0)), 1.1, rand(0.85, 1.15));
      });
      this.bills.bodies.forEach((_, i) => {
        this.bills.launch(i, t + rand(0, 0.2), new THREE.Vector3(rand(-0.7, 0.7), rand(1.2, 2.0), 0.15), new THREE.Vector3(rand(-1.6, 1.6), rand(0.3, 1.5), rand(-0.35, 0.9)), 1.4);
      });
    }

    this.rainItems.forEach((rd, i) => {
      rd.p.y -= rd.spd * dt;
      rd.p.x -= rd.spd * 0.18 * dt;
      if (rd.p.y < -0.3) {
        rd.p.y = 3.2;
        rd.p.x = rand(-2.4, 3.2);
      }
      tmpObj.position.copy(rd.p);
      tmpObj.rotation.set(0, 0, -0.18);
      tmpObj.scale.set(rd.s, rd.s * clamp01(t / 0.16) * (1 - out), 1);
      tmpObj.updateMatrix();
      this.drops.setMatrixAt(i, tmpObj.matrix);
    });
    this.drops.instanceMatrix.needsUpdate = true;

    this.chips.update(t, dt);
    this.bills.update(t, dt);
  }

  private spawnReticle(x: number, y: number): void {
    const s = svgEl('svg', { width: 240, height: 240, viewBox: '-120 -120 240 240' });
    s.style.cssText = `position:absolute;left:${x - 120}px;top:${y - 120}px;pointer-events:none;overflow:visible;animation:heroes-pop 0.2s ease-out`;
    s.appendChild(svgEl('circle', { cx: 0, cy: 0, r: 82, fill: 'none', stroke: this.theme.ringA, 'stroke-width': 2.5, 'stroke-dasharray': '10 8', opacity: '0.72' }));
    s.appendChild(svgEl('circle', { cx: 0, cy: 0, r: 52, fill: 'none', stroke: this.theme.ringB, 'stroke-width': 1.6, opacity: '0.68' }));
    s.appendChild(svgEl('path', { d: 'M-96 0 L-62 0 M62 0 L96 0 M0 -96 L0 -62 M0 62 L0 96', stroke: this.theme.ringB, 'stroke-width': 2.2, opacity: '0.78' }));
    this.ctx.overlay.appendChild(s);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.chips.dispose();
    this.bills.dispose();
    this.drops.dispose();
    this.rainGeo.dispose();
    this.rainMat.dispose();
    for (const rg of this.rings) rg.mat.dispose();
    this.ringGeo.dispose();
  }
}

/** How many visual variants each signature ability has (ctx.variant is 0..n-1). */
export function abilityVariants(id: number): number {
  switch (id) {
    case 99:
    case 4:
      return 4;
    case 5:
      return SAKURA_THEMES.length;
    case 6:
      return INTERVIEW_THEMES.length;
    case 7:
      return RAIN_THEMES.length;
    case 1:
      return 4;
    case 2:
      return 4;
    case 3:
      return 4;
    default:
      return DRAGON_PALETTES.length;
  }
}

export function makeAbility(id: number, ctx: AbilityCtx): Ability {
  switch (id) {
    case 99:
      return new DealerGlam(ctx);
    case 4:
      return new CardMagic(ctx);
    case 5:
      return new NightSakura(ctx);
    case 6:
      return new FinalInterview(ctx);
    case 7:
      return new ColdRain(ctx);
    case 1:
      return new InkTiger(ctx);
    case 2:
      return new BloodButterflies(ctx);
    case 3:
      return new GunBarrage(ctx);
    default:
      return new GoldenDragon(ctx);
  }
}

