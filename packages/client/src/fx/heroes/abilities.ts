import * as THREE from 'three';
import { sfx } from '../../audio/sfxKit.js';
import type { HeroModel } from './models.js';
import { billTexture, chipTexture, inkTigerTexture, scaleTexture, wingTexture } from './textures.js';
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

class GoldenDragon implements Ability {
  private group = new THREE.Group();
  private segGeo = new THREE.SphereGeometry(1, 16, 12);
  private segMat = toon('#d8962a', { emissive: '#3a1c00', map: scaleTexture() });
  private segLine = outlineMaterial(1.0, '#2a1200');
  private segs: THREE.InstancedMesh;
  private segOut: THREE.InstancedMesh;
  private glows: THREE.InstancedMesh;
  private glowGeo = new THREE.PlaneGeometry(1, 1);
  private glowMat = glowPlaneMat('#ffb020', 0.42);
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
    this.roarAt = this.dragonDur * 0.86;
    const cn = count(ctx, [40, 18, 50, 90, 140]);
    this.chips = new ChipSwarm(this.group, cn);
    this.bills = new BillSwarm(this.group, Math.round(cn * 0.6));
    ctx.scene.add(this.group);
  }

  private buildHead(): THREE.Object3D {
    const scales = scaleTexture();
    const bronze = toon('#d8962a', { emissive: '#3a1c00', map: scales });
    const plate = toon('#f2c24a', { emissive: '#4a2a00' });
    const dark = toon('#3a1405');
    const ivory = toon('#fff1cc', { hatch: false });
    const flame = toon('#d8241a', { emissive: '#4a0800' });
    const mouth = toon('#7a0c0c', { emissive: '#2a0000' });
    const line = outlineMaterial(1.1, '#120600');
    this.headMats.push(bronze, plate, dark, ivory, flame, mouth, line);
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
      add(this.head, ell(0.024, 0.011, 0.012), toon('#fff6c0', { emissive: '#ffb000', hatch: false }), [0.085 * s, 0.06, 0.12], [0, 0.5 * s, 0.25 * s], false);
      const eye = glowSprite('#ff4a00', 0.075, 1);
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

  /** Helix around the hero that finally swoops at the camera. */
  private path(u: number, out: THREE.Vector3): THREE.Vector3 {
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
      ctx.sfx('ドドドド', p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 64, -10, '#ffe14d');
    }
    const h = Math.min(1.02, easeInOut(clamp01(t / this.dragonDur)) * 1.02);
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
      // cash explosion out of the roar
      const mouth = this.head.position.clone();
      for (let i = 0; i < this.chips.bodies.length; i++) {
        const d = new THREE.Vector3(rand(-1, 1), rand(-0.3, 1.2), rand(-0.6, 0.35)).normalize().multiplyScalar(rand(2.5, 5.5));
        this.chips.launch(i, t + rand(0, 0.12), mouth, d, rand(0.8, 1.3), rand(0.8, 1.3));
      }
      for (let i = 0; i < this.bills.bodies.length; i++) {
        const d = new THREE.Vector3(rand(-1, 1), rand(-0.3, 1), rand(-0.5, 0.4)).normalize().multiplyScalar(rand(2, 4));
        this.bills.launch(i, t + rand(0, 0.15), mouth, d, rand(1, 1.6));
      }
    }
    // pre-roar: a vortex of chips around the hero
    if (!this.roared && t > this.nextChip) {
      this.nextChip = t + 0.05;
      const i = Math.floor(Math.random() * this.chips.bodies.length);
      const a = rand(0, Math.PI * 2);
      this.chips.launch(i, t, tmpV.set(Math.cos(a) * 1.1, rand(0.1, 1.2), Math.sin(a) * 0.9), new THREE.Vector3(-Math.sin(a) * 2, rand(2.5, 4), Math.cos(a) * 2), 1.1, 1.2);
    }
    this.chips.update(t, dt);
    this.bills.update(t, dt);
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
  private arcs: Array<{ mesh: THREE.Mesh; mat: THREE.ShaderMaterial; t0: number }> = [];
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

  constructor(private ctx: AbilityCtx) {
    this.jaw = this.buildTiger();
    this.tiger.visible = false;
    this.group.add(this.tiger);
    this.leapAt = ctx.dur * 0.2;
    const nArcs = ctx.kind !== 'win' ? 2 : [0, 1, 2, 3, 5][ctx.tier];
    for (let j = 0; j < nArcs; j++) {
      const R1 = rand(1.6, 2.4);
      const R0 = R1 * 0.78;
      const len = rand(2.0, 2.6);
      const start = rand(-0.3, 0.3);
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
      mesh.position.set(rand(-0.3, 0.3), 1.15 + rand(-0.25, 0.25), 0.9);
      mesh.rotation.set(rand(-0.3, 0.3), rand(-0.3, 0.3), (j % 2 ? 1 : -1) * rand(0.3, 1.2) + Math.PI * (j % 2));
      mesh.renderOrder = 9;
      this.group.add(mesh);
      this.arcs.push({ mesh, mat, t0: this.leapAt + this.leapDur * 0.7 + j * 0.12 });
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
    this.aura = new THREE.Mesh(new THREE.PlaneGeometry(3.6, 3.6), glowPlaneMat('#2b3fa8', 0));
    this.aura.position.set(0, 1.1, -0.8);
    this.group.add(this.aura);
    ctx.scene.add(this.group);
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
      const start = tmpV.set((ctx.side || 1) * 1.1, 2.7, -1.5);
      const end = cameraPoint(cam, 2.5, 0, 0.0, tmpV2);
      const e = easeOutCubic(clamp01(k));
      this.tiger.position.lerpVectors(start, end, e);
      this.tiger.position.y += Math.sin(Math.PI * clamp01(k)) * 0.5;
      this.tiger.lookAt(cam.position);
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
        const c = this.tiger.position.clone();
        this.dItems.forEach((d, i) => {
          d.t0 = t + rand(0, 0.06);
          d.p.copy(c);
          d.v.set(rand(-1, 1), rand(-0.6, 1), rand(-1.2, -0.1)).normalize().multiplyScalar(rand(2, 5));
          d.life = rand(0.5, 0.9);
          void i;
        });
        if (ctx.tier >= 3 && ctx.kind === 'win') this.splitAt = t + 0.26;
      }
    } else this.tiger.visible = false;

    if (t >= this.splitAt) {
      this.splitAt = Infinity;
      ctx.split(-28);
    }
    for (const a of this.arcs) {
      const kk = (t - a.t0) / 0.13;
      a.mat.uniforms.uProg.value = clamp01(kk);
      a.mat.uniforms.uFade.value = clamp01((t - a.t0 - 0.3) / 0.45);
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

  /** Big sumi brush slashes across the whole screen (DOM). */
  private inkSplash(): void {
    const ov = this.ctx.overlay;
    const W = ov.clientWidth || innerWidth;
    const H = ov.clientHeight || innerHeight;
    const svg = svgEl('svg', { width: W, height: H, viewBox: `0 0 ${W} ${H}` });
    svg.style.cssText = 'position:absolute;inset:0;pointer-events:none';
    const strokes = this.ctx.tier >= 3 && this.ctx.kind === 'win' ? 3 : 2;
    for (let s = 0; s < strokes; s++) {
      const y0 = H * rand(0.25, 0.75);
      const ang = rand(-0.5, 0.5);
      const x0 = -W * 0.1;
      const x1 = W * 1.1;
      const y1 = y0 + Math.tan(ang) * (x1 - x0);
      const thick = Math.min(W, H) * rand(0.06, 0.1);
      // build a tapered brush polygon with ragged edges
      const steps = 40;
      const top: string[] = [];
      const bot: string[] = [];
      for (let i = 0; i <= steps; i++) {
        const k = i / steps;
        const x = x0 + (x1 - x0) * k;
        const y = y0 + (y1 - y0) * k;
        const w = thick * Math.sin(Math.PI * Math.min(1, k * 1.15)) * (0.75 + Math.random() * 0.35);
        top.push(`${x.toFixed(1)},${(y - w / 2).toFixed(1)}`);
        bot.unshift(`${x.toFixed(1)},${(y + w / 2 + rand(-3, 3)).toFixed(1)}`);
      }
      const poly = svgEl('polygon', { points: [...top, ...bot].join(' '), fill: '#06060c', opacity: 0.92 });
      poly.style.clipPath = 'inset(0 100% 0 0)';
      poly.style.animation = `heroes-wipe 0.16s ${s * 0.08}s ease-out forwards`;
      svg.appendChild(poly);
      // red edge line
      const edge = svgEl('polyline', { points: top.join(' '), fill: 'none', stroke: s % 2 ? '#e0162f' : '#2b3fa8', 'stroke-width': 3 });
      edge.style.clipPath = 'inset(0 100% 0 0)';
      edge.style.animation = `heroes-wipe 0.16s ${s * 0.08}s ease-out forwards`;
      svg.appendChild(edge);
      for (let d = 0; d < 14; d++) {
        const k = Math.random();
        const cx = x0 + (x1 - x0) * k + rand(-30, 30);
        const cy = y0 + (y1 - y0) * k + rand(-thick * 1.4, thick * 1.4);
        svg.appendChild(svgEl('circle', { cx: cx.toFixed(1), cy: cy.toFixed(1), r: rand(2, 9).toFixed(1), fill: '#06060c' }));
      }
    }
    ov.appendChild(svg);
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

function wingGeometry(): THREE.BufferGeometry {
  const s = new THREE.Shape();
  s.moveTo(0, 0);
  s.bezierCurveTo(0.06, 0.1, 0.16, 0.12, 0.17, 0.05);
  s.bezierCurveTo(0.18, 0.0, 0.1, -0.02, 0.06, -0.02);
  s.bezierCurveTo(0.11, -0.05, 0.11, -0.12, 0.06, -0.12);
  s.bezierCurveTo(0.03, -0.12, 0.01, -0.06, 0, 0);
  const g = new THREE.ShapeGeometry(s, 8);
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

class BloodButterflies implements Ability {
  private group = new THREE.Group();
  private geo = wingGeometry();
  private mat = new THREE.MeshBasicMaterial({ map: wingTexture(), side: THREE.DoubleSide, transparent: true });
  private left: THREE.InstancedMesh;
  private right: THREE.InstancedMesh;
  private items: Array<{ a0: number; r: number; y0: number; w: number; ph: number; shootAt: number; to: THREE.Vector3; s: number }> = [];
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

  constructor(private ctx: AbilityCtx) {
    const n = count(ctx, [36, 18, 40, 64, 96]);
    this.left = new THREE.InstancedMesh(this.geo, this.mat, n);
    this.right = new THREE.InstancedMesh(this.geo, this.mat, n);
    for (const m of [this.left, this.right]) {
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      this.group.add(m);
    }
    for (let i = 0; i < n; i++) {
      this.items.push({
        a0: rand(0, Math.PI * 2),
        r: rand(0.75, 1.6),
        y0: rand(0, 2.3),
        w: rand(1.6, 3) * (i % 2 ? 1 : -1),
        ph: rand(0, 6),
        shootAt: ctx.dur * rand(0.45, 0.78),
        to: new THREE.Vector3(rand(-1.4, 1.4), rand(-1.2, 1.2), 0),
        s: rand(0.45, 0.95),
      });
    }
    this.petals = new PetalWind(this.group, count(ctx, [40, 30, 60, 110, 160]), ['#c8102e', '#ff4d6d', '#ffd1dc', '#7a0418'], ctx.side >= 0 ? -1 : 1);
    this.aura = new THREE.Mesh(new THREE.PlaneGeometry(3.6, 3.6), glowPlaneMat('#c8102e', 0));
    this.aura.position.set(0, 1.1, -0.8);
    this.group.add(this.aura);
    ctx.scene.add(this.group);
  }

  update(t: number): void {
    const ctx = this.ctx;
    const cam = ctx.camera;
    (this.aura.material as THREE.MeshBasicMaterial).opacity = 0.5 * clamp01(t / 0.3) * (1 - clamp01((t - ctx.dur * 0.8) / 0.3));
    if (!this.sfxDone && t > 0.05) {
      this.sfxDone = true;
      const p = ctx.project(tmpV.set(0, 1.25, 0));
      ctx.sfx('ザワ…ザワ…', p.x + (ctx.side || 1) * 120 - 90, p.y - 40, 52, -6, '#ffd1dc');
      sfx.butterflies();
    }
    this.items.forEach((b, i) => {
      let pos: THREE.Vector3;
      let vel: THREE.Vector3;
      if (t < b.shootAt) {
        const a = b.a0 + b.w * t;
        const r = b.r * (0.5 + 0.5 * clamp01(t / 0.4));
        pos = tmpV.set(Math.cos(a) * r, b.y0 + Math.sin(t * 2 + b.ph) * 0.2, Math.sin(a) * r * 0.8);
        vel = tmpV2.set(-Math.sin(a) * b.w, 0.2, Math.cos(a) * b.w * 0.8);
      } else {
        const k = clamp01((t - b.shootAt) / 0.45);
        const a = b.a0 + b.w * b.shootAt;
        const from = new THREE.Vector3(Math.cos(a) * b.r, b.y0, Math.sin(a) * b.r * 0.8);
        const to = cameraPoint(cam, 1.1, b.to.x, b.to.y, new THREE.Vector3());
        pos = tmpV.lerpVectors(from, to, k * k);
        vel = tmpV2.copy(to).sub(from);
        if (k >= 1) {
          hide(this.left, i);
          hide(this.right, i);
          return;
        }
      }
      tmpQ.setFromUnitVectors(UP, vel.normalize());
      const flap = Math.sin(t * 22 + b.ph) * 1.1;
      const s = b.s * clamp01(t / 0.25);
      this.body.compose(pos, tmpQ, new THREE.Vector3(s, s, s));
      this.wing.makeRotationY(flap);
      this.left.setMatrixAt(i, new THREE.Matrix4().multiplyMatrices(this.body, this.wing));
      this.wing.makeRotationY(Math.PI - flap);
      this.right.setMatrixAt(i, new THREE.Matrix4().multiplyMatrices(this.body, this.wing));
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

  constructor(private ctx: AbilityCtx) {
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
    ctx.scene.add(this.group);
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
    // keep impacts on the hero's half so titles stay readable
    const sx = ctx.side === 0 ? rand(-0.9, 0.9) : ctx.side < 0 ? rand(-1, 0.15) : rand(-0.15, 1);
    const sy = ctx.side === 0 ? rand(-0.05, 0.9) : rand(-0.9, 0.9);
    const to = cameraPoint(ctx.camera, 0.6, sx, sy, new THREE.Vector3());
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
    if (this.shots % 3 === 0 && this.holes < (ctx.kind === 'win' ? 4 + ctx.tier * 2 : 6)) {
      this.holes++;
      this.bulletHole(to);
      const c0 = (this.holes * 7) % this.chips.bodies.length;
      for (let k = 0; k < 6; k++) {
        const i = (c0 + k) % this.chips.bodies.length;
        const v = new THREE.Vector3(rand(-1, 1), rand(0, 1.4), rand(-1.4, -0.2)).multiplyScalar(rand(1.5, 3));
        this.chips.launch(i, t, cameraPoint(ctx.camera, 1.4, rand(-0.7, 0.7), rand(-0.6, 0.6), new THREE.Vector3()), v, 0.8, 1.4);
      }
    }
  }

  private bulletHole(world: THREE.Vector3): void {
    const p = this.ctx.project(world);
    const r = rand(10, 16);
    const svg = svgEl('svg', { width: 160, height: 160, viewBox: '-80 -80 160 160' });
    svg.style.cssText = `position:absolute;left:${p.x - 80}px;top:${p.y - 80}px;pointer-events:none;overflow:visible`;
    let d = '';
    for (let i = 0; i < 9; i++) {
      const a = (i / 9) * Math.PI * 2 + rand(-0.2, 0.2);
      const l = rand(30, 70);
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
      this.nextShot += 1 / this.rate;
      if (this.shots % 6 === 0) ctx.shake(1);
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

class DealerGlam implements Ability {
  private group = new THREE.Group();
  private petals: PetalWind;
  private chips: ChipSwarm;
  private glitter: THREE.Points;
  private gGeo = new THREE.BufferGeometry();
  private gMat: THREE.PointsMaterial;
  private launched = false;

  constructor(private ctx: AbilityCtx) {
    this.petals = new PetalWind(this.group, Math.round(70 * ctx.q), ['#c8102e', '#e8243f', '#7a0418', '#ffd1dc'], ctx.side >= 0 ? -1 : 1);
    this.chips = new ChipSwarm(this.group, Math.round(36 * ctx.q), -2.4);
    const n = Math.round(220 * ctx.q);
    const pos = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) {
      pos[i * 3] = rand(-2.5, 2.5);
      pos[i * 3 + 1] = rand(0, 3);
      pos[i * 3 + 2] = rand(-1, 2.5);
    }
    this.gGeo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.gMat = new THREE.PointsMaterial({ map: glowTexture(), color: '#ffd34d', size: 0.06, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
    this.glitter = new THREE.Points(this.gGeo, this.gMat);
    this.group.add(this.glitter);
    ctx.scene.add(this.group);
  }

  update(t: number, dt: number): void {
    if (!this.launched && t > 0.15) {
      this.launched = true;
      sfx.dealerGlam();
      this.chips.bodies.forEach((_b, i) => {
        const to = cameraPoint(this.ctx.camera, 0.8, rand(-1.2, 1.2), rand(-1, 1), new THREE.Vector3());
        const from = new THREE.Vector3(rand(-0.6, 0.6), rand(0.6, 1.2), 0.4);
        const v = to.sub(from).multiplyScalar(rand(1.6, 2.4));
        v.y += 1.2;
        this.chips.launch(i, t + rand(0, 0.35), from, v, 0.9, 1.3);
      });
    }
    this.gMat.size = 0.05 + Math.abs(Math.sin(t * 14)) * 0.04;
    this.glitter.rotation.y = t * 0.3;
    this.petals.update(t);
    this.chips.update(t, dt);
  }

  dispose(): void {
    this.ctx.scene.remove(this.group);
    this.petals.dispose();
    this.chips.dispose();
    this.gGeo.dispose();
    this.gMat.dispose();
  }
}

export function makeAbility(id: number, ctx: AbilityCtx): Ability {
  switch (id) {
    case 99:
      return new DealerGlam(ctx);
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

