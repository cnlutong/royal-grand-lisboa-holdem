/**
 * 3D effects layer (three.js).
 *
 * A single fullscreen transparent WebGL canvas sits above the 2D UI. All
 * public coordinates are viewport CSS pixels (getBoundingClientRect space).
 * Internally the orthographic camera maps world (x, -y) 1:1 to CSS pixels,
 * while meshes keep real depth + rotation so lighting reads as 3D.
 */
import * as THREE from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import {
  getBillGeometry,
  getBillMaterial,
  getCardGeometry,
  getCardMaterials,
  getChipGeometry,
  getChipMaterials,
  getCoinGeometry,
  getCoinMaterial,
  getDebrisMaterial,
  getDiamondGeometry,
  getShardGeometry,
  getShardMaterial,
  getStreakTexture,
  getTetraGeometry,
  getUnitPlane,
  toneColor,
} from './fxAssets.js';

export interface FxPoint {
  x: number;
  y: number;
}
export type FxTone = 'gold' | 'magenta' | 'purple' | 'cyan' | 'red' | 'white';

/* ------------------------------------------------------------------ */
/* Math helpers                                                        */
/* ------------------------------------------------------------------ */

const rand = (a: number, b: number) => a + Math.random() * (b - a);
const clamp = (v: number, a: number, b: number) => Math.min(b, Math.max(a, v));
const clamp01 = (v: number) => clamp(v, 0, 1);
const easeOutCubic = (t: number) => 1 - Math.pow(1 - t, 3);
const easeOutQuart = (t: number) => 1 - Math.pow(1 - t, 4);
const easeInOutSine = (t: number) => -(Math.cos(Math.PI * t) - 1) / 2;

const _m = new THREE.Matrix4();
const _q = new THREE.Quaternion();
const _p = new THREE.Vector3();
const _s = new THREE.Vector3();
const _e = new THREE.Euler();
/** Tilt first, then lean in screen space (separate instance: Euler.set keeps the previous order). */
const _eZYX = new THREE.Euler(0, 0, 0, 'ZYX');
const _c = new THREE.Color();
const WHITE = new THREE.Color('#ffffff');
const AXIS_Z = new THREE.Vector3(0, 0, 1);

/** Pure additive light: adds rgb, never touches destination alpha (so glows over the page are additive). */
function makeAdditive<T extends THREE.Material>(m: T): T {
  m.blending = THREE.CustomBlending;
  m.blendEquation = THREE.AddEquation;
  m.blendSrc = THREE.SrcAlphaFactor;
  m.blendDst = THREE.OneFactor;
  m.blendSrcAlpha = THREE.ZeroFactor;
  m.blendDstAlpha = THREE.OneFactor;
  m.transparent = true;
  m.depthWrite = false;
  m.depthTest = false;
  return m;
}

/* ------------------------------------------------------------------ */
/* Shaders                                                             */
/* ------------------------------------------------------------------ */

const UV_VERT = /* glsl */ `
varying vec2 vUv;
void main() {
  vUv = uv;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
}`;

const POINTS_VERT = /* glsl */ `
attribute float aSize;
attribute float aAlpha;
attribute vec3 aColor;
uniform float uPixelRatio;
varying vec3 vColor;
varying float vAlpha;
void main() {
  vColor = aColor;
  vAlpha = aAlpha;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  gl_PointSize = aSize * uPixelRatio;
}`;

const POINTS_FRAG = /* glsl */ `
uniform float uSoft;
uniform float uCore;
varying vec3 vColor;
varying float vAlpha;
void main() {
  vec2 c = gl_PointCoord - 0.5;
  float d = length(c) * 2.0;
  if (d > 1.0) discard;
  float a = pow(1.0 - d, uSoft);
  vec3 col = mix(vColor, vec3(1.0), pow(1.0 - d, 6.0) * uCore);
  gl_FragColor = vec4(col, a * vAlpha);
  #include <colorspace_fragment>
}`;

const RING_FRAG = /* glsl */ `
uniform float uProg;
uniform float uAlpha;
uniform float uWidth;
uniform vec3 uColor;
uniform vec3 uHot;
varying vec2 vUv;
void main() {
  vec2 p = vUv * 2.0 - 1.0;
  float r = length(p);
  float w = uWidth;
  float band = smoothstep(uProg - w, uProg, r) * (1.0 - smoothstep(uProg, uProg + w * 0.35, r));
  float trail = smoothstep(uProg - w * 3.5, uProg, r) * step(r, uProg) * 0.22;
  float a = (band + trail) * uAlpha;
  vec3 col = mix(uColor, uHot, band * 0.75);
  gl_FragColor = vec4(col, a);
  #include <colorspace_fragment>
}`;

const GLOW_FRAG = /* glsl */ `
uniform float uAlpha;
uniform float uPow;
uniform vec3 uColor;
uniform vec3 uHot;
varying vec2 vUv;
void main() {
  vec2 p = vUv * 2.0 - 1.0;
  float r = length(p);
  float g = pow(max(0.0, 1.0 - r), uPow);
  float core = pow(max(0.0, 1.0 - r * 2.4), 2.0);
  vec3 col = mix(uColor, uHot, clamp(core + g * 0.3, 0.0, 1.0));
  gl_FragColor = vec4(col, (g + core) * uAlpha);
  #include <colorspace_fragment>
}`;

const RAYS_FRAG = /* glsl */ `
uniform float uTime;
uniform float uAlpha;
uniform float uCount;
uniform vec3 uColor;
uniform vec3 uHot;
varying vec2 vUv;
void main() {
  vec2 p = vUv * 2.0 - 1.0;
  float r = length(p);
  float ang = atan(p.y, p.x);
  float rays = pow(abs(sin(ang * uCount * 0.5 + uTime * 0.6)), 10.0);
  float rays2 = pow(abs(sin(ang * uCount * 0.37 - uTime * 0.9 + 1.3)), 16.0);
  float shimmer = 0.75 + 0.25 * sin(ang * 23.0 + uTime * 3.0 + r * 9.0);
  float fall = pow(max(0.0, 1.0 - r), 1.7);
  float core = pow(max(0.0, 1.0 - r * 2.6), 2.2);
  float v = (rays * 0.85 + rays2 * 0.65) * fall * shimmer + core * 0.9;
  vec3 col = mix(uColor, uHot, clamp(core + rays * 0.25, 0.0, 1.0));
  gl_FragColor = vec4(col, v * uAlpha);
  #include <colorspace_fragment>
}`;

const PILLAR_FRAG = /* glsl */ `
uniform float uAlpha;
uniform float uTime;
uniform vec3 uColor;
uniform vec3 uHot;
varying vec2 vUv;
void main() {
  float x = abs(vUv.x * 2.0 - 1.0);
  float beam = pow(max(0.0, 1.0 - x), 3.0);
  float core = pow(max(0.0, 1.0 - x * 3.2), 2.0);
  float v = vUv.y;
  float vf = smoothstep(0.0, 0.06, v) * pow(1.0 - v, 0.7);
  float flick = 0.78 + 0.22 * sin(v * 42.0 - uTime * 34.0) * sin(v * 13.0 + uTime * 7.0);
  float a = (beam * 0.75 + core * 1.2) * vf * flick * uAlpha;
  vec3 col = mix(uColor, uHot, clamp(core + beam * 0.35, 0.0, 1.0));
  gl_FragColor = vec4(col, a);
  #include <colorspace_fragment>
}`;

/* ------------------------------------------------------------------ */
/* Engine core                                                         */
/* ------------------------------------------------------------------ */

interface Disposable {
  dispose(): void;
}

abstract class Fx {
  readonly group = new THREE.Group();
  protected age = 0;
  private owned: Disposable[] = [];

  constructor(protected readonly eng: Engine) {
    eng.scene.add(this.group);
  }

  protected own<T extends Disposable>(d: T): T {
    this.owned.push(d);
    return d;
  }

  /** Advance; return false when finished. */
  abstract update(dt: number): boolean;

  dispose(): void {
    this.group.removeFromParent();
    for (const d of this.owned) d.dispose();
    this.owned = [];
  }
}

/* ---------- point particles ---------- */

interface Pt {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  age: number;
  life: number;
  s0: number;
  s1: number;
  r0: number;
  g0: number;
  b0: number;
  r1: number;
  g1: number;
  b1: number;
  a0: number;
  grav: number;
  drag: number;
  sway: number;
  swayF: number;
  phase: number;
}

interface PtInit {
  x: number;
  y: number;
  z?: number;
  vx?: number;
  vy?: number;
  vz?: number;
  life: number;
  s0: number;
  s1?: number;
  c0: THREE.Color;
  c1?: THREE.Color;
  a0?: number;
  grav?: number;
  drag?: number;
  sway?: number;
  swayF?: number;
}

class PointBatch implements Disposable {
  readonly obj: THREE.Points;
  private readonly geo = new THREE.BufferGeometry();
  private readonly mat: THREE.ShaderMaterial;
  private readonly pos: Float32Array;
  private readonly col: Float32Array;
  private readonly size: Float32Array;
  private readonly alpha: Float32Array;
  private readonly parts: Pt[] = [];

  constructor(
    eng: Engine,
    private readonly cap: number,
    blend: 'add' | 'normal',
    soft = 1.6,
    core = 0.6,
  ) {
    this.pos = new Float32Array(cap * 3);
    this.col = new Float32Array(cap * 3);
    this.size = new Float32Array(cap);
    this.alpha = new Float32Array(cap);
    const dyn = <A extends THREE.BufferAttribute>(a: A) => a.setUsage(THREE.DynamicDrawUsage);
    this.geo.setAttribute('position', dyn(new THREE.BufferAttribute(this.pos, 3)));
    this.geo.setAttribute('aColor', dyn(new THREE.BufferAttribute(this.col, 3)));
    this.geo.setAttribute('aSize', dyn(new THREE.BufferAttribute(this.size, 1)));
    this.geo.setAttribute('aAlpha', dyn(new THREE.BufferAttribute(this.alpha, 1)));
    this.geo.setDrawRange(0, 0);
    this.mat = new THREE.ShaderMaterial({
      uniforms: {
        uPixelRatio: eng.pixelRatioUniform,
        uSoft: { value: soft },
        uCore: { value: core },
      },
      vertexShader: POINTS_VERT,
      fragmentShader: POINTS_FRAG,
      transparent: true,
      depthWrite: false,
      depthTest: false,
    });
    if (blend === 'add') makeAdditive(this.mat);
    this.obj = new THREE.Points(this.geo, this.mat);
    this.obj.frustumCulled = false;
  }

  get count(): number {
    return this.parts.length;
  }

  add(i: PtInit): void {
    if (this.parts.length >= this.cap) return;
    const c1 = i.c1 ?? i.c0;
    this.parts.push({
      x: i.x,
      y: i.y,
      z: i.z ?? 0,
      vx: i.vx ?? 0,
      vy: i.vy ?? 0,
      vz: i.vz ?? 0,
      age: 0,
      life: i.life,
      s0: i.s0,
      s1: i.s1 ?? i.s0,
      r0: i.c0.r,
      g0: i.c0.g,
      b0: i.c0.b,
      r1: c1.r,
      g1: c1.g,
      b1: c1.b,
      a0: i.a0 ?? 1,
      grav: i.grav ?? 0,
      drag: i.drag ?? 0,
      sway: i.sway ?? 0,
      swayF: i.swayF ?? 0,
      phase: Math.random() * Math.PI * 2,
    });
  }

  step(dt: number): void {
    const { parts, pos, col, size, alpha } = this;
    let n = 0;
    for (let i = 0; i < parts.length; ) {
      const p = parts[i];
      p.age += dt;
      if (p.age >= p.life) {
        parts[i] = parts[parts.length - 1];
        parts.pop();
        continue;
      }
      if (p.drag) {
        const d = Math.exp(-p.drag * dt);
        p.vx *= d;
        p.vy *= d;
        p.vz *= d;
      }
      p.vy += p.grav * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.z += p.vz * dt;
      const k = p.age / p.life;
      const sx = p.sway ? Math.sin(p.phase + p.age * p.swayF) * p.sway : 0;
      pos[n * 3] = p.x + sx;
      pos[n * 3 + 1] = p.y;
      pos[n * 3 + 2] = p.z;
      col[n * 3] = p.r0 + (p.r1 - p.r0) * k;
      col[n * 3 + 1] = p.g0 + (p.g1 - p.g0) * k;
      col[n * 3 + 2] = p.b0 + (p.b1 - p.b0) * k;
      size[n] = p.s0 + (p.s1 - p.s0) * k;
      alpha[n] = p.a0 * Math.min(1, k / 0.08) * Math.pow(1 - k, 1.3);
      n++;
      i++;
    }
    for (const name of ['position', 'aColor', 'aSize', 'aAlpha']) {
      this.geo.getAttribute(name).needsUpdate = true;
    }
    this.geo.setDrawRange(0, n);
  }

  dispose(): void {
    this.geo.dispose();
    this.mat.dispose();
  }
}

/* ---------- velocity-stretched streaks ---------- */

interface Streak {
  x: number;
  y: number;
  vx: number;
  vy: number;
  age: number;
  life: number;
  len: number;
  width: number;
  c: THREE.Color;
  drag: number;
  grav: number;
  v0: number;
}

class StreakBatch implements Disposable {
  readonly mesh: THREE.InstancedMesh;
  private readonly mat: THREE.MeshBasicMaterial;
  private readonly parts: Streak[] = [];

  constructor(private readonly cap: number) {
    this.mat = makeAdditive(
      new THREE.MeshBasicMaterial({ map: getStreakTexture(), color: '#ffffff', side: THREE.DoubleSide }),
    );
    this.mesh = new THREE.InstancedMesh(getUnitPlane(), this.mat, cap);
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.mesh.setColorAt(0, WHITE);
    this.mesh.count = 0;
  }

  get count(): number {
    return this.parts.length;
  }

  add(s: Omit<Streak, 'age' | 'v0'>): void {
    if (this.parts.length >= this.cap) return;
    this.parts.push({ ...s, age: 0, v0: Math.hypot(s.vx, s.vy) || 1 });
  }

  step(dt: number): void {
    const { parts, mesh } = this;
    let n = 0;
    for (let i = 0; i < parts.length; ) {
      const p = parts[i];
      p.age += dt;
      if (p.age >= p.life) {
        parts[i] = parts[parts.length - 1];
        parts.pop();
        continue;
      }
      const d = Math.exp(-p.drag * dt);
      p.vx *= d;
      p.vy = p.vy * d + p.grav * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      const speed = Math.hypot(p.vx, p.vy);
      const k = p.age / p.life;
      const len = p.len * (0.25 + 0.75 * clamp01(speed / p.v0));
      const ang = Math.atan2(p.vy, p.vx);
      const dx = Math.cos(ang);
      const dy = Math.sin(ang);
      _p.set(p.x - dx * len * 0.5, p.y - dy * len * 0.5, 5);
      _q.setFromAxisAngle(AXIS_Z, ang);
      _s.set(len, p.width * (1 - k * 0.5), 1);
      _m.compose(_p, _q, _s);
      mesh.setMatrixAt(n, _m);
      const fade = Math.pow(1 - k, 1.4);
      _c.copy(p.c).multiplyScalar(fade);
      mesh.setColorAt(n, _c);
      n++;
      i++;
    }
    mesh.count = n;
    mesh.instanceMatrix.needsUpdate = true;
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
  }

  dispose(): void {
    this.mesh.dispose();
    this.mat.dispose();
  }
}

/* ---------- shader sprites (ring / glow / rays) ---------- */

class ShaderSprite implements Disposable {
  readonly mesh: THREE.Mesh;
  readonly mat: THREE.ShaderMaterial;

  constructor(frag: string, uniforms: Record<string, THREE.IUniform>) {
    this.mat = makeAdditive(
      new THREE.ShaderMaterial({ uniforms, vertexShader: UV_VERT, fragmentShader: frag, side: THREE.DoubleSide }),
    );
    this.mesh = new THREE.Mesh(getUnitPlane(), this.mat);
    this.mesh.frustumCulled = false;
  }

  u(name: string): THREE.IUniform {
    return this.mat.uniforms[name];
  }

  dispose(): void {
    this.mat.dispose();
  }
}

class Ring {
  readonly sprite: ShaderSprite;
  private age = 0;

  constructor(
    parent: THREE.Object3D,
    at: THREE.Vector3,
    tone: FxTone,
    maxR: number,
    private readonly life: number,
    tilt: number,
    width: number,
    private readonly delay = 0,
    private readonly alpha = 1,
  ) {
    this.sprite = new ShaderSprite(RING_FRAG, {
      uProg: { value: 0 },
      uAlpha: { value: 0 },
      uWidth: { value: width },
      uColor: { value: toneColor(tone, 'base') },
      uHot: { value: toneColor(tone, 'hot') },
    });
    const m = this.sprite.mesh;
    m.position.copy(at);
    m.scale.set(maxR * 2, maxR * 2, 1);
    m.rotation.set(tilt, rand(-0.25, 0.25), rand(0, Math.PI));
    m.visible = false;
    parent.add(m);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age - this.delay;
    const m = this.sprite.mesh;
    if (t < 0) return true;
    const k = t / this.life;
    if (k >= 1) {
      m.visible = false;
      return false;
    }
    m.visible = true;
    this.sprite.u('uProg').value = 0.06 + 0.9 * easeOutQuart(k);
    this.sprite.u('uAlpha').value = this.alpha * Math.pow(1 - k, 1.4);
    return true;
  }
}

class Glow {
  readonly sprite: ShaderSprite;
  private age = 0;

  constructor(
    parent: THREE.Object3D,
    at: THREE.Vector3,
    tone: FxTone,
    private readonly size0: number,
    private readonly size1: number,
    private readonly life: number,
    private readonly alpha = 1,
    pow = 2.4,
    private readonly delay = 0,
  ) {
    this.sprite = new ShaderSprite(GLOW_FRAG, {
      uAlpha: { value: 0 },
      uPow: { value: pow },
      uColor: { value: toneColor(tone, 'base') },
      uHot: { value: toneColor(tone, 'hot') },
    });
    this.sprite.mesh.position.copy(at);
    this.sprite.mesh.visible = false;
    parent.add(this.sprite.mesh);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age - this.delay;
    const m = this.sprite.mesh;
    if (t < 0) return true;
    const k = t / this.life;
    if (k >= 1) {
      m.visible = false;
      return false;
    }
    m.visible = true;
    const s = this.size0 + (this.size1 - this.size0) * easeOutCubic(k);
    m.scale.set(s, s, 1);
    this.sprite.u('uAlpha').value = this.alpha * Math.min(1, k / 0.12) * Math.pow(1 - k, 1.6);
    return true;
  }
}

/* ------------------------------------------------------------------ */
/* Effects                                                             */
/* ------------------------------------------------------------------ */

class ImpactFx extends Fx {
  private rings: Ring[];
  private flash: Glow;
  private streaks: StreakBatch;
  private sparks: PointBatch;

  constructor(eng: Engine, at: FxPoint, tone: FxTone, scale: number) {
    super(eng);
    const u = eng.unit * scale;
    const c = eng.world(at, 10);
    this.rings = [
      new Ring(this.group, c, tone, 170 * u, 0.55, -1.05, 0.09),
      new Ring(this.group, c, 'white', 105 * u, 0.32, 0, 0.06, 0, 0.9),
      new Ring(this.group, c, tone, 240 * u, 0.7, -0.6, 0.05, 0.06, 0.55),
    ];
    for (const r of this.rings) this.own(r.sprite);
    this.flash = new Glow(this.group, c, tone, 80 * u, 260 * u, 0.24, 1.2, 2.2);
    this.own(this.flash.sprite);

    const boost = clamp(scale, 1, 2.6);
    if (scale > 1.25) {
      const extra = new Ring(this.group, c, 'white', 320 * u, 0.8, -1.25, 0.04, 0.1, 0.5);
      this.rings.push(extra);
      this.own(extra.sprite);
    }
    const nStreak = eng.n(Math.round(30 * boost));
    this.streaks = this.own(new StreakBatch(nStreak));
    this.group.add(this.streaks.mesh);
    const hot = toneColor(tone, 'hot');
    for (let i = 0; i < nStreak; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(600, 1500) * u;
      this.streaks.add({
        x: c.x + Math.cos(a) * 12 * u,
        y: c.y + Math.sin(a) * 12 * u,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp,
        life: rand(0.22, 0.48),
        len: rand(50, 95) * u,
        width: rand(2.5, 5.5) * u,
        c: i % 3 === 0 ? WHITE : hot,
        drag: 5,
        grav: 0,
      });
    }

    const nSpark = eng.n(Math.round(34 * boost));
    this.sparks = this.own(new PointBatch(eng, nSpark, 'add', 1.4, 0.8));
    this.group.add(this.sparks.obj);
    for (let i = 0; i < nSpark; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(150, 700) * u;
      this.sparks.add({
        x: c.x,
        y: c.y,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp + 120 * u,
        life: rand(0.35, 0.7),
        s0: rand(5, 11) * u,
        s1: 1,
        c0: hot,
        c1: toneColor(tone, 'base'),
        grav: -900 * u,
        drag: 2.2,
      });
    }
  }

  update(dt: number): boolean {
    this.age += dt;
    let alive = false;
    for (const r of this.rings) alive = r.update(dt) || alive;
    alive = this.flash.update(dt) || alive;
    this.streaks.step(dt);
    this.sparks.step(dt);
    return alive || this.streaks.count > 0 || this.sparks.count > 0;
  }
}

interface Body {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  rx: number;
  ry: number;
  rz: number;
  wx: number;
  wy: number;
  wz: number;
  sx: number;
  sy: number;
  sz: number;
  age: number;
  delay: number;
  life: number;
  hits: number;
}

interface BodyBounds {
  floorY?: number;
  minX?: number;
  maxX?: number;
  /** Max floor bounces before a body falls through */
  bounces: number;
  rest: [number, number];
}

function makeBody(p: Partial<Body> & Pick<Body, 'x' | 'y' | 'life'>): Body {
  return {
    z: 0,
    vx: 0,
    vy: 0,
    vz: 0,
    rx: Math.random() * Math.PI * 2,
    ry: Math.random() * Math.PI * 2,
    rz: Math.random() * Math.PI * 2,
    wx: 0,
    wy: 0,
    wz: 0,
    sx: 1,
    sy: 1,
    sz: 1,
    age: 0,
    delay: 0,
    hits: 0,
    ...p,
  };
}

/** Rigid tumbling bodies rendered with one InstancedMesh. */
class BodyBatch implements Disposable {
  readonly mesh: THREE.InstancedMesh;
  readonly bodies: Body[] = [];
  private readonly bounds: BodyBounds | null;

  constructor(
    geo: THREE.BufferGeometry,
    mat: THREE.Material | THREE.Material[],
    cap: number,
    private readonly grav: number,
    private readonly drag = 0,
    private readonly shrinkFrac = 0.3,
    floor: number | BodyBounds | null = null,
  ) {
    this.bounds = floor === null ? null : typeof floor === 'number' ? { floorY: floor, bounces: 1, rest: [0.35, 0.55] } : floor;
    this.mesh = new THREE.InstancedMesh(geo, mat, Math.max(1, cap));
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.mesh.count = 0;
  }

  /** Returns true while any body is alive. */
  step(dt: number): boolean {
    const { bodies, mesh } = this;
    let n = 0;
    let alive = false;
    for (const b of bodies) {
      b.age += dt;
      const t = b.age - b.delay;
      if (t < 0) {
        alive = true;
        continue;
      }
      if (t >= b.life) continue;
      alive = true;
      if (this.drag) {
        const d = Math.exp(-this.drag * dt);
        b.vx *= d;
        b.vy *= d;
        b.vz *= d;
      }
      b.vy += this.grav * dt;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      b.z += b.vz * dt;
      const bd = this.bounds;
      if (bd) {
        if (bd.floorY !== undefined && b.hits < bd.bounces && b.vy < 0 && b.y - b.sx < bd.floorY) {
          b.y = bd.floorY + b.sx;
          b.vy = -b.vy * rand(bd.rest[0], bd.rest[1]);
          b.vx *= 0.72;
          b.wx *= 0.6;
          b.wy *= 0.6;
          b.hits++;
        }
        if (bd.minX !== undefined && b.vx < 0 && b.x - b.sx < bd.minX) {
          b.x = bd.minX + b.sx;
          b.vx = -b.vx * 0.6;
          b.wz = -b.wz;
        }
        if (bd.maxX !== undefined && b.vx > 0 && b.x + b.sx > bd.maxX) {
          b.x = bd.maxX - b.sx;
          b.vx = -b.vx * 0.6;
          b.wz = -b.wz;
        }
      }
      b.rx += b.wx * dt;
      b.ry += b.wy * dt;
      b.rz += b.wz * dt;
      const k = t / b.life;
      const shrink = k > 1 - this.shrinkFrac ? 1 - (k - (1 - this.shrinkFrac)) / this.shrinkFrac : 1;
      const grow = Math.min(1, t / 0.06);
      const s = Math.max(0.0001, shrink * grow);
      _p.set(b.x, b.y, b.z);
      _q.setFromEuler(_e.set(b.rx, b.ry, b.rz));
      _s.set(b.sx * s, b.sy * s, b.sz * s);
      _m.compose(_p, _q, _s);
      mesh.setMatrixAt(n++, _m);
    }
    mesh.count = n;
    mesh.instanceMatrix.needsUpdate = true;
    return alive;
  }

  /** A random body currently on screen (for glints), or null. */
  pickLive(): Body | null {
    const { bodies } = this;
    if (!bodies.length) return null;
    for (let tries = 0; tries < 5; tries++) {
      const b = bodies[(Math.random() * bodies.length) | 0];
      const t = b.age - b.delay;
      if (t > 0.05 && t < b.life * 0.85) return b;
    }
    return null;
  }

  dispose(): void {
    this.mesh.dispose();
  }
}

/** Specular twinkles: bright point + optional 4-ray star. */
class Glints implements Disposable {
  readonly points: PointBatch;
  readonly rays: StreakBatch;

  constructor(
    eng: Engine,
    cap: number,
    private readonly u: number,
  ) {
    this.points = new PointBatch(eng, cap, 'add', 1.1, 1);
    this.rays = new StreakBatch(cap * 4);
  }

  attach(g: THREE.Object3D): void {
    g.add(this.points.obj, this.rays.mesh);
  }

  spark(x: number, y: number, big = false): void {
    const u = this.u;
    const k = big ? 1.7 : 1;
    this.points.add({
      x,
      y,
      z: 300,
      life: rand(0.14, 0.26) * k,
      s0: rand(14, 24) * u * k,
      s1: 2,
      c0: WHITE,
      c1: toneColor('gold', 'hot'),
    });
    if (big || Math.random() < 0.4) {
      const len = rand(14, 26) * u * k;
      const rot = Math.random() < 0.5 ? 0 : Math.PI / 4;
      for (let i = 0; i < 4; i++) {
        const a = rot + (i * Math.PI) / 2;
        this.rays.add({
          x: x + Math.cos(a) * len,
          y: y + Math.sin(a) * len,
          vx: Math.cos(a),
          vy: Math.sin(a),
          life: 0.2 * k,
          len,
          width: 3.2 * u * k,
          c: WHITE,
          drag: 0,
          grav: 0,
        });
      }
    }
  }

  get count(): number {
    return this.points.count + this.rays.count;
  }

  step(dt: number): void {
    this.points.step(dt);
    this.rays.step(dt);
  }

  dispose(): void {
    this.points.dispose();
    this.rays.dispose();
  }
}

class RevealBurstFx extends Fx {
  private ring: Ring;
  private flash: Glow;
  private debris: BodyBatch;
  private glints: PointBatch;

  constructor(eng: Engine, at: FxPoint, tone: FxTone) {
    super(eng);
    const u = eng.unit;
    const c = eng.world(at, 10);
    this.ring = new Ring(this.group, c, tone, 100 * u, 0.45, -1.1, 0.1);
    this.own(this.ring.sprite);
    this.flash = new Glow(this.group, c, tone, 60 * u, 170 * u, 0.2, 1, 2.6);
    this.own(this.flash.sprite);

    const n = eng.n(20);
    this.debris = this.own(new BodyBatch(getTetraGeometry(), getDebrisMaterial(tone), n, -1700 * u, 0.6, 0.35));
    this.group.add(this.debris.mesh);
    for (let i = 0; i < n; i++) {
      const s = rand(4, 9.5) * u;
      this.debris.bodies.push(
        makeBody({
          x: c.x + rand(-20, 20) * u,
          y: c.y + rand(-10, 10) * u,
          z: 40,
          vx: rand(-1, 1) * 420 * u,
          vy: rand(160, 680) * u,
          vz: rand(-200, 200),
          wx: rand(-14, 14),
          wy: rand(-14, 14),
          wz: rand(-10, 10),
          sx: s,
          sy: s * rand(0.6, 1.4),
          sz: s,
          life: rand(0.6, 0.95),
        }),
      );
    }

    const ng = eng.n(18);
    this.glints = this.own(new PointBatch(eng, ng, 'add', 1.2, 1));
    this.group.add(this.glints.obj);
    for (let i = 0; i < ng; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(80, 380) * u;
      this.glints.add({
        x: c.x + rand(-28, 28) * u,
        y: c.y + rand(-36, 36) * u,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp,
        life: rand(0.25, 0.6),
        s0: rand(8, 16) * u,
        s1: 1,
        c0: WHITE,
        c1: toneColor(tone, 'hot'),
        drag: 3,
      });
    }
  }

  update(dt: number): boolean {
    const a = this.ring.update(dt);
    const b = this.flash.update(dt);
    const c = this.debris.step(dt);
    this.glints.step(dt);
    return a || b || c || this.glints.count > 0;
  }
}

class CoinFountainFx extends Fx {
  private coins: BodyBatch;
  private sparkles: PointBatch;
  private glints: Glints;
  private flash: Glow;
  private rings: Ring[];
  private c: THREE.Vector3;
  private spawnLeft: number;
  private spawnRate: number;
  private spawnAcc = 0;
  private glintAcc = 0;
  private u: number;

  constructor(eng: Engine, at: FxPoint, private readonly intensity: 1 | 2 | 3) {
    super(eng);
    const u = (this.u = eng.unit);
    const c = (this.c = eng.world(at, 0));
    const total = eng.n([60, 150, 320][intensity - 1]);
    this.coins = this.own(
      new BodyBatch(getCoinGeometry(), getCoinMaterial(), total, -2100 * u, 0, 0.16, {
        floorY: -eng.height,
        minX: 0,
        maxX: eng.width,
        bounces: intensity + 1,
        rest: [0.3, 0.55],
      }),
    );
    this.group.add(this.coins.mesh);
    const wave1 = Math.max(1, Math.round(total * 0.65));
    const spread = 300 + intensity * 170;
    const sizeK = [1, 1.12, 1.28][intensity - 1];
    for (let i = 0; i < total; i++) {
      const second = i >= wave1;
      const k = second ? (i - wave1) / Math.max(1, total - wave1) : i / wave1;
      const r = rand(11, 17) * u * sizeK;
      this.coins.bodies.push(
        makeBody({
          x: c.x + rand(-16, 16) * u,
          y: c.y,
          z: rand(-60, 200),
          vx: rand(-1, 1) * spread * u * (second ? 1.25 : 1),
          vy: rand(780, 1150 + intensity * 230) * u * (second ? 0.88 : 1),
          vz: rand(-300, 300),
          wx: rand(-18, 18),
          wy: rand(-12, 12),
          wz: rand(-5, 5),
          sx: r,
          sy: r,
          sz: r,
          delay: second ? 0.42 + k * 0.3 : k * (0.2 + 0.12 * intensity),
          life: rand(2.0, 2.6 + 0.3 * intensity),
        }),
      );
    }

    this.spawnLeft = eng.n(60 * intensity);
    this.spawnRate = this.spawnLeft / 0.75;
    this.sparkles = this.own(new PointBatch(eng, this.spawnLeft, 'add', 1.5, 0.9));
    this.group.add(this.sparkles.obj);
    this.glints = this.own(new Glints(eng, eng.n(40 + 30 * intensity), u));
    this.glints.attach(this.group);

    const top = eng.world(at, 20);
    this.flash = new Glow(this.group, top, 'gold', 100 * u, (240 + intensity * 110) * u, 0.34, 1.2, 2.2);
    this.own(this.flash.sprite);
    this.rings = [
      new Ring(this.group, top, 'gold', (180 + intensity * 70) * u, 0.6, -1.15, 0.08),
      new Ring(this.group, top, 'white', (140 + intensity * 50) * u, 0.5, -1.2, 0.06, 0.42, 0.7),
    ];
    for (const r of this.rings) this.own(r.sprite);
  }

  update(dt: number): boolean {
    this.age += dt;
    const u = this.u;
    if (this.spawnLeft > 0) {
      this.spawnAcc += this.spawnRate * dt;
      while (this.spawnAcc >= 1 && this.spawnLeft > 0) {
        this.spawnAcc -= 1;
        this.spawnLeft--;
        this.sparkles.add({
          x: this.c.x + rand(-30, 30) * u,
          y: this.c.y + rand(-10, 10) * u,
          z: 50,
          vx: rand(-1, 1) * (180 + this.intensity * 110) * u,
          vy: rand(220, 1000) * u,
          life: rand(0.6, 1.3),
          s0: rand(5, 13) * u,
          s1: 1.5,
          c0: toneColor('gold', 'hot'),
          c1: toneColor('gold', 'base'),
          grav: -650 * u,
          drag: 1.4,
          sway: rand(0, 10) * u,
          swayF: rand(6, 14),
        });
      }
    }
    this.glintAcc += dt * (16 + this.intensity * 18) * this.eng.q;
    while (this.glintAcc >= 1) {
      this.glintAcc -= 1;
      const b = this.coins.pickLive();
      if (b) this.glints.spark(b.x, b.y, Math.random() < 0.12);
    }
    const a = this.coins.step(dt);
    this.sparkles.step(dt);
    this.glints.step(dt);
    let fx = this.flash.update(dt);
    for (const r of this.rings) fx = r.update(dt) || fx;
    return a || fx || this.spawnLeft > 0 || this.sparkles.count > 0 || this.glints.count > 0;
  }
}

class WinAuraFx extends Fx {
  private rays: ShaderSprite[];
  private core: ShaderSprite;
  private embers: PointBatch;
  private c: THREE.Vector3;
  private R: number;
  private emberRate: number;
  private emberAcc = 0;
  private tone: FxTone;

  constructor(eng: Engine, at: FxPoint, tone: FxTone, private readonly duration: number) {
    super(eng);
    this.tone = tone;
    const u = eng.unit;
    this.c = eng.world(at, -20);
    this.R = 270 * u * clamp(1 + (duration - 2.4) * 0.18, 1, 1.6);
    const mk = (count: number, size: number, tilt: number, z: number) => {
      const s = new ShaderSprite(RAYS_FRAG, {
        uTime: { value: rand(0, 10) },
        uAlpha: { value: 0 },
        uCount: { value: count },
        uColor: { value: toneColor(tone, 'base') },
        uHot: { value: toneColor(tone, 'hot') },
      });
      s.mesh.position.set(this.c.x, this.c.y, this.c.z + z);
      s.mesh.scale.set(size, size, 1);
      s.mesh.rotation.x = tilt;
      this.group.add(s.mesh);
      return this.own(s);
    };
    this.rays = [mk(14, this.R * 2, 0, 0), mk(10, this.R * 2.5, -1.1, -10)];
    this.core = this.own(
      new ShaderSprite(GLOW_FRAG, {
        uAlpha: { value: 0 },
        uPow: { value: 2.0 },
        uColor: { value: toneColor(tone, 'base') },
        uHot: { value: toneColor(tone, 'hot') },
      }),
    );
    this.core.mesh.position.copy(this.c);
    this.core.mesh.scale.set(this.R * 0.9, this.R * 0.9, 1);
    this.group.add(this.core.mesh);

    const cap = eng.n(Math.round(70 * duration));
    this.emberRate = cap / Math.max(0.5, duration - 0.5);
    this.embers = this.own(new PointBatch(eng, cap, 'add', 1.5, 0.7));
    this.group.add(this.embers.obj);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age;
    const d = this.duration;
    const env = Math.min(1, t / 0.25) * (t > d - 0.6 ? clamp01((d - t) / 0.6) : 1);
    this.rays[0].u('uTime').value += dt * 1.0;
    this.rays[0].u('uAlpha').value = env * 0.95;
    this.rays[0].mesh.rotation.z += dt * 0.35;
    this.rays[1].u('uTime').value -= dt * 0.7;
    this.rays[1].u('uAlpha').value = env * 0.6;
    this.rays[1].mesh.rotation.z -= dt * 0.22;
    const pulse = 1 + Math.sin(t * 7) * 0.08;
    this.core.mesh.scale.set(this.R * 0.9 * pulse, this.R * 0.9 * pulse, 1);
    this.core.u('uAlpha').value = env * 0.8;

    const u = this.eng.unit;
    if (t < d - 0.5) {
      this.emberAcc += this.emberRate * dt;
      while (this.emberAcc >= 1) {
        this.emberAcc -= 1;
        const a = Math.random() * Math.PI * 2;
        const r = Math.sqrt(Math.random()) * this.R * 0.55;
        this.embers.add({
          x: this.c.x + Math.cos(a) * r,
          y: this.c.y + Math.sin(a) * r * 0.45 - 20 * u,
          z: 30,
          vx: rand(-20, 20) * u,
          vy: rand(90, 240) * u,
          life: rand(0.9, 1.6),
          s0: rand(4, 9) * u,
          s1: 1,
          c0: toneColor(this.tone, 'hot'),
          c1: toneColor(this.tone, 'base'),
          sway: rand(4, 16) * u,
          swayF: rand(2, 5),
        });
      }
    }
    this.embers.step(dt);
    return t < d || this.embers.count > 0;
  }
}

interface Spiral {
  theta: number;
  w: number;
  r: number;
  y0: number;
  vy: number;
  size: number;
  spin: number;
  age: number;
  life: number;
  hot: boolean;
}

class MenacingFx extends Fx {
  private flames: PointBatch;
  private murk: PointBatch;
  private shapes: THREE.InstancedMesh;
  private shapeMat: THREE.MeshBasicMaterial;
  private spirals: Spiral[] = [];
  private c: THREE.Vector3;
  private flameRate: number;
  private murkRate: number;
  private shapeRate: number;
  private accF = 0;
  private accM = 0;
  private accS = 0;
  private shapeCap: number;

  constructor(eng: Engine, at: FxPoint, private readonly duration: number) {
    super(eng);
    this.c = eng.world(at, 0);
    const active = Math.max(0.4, duration - 0.4);
    const fCap = eng.n(Math.round(160 * active));
    this.flameRate = fCap / active;
    const mCap = eng.n(Math.round(30 * active));
    this.murkRate = mCap / active;
    this.shapeCap = eng.n(Math.round(12 * active)) + 2;
    this.shapeRate = (this.shapeCap - 2) / active;

    this.murk = this.own(new PointBatch(eng, mCap, 'normal', 1.2, 0));
    this.group.add(this.murk.obj);
    this.flames = this.own(new PointBatch(eng, fCap, 'add', 1.3, 0.5));
    this.group.add(this.flames.obj);

    this.shapeMat = makeAdditive(new THREE.MeshBasicMaterial({ color: '#ffffff', side: THREE.DoubleSide }));
    this.own(this.shapeMat);
    this.shapes = new THREE.InstancedMesh(getDiamondGeometry(), this.shapeMat, this.shapeCap);
    this.shapes.frustumCulled = false;
    this.shapes.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.shapes.setColorAt(0, WHITE);
    this.shapes.count = 0;
    this.own(this.shapes);
    this.group.add(this.shapes);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age;
    const u = this.eng.unit;
    const { c } = this;
    const emitting = t < this.duration - 0.4;
    const rx = 95 * u;
    const ry = 40 * u;
    const magentaHot = toneColor('magenta', 'hot');
    const magenta = toneColor('magenta', 'base');
    const purple = toneColor('purple', 'base');

    if (emitting) {
      this.accF += this.flameRate * dt;
      while (this.accF >= 1) {
        this.accF -= 1;
        const a = Math.random() * Math.PI * 2;
        const ex = Math.cos(a) * rx * rand(0.5, 1.05);
        const ey = Math.sin(a) * ry - 15 * u;
        this.flames.add({
          x: c.x + ex,
          y: c.y + ey,
          vx: -ex * 0.4,
          vy: rand(100, 230) * u,
          life: rand(0.55, 1.1),
          s0: rand(16, 32) * u,
          s1: 3 * u,
          c0: Math.random() < 0.3 ? magentaHot : magenta,
          c1: purple,
          a0: 0.8,
          sway: rand(8, 28) * u,
          swayF: rand(3, 7),
        });
      }
      this.accM += this.murkRate * dt;
      while (this.accM >= 1) {
        this.accM -= 1;
        this.murk.add({
          x: c.x + rand(-1, 1) * rx,
          y: c.y + rand(-0.5, 0.5) * ry,
          vy: rand(30, 80) * u,
          life: rand(1.0, 1.6),
          s0: rand(40, 60) * u,
          s1: rand(90, 130) * u,
          c0: new THREE.Color('#2a0845'),
          c1: new THREE.Color('#12021f'),
          a0: 0.32,
          sway: 10 * u,
          swayF: 1.5,
        });
      }
      this.accS += this.shapeRate * dt;
      while (this.accS >= 1 && this.spirals.length < this.shapeCap) {
        this.accS -= 1;
        this.spirals.push({
          theta: Math.random() * Math.PI * 2,
          w: rand(1.6, 3.2) * (Math.random() < 0.5 ? -1 : 1),
          r: rand(60, 115) * u,
          y0: c.y + rand(-30, 10) * u,
          vy: rand(70, 140) * u,
          size: rand(7, 14) * u,
          spin: rand(-6, 6),
          age: 0,
          life: rand(1.1, 1.7),
          hot: Math.random() < 0.4,
        });
      }
    }

    // spiral glyph-free shapes
    let n = 0;
    for (let i = 0; i < this.spirals.length; ) {
      const s = this.spirals[i];
      s.age += dt;
      if (s.age >= s.life) {
        this.spirals[i] = this.spirals[this.spirals.length - 1];
        this.spirals.pop();
        continue;
      }
      const k = s.age / s.life;
      const th = s.theta + s.w * s.age;
      const z = Math.sin(th) * s.r;
      const persp = 1 + z / (s.r * 3.2);
      const r = s.r * (1 - k * 0.35);
      _p.set(c.x + Math.cos(th) * r, s.y0 + s.vy * s.age, z + 40);
      _q.setFromEuler(_e.set(0, th, s.spin * s.age));
      const sc = s.size * persp * (k < 0.15 ? k / 0.15 : 1);
      _s.set(sc, sc, sc);
      _m.compose(_p, _q, _s);
      this.shapes.setMatrixAt(n, _m);
      const depthDim = z < 0 ? 0.45 : 1;
      _c.copy(s.hot ? magentaHot : purple).multiplyScalar(Math.pow(1 - k, 1.2) * depthDim * 1.4);
      this.shapes.setColorAt(n, _c);
      n++;
      i++;
    }
    this.shapes.count = n;
    this.shapes.instanceMatrix.needsUpdate = true;
    if (this.shapes.instanceColor) this.shapes.instanceColor.needsUpdate = true;

    this.flames.step(dt);
    this.murk.step(dt);
    return emitting || this.flames.count > 0 || this.murk.count > 0 || this.spirals.length > 0;
  }
}

class ShatterFx extends Fx {
  private shards: BodyBatch;
  private smoke: PointBatch;
  private flash: Glow;
  private ring: Ring;

  constructor(eng: Engine, at: FxPoint, tone: FxTone) {
    super(eng);
    const u = eng.unit;
    const c = eng.world(at, 0);
    const n = eng.n(44);
    this.shards = this.own(new BodyBatch(getShardGeometry(), getShardMaterial(tone), n, -1800 * u, 1.1, 0.25));
    this.group.add(this.shards.mesh);
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(250, 950) * u;
      const s = rand(10, 30) * u;
      this.shards.bodies.push(
        makeBody({
          x: c.x + Math.cos(a) * rand(0, 30) * u,
          y: c.y + Math.sin(a) * rand(0, 30) * u,
          z: rand(0, 120),
          vx: Math.cos(a) * sp,
          vy: Math.sin(a) * sp + 260 * u,
          vz: rand(-400, 400),
          wx: rand(-12, 12),
          wy: rand(-12, 12),
          wz: rand(-8, 8),
          sx: s * rand(0.6, 1.4),
          sy: s * rand(0.6, 1.4),
          sz: s,
          life: rand(1.0, 1.4),
        }),
      );
    }
    const ns = eng.n(28);
    this.smoke = this.own(new PointBatch(eng, ns, 'normal', 1.1, 0));
    this.group.add(this.smoke.obj);
    for (let i = 0; i < ns; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(40, 150) * u;
      this.smoke.add({
        x: c.x + rand(-20, 20) * u,
        y: c.y + rand(-20, 20) * u,
        z: -10,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp + 40 * u,
        life: rand(1.0, 1.4),
        s0: rand(30, 50) * u,
        s1: rand(120, 170) * u,
        c0: new THREE.Color('#5b5363'),
        c1: new THREE.Color('#231e2a'),
        a0: 0.45,
        drag: 1.5,
      });
    }
    this.flash = new Glow(this.group, eng.world(at, 20), tone, 70 * u, 230 * u, 0.22, 0.9, 2.4);
    this.own(this.flash.sprite);
    this.ring = new Ring(this.group, eng.world(at, 20), tone, 150 * u, 0.5, -1.0, 0.07, 0, 0.8);
    this.own(this.ring.sprite);
  }

  update(dt: number): boolean {
    const a = this.shards.step(dt);
    this.smoke.step(dt);
    const b = this.flash.update(dt);
    const c = this.ring.update(dt);
    return a || b || c || this.smoke.count > 0;
  }
}

interface Flight {
  sx: number;
  sy: number;
  cx: number;
  cy: number;
  ex: number;
  ey: number;
  delay: number;
  dur: number;
  spin: number;
  rz0: number;
  rzEnd: number;
  tumble: number;
  lift: number;
}

class ChipsFlyFx extends Fx {
  private chips: THREE.InstancedMesh;
  private flights: Flight[] = [];
  private readonly r: number;
  private readonly total: number;

  constructor(eng: Engine, from: FxPoint, to: FxPoint, count: number, tone: FxTone) {
    super(eng);
    const u = eng.unit;
    this.r = 11 * u;
    const a = eng.world(from, 0);
    const b = eng.world(to, 0);
    const n = Math.max(1, Math.min(24, count));
    this.chips = new THREE.InstancedMesh(getChipGeometry(), getChipMaterials(tone), n);
    this.chips.frustumCulled = false;
    this.chips.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.chips.count = 0;
    this.own(this.chips);
    this.group.add(this.chips);
    const dist = Math.hypot(b.x - a.x, b.y - a.y);
    for (let i = 0; i < n; i++) {
      const sx = a.x + rand(-8, 8) * u;
      const sy = a.y + rand(-8, 8) * u;
      const ex = b.x + rand(-6, 6) * u;
      const ey = b.y + i * 2.6 * u;
      this.flights.push({
        sx,
        sy,
        ex,
        ey,
        cx: (sx + ex) / 2 + rand(-20, 20) * u,
        cy: (sy + ey) / 2 + dist * 0.32 + 40 * u,
        delay: i * 0.035,
        dur: 0.42,
        spin: rand(1, 2) * Math.PI * 2 * (Math.random() < 0.5 ? -1 : 1),
        rz0: Math.random() * Math.PI * 2,
        rzEnd: rand(-0.3, 0.3),
        tumble: rand(1, 2) * Math.PI * 2,
        lift: rand(150, 260),
      });
    }
    this.total = (n - 1) * 0.035 + 0.42 + 0.22;
  }

  update(dt: number): boolean {
    this.age += dt;
    const u = this.eng.unit;
    let n = 0;
    for (const f of this.flights) {
      const t = this.age - f.delay;
      if (t < 0) continue;
      let x: number;
      let y: number;
      let z: number;
      let rx: number;
      let rz: number;
      let s = this.r;
      if (t < f.dur) {
        const k = t / f.dur;
        const e = easeInOutSine(k) * 0.4 + easeOutCubic(k) * 0.6;
        const ie = 1 - e;
        x = ie * ie * f.sx + 2 * ie * e * f.cx + e * e * f.ex;
        y = ie * ie * f.sy + 2 * ie * e * f.cy + e * e * f.ey;
        z = Math.sin(Math.PI * e) * f.lift;
        s *= 1 + 0.35 * Math.sin(Math.PI * e);
        rx = -0.6 + f.tumble * (1 - e);
        rz = f.rzEnd + f.spin * (1 - e);
      } else {
        const lt = t - f.dur;
        if (lt > 0.2) continue;
        x = f.ex;
        y = f.ey + Math.sin(Math.PI * clamp01(lt / 0.09)) * 5 * u;
        z = 0;
        rx = -0.6;
        rz = f.rzEnd;
        if (lt > 0.1) s *= Math.max(0.0001, 1 - (lt - 0.1) / 0.1);
      }
      _p.set(x, y, z + 50);
      _q.setFromEuler(_e.set(rx, 0, rz));
      _s.set(s, s, s);
      _m.compose(_p, _q, _s);
      this.chips.setMatrixAt(n++, _m);
    }
    this.chips.count = n;
    this.chips.instanceMatrix.needsUpdate = true;
    return this.age < this.total;
  }
}

interface CardFlight extends Flight {
  mesh: THREE.Mesh;
  mats: THREE.MeshStandardMaterial[];
  ry: number;
  landed: boolean;
}

class DealCardsFx extends Fx {
  private cards: CardFlight[] = [];
  private puffs: PointBatch;
  private readonly cardW: number;
  private readonly total: number;

  constructor(eng: Engine, from: FxPoint, targets: FxPoint[], stagger: number, cardW?: number) {
    super(eng);
    this.cardW = cardW ?? clamp(Math.min(eng.width, eng.height) * 0.07, 30, 58);
    const a = eng.world(from, 0);
    const [backBase, edgeBase] = getCardMaterials();
    const list = targets.slice(0, 24);
    list.forEach((tp, i) => {
      const b = eng.world(tp, 0);
      const back = backBase.clone();
      const edge = edgeBase.clone();
      back.transparent = edge.transparent = true;
      this.own(back);
      this.own(edge);
      const mesh = new THREE.Mesh(getCardGeometry(), [back, edge]);
      mesh.frustumCulled = false;
      mesh.visible = false;
      mesh.renderOrder = 2 + i;
      this.group.add(mesh);
      const dist = Math.hypot(b.x - a.x, b.y - a.y);
      const dir = Math.random() < 0.5 ? -1 : 1;
      this.cards.push({
        mesh,
        mats: [back, edge],
        sx: a.x,
        sy: a.y,
        ex: b.x,
        ey: b.y,
        cx: (a.x + b.x) / 2,
        cy: (a.y + b.y) / 2 + dist * 0.22 + 30,
        delay: i * stagger,
        dur: 0.42,
        spin: rand(1.5, 2.5) * Math.PI * 2 * dir,
        rz0: 0,
        rzEnd: rand(-0.12, 0.12),
        tumble: -1.2,
        lift: rand(180, 280),
        ry: 0.7 * dir,
        landed: false,
      });
    });
    this.total = Math.max(0, list.length - 1) * stagger + 0.42 + 0.14 + 0.2;
    this.puffs = this.own(new PointBatch(eng, eng.n(list.length * 5) + 1, 'add', 1.6, 0.4));
    this.group.add(this.puffs.obj);
  }

  update(dt: number): boolean {
    this.age += dt;
    const W = this.cardW;
    const u = this.eng.unit;
    for (const c of this.cards) {
      const t = this.age - c.delay;
      const m = c.mesh;
      if (t < 0) continue;
      m.visible = true;
      if (t < c.dur) {
        const k = t / c.dur;
        const e = easeOutCubic(k);
        const ie = 1 - e;
        const x = ie * ie * c.sx + 2 * ie * e * c.cx + e * e * c.ex;
        const y = ie * ie * c.sy + 2 * ie * e * c.cy + e * e * c.ey;
        const bump = Math.sin(Math.PI * e);
        m.position.set(x, y, 100 + bump * c.lift);
        const s = W * (1 + 0.28 * bump);
        m.scale.set(s, s, s);
        m.rotation.set(c.tumble * ie, c.ry * ie, c.rzEnd + c.spin * ie);
      } else {
        if (!c.landed) {
          c.landed = true;
          const n = Math.max(1, Math.round(5 * this.eng.q));
          for (let i = 0; i < n; i++) {
            const a = Math.random() * Math.PI * 2;
            this.puffs.add({
              x: c.ex + Math.cos(a) * W * 0.4,
              y: c.ey + Math.sin(a) * W * 0.5,
              z: 120,
              vx: Math.cos(a) * 90 * u,
              vy: Math.sin(a) * 90 * u,
              life: 0.3,
              s0: 10 * u,
              s1: 2,
              c0: toneColor('gold', 'hot'),
              a0: 0.7,
              drag: 4,
            });
          }
        }
        m.position.set(c.ex, c.ey, 100);
        m.scale.set(W, W, W);
        m.rotation.set(0, 0, c.rzEnd);
        const ft = t - c.dur - 0.14;
        const op = ft > 0 ? clamp01(1 - ft / 0.2) : 1;
        for (const mat of c.mats) mat.opacity = op;
        if (op <= 0) m.visible = false;
      }
    }
    this.puffs.step(dt);
    return this.age < this.total || this.puffs.count > 0;
  }
}

/* ---------- exaggerated chip storm ---------- */

interface StormChip {
  p0x: number;
  p0y: number;
  p1x: number;
  p1y: number;
  p2x: number;
  p2y: number;
  p3x: number;
  p3y: number;
  delay: number;
  dur: number;
  spin: number;
  tumble: number;
  lift: number;
  rzEnd: number;
  mesh: number;
  landed: boolean;
  px: number;
  py: number;
}

/** Chip lying flat on the felt with its top face tilted toward the camera. */
const CHIP_FLAT = Math.PI / 2 + 0.38;

const bez = (a: number, b: number, c: number, d: number, t: number) => {
  const it = 1 - t;
  return it * it * it * a + 3 * it * it * t * b + 3 * it * t * t * c + t * t * t * d;
};

class ChipStormFx extends Fx {
  private meshes: THREE.InstancedMesh[] = [];
  private counts: number[] = [];
  private chips: StormChip[] = [];
  private streaks: StreakBatch;
  private puffs: PointBatch;
  private glow: Glow;
  private ring: Ring;
  private readonly r: number;
  private readonly holdEnd: number;
  private readonly hot: THREE.Color;

  constructor(eng: Engine, from: FxPoint, to: FxPoint, count: number, tone: FxTone, intensity: 1 | 2 | 3) {
    super(eng);
    const u = eng.unit;
    this.r = 11 * u * (intensity === 3 ? 1.12 : 1);
    this.hot = toneColor(tone, 'hot');
    const a = eng.world(from, 0);
    const b = eng.world(to, 0);
    const raw = intensity === 1 ? clamp(count, 8, 20) : intensity === 2 ? clamp(count * 2, 24, 40) : clamp(count * 3, 40, 60);
    const n = eng.n(raw);
    const palette: FxTone[] = tone === 'gold' ? ['gold', 'red', 'cyan', 'purple'] : [tone, 'gold'];
    const tones = palette.slice(0, intensity === 1 ? 1 : palette.length);
    for (const t of tones) {
      const m = new THREE.InstancedMesh(getChipGeometry(), getChipMaterials(t), n);
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      m.count = 0;
      this.own(m);
      this.group.add(m);
      this.meshes.push(m);
      this.counts.push(0);
    }
    const dist = Math.hypot(b.x - a.x, b.y - a.y);
    const piles = intensity;
    const stagger = Math.min(0.5, n * 0.012) / Math.max(1, n);
    let maxEnd = 0;
    let firstLand = Infinity;
    for (let i = 0; i < n; i++) {
      const ang = rand(0, Math.PI * 2);
      const sc = rand(40, 120) * u * (0.6 + 0.3 * intensity);
      const pile = i % piles;
      const h = Math.floor(i / piles);
      const p0x = a.x + rand(-10, 10) * u;
      const p0y = a.y + rand(-10, 10) * u;
      const p3x = b.x + (pile - (piles - 1) / 2) * this.r * 2.3 + rand(-2, 2) * u;
      const p3y = b.y + h * this.r * 0.22;
      const delay = i * stagger;
      const dur = rand(0.5, 0.64);
      maxEnd = Math.max(maxEnd, delay + dur);
      firstLand = Math.min(firstLand, delay + dur);
      this.chips.push({
        p0x,
        p0y,
        p1x: p0x + Math.cos(ang) * sc,
        p1y: p0y + Math.abs(Math.sin(ang)) * sc * 0.8 + 50 * u,
        p2x: p3x + rand(-0.25, 0.25) * dist,
        p2y: p3y + dist * 0.35 + 70 * u,
        p3x,
        p3y,
        delay,
        dur,
        spin: rand(1.5, 3) * Math.PI * 2 * (Math.random() < 0.5 ? -1 : 1),
        tumble: rand(1, 2.5) * Math.PI * 2,
        lift: rand(150, 320),
        rzEnd: rand(-0.3, 0.3),
        mesh: i % tones.length,
        landed: false,
        px: p0x,
        py: p0y,
      });
    }
    this.holdEnd = maxEnd + 0.35;
    this.streaks = this.own(new StreakBatch(eng.n(n * 5)));
    this.group.add(this.streaks.mesh);
    this.puffs = this.own(new PointBatch(eng, eng.n(n * 3) + 4, 'add', 1.5, 0.8));
    this.group.add(this.puffs.obj);
    const land = eng.world(to, 30);
    this.glow = new Glow(this.group, land, tone, 60 * u, (150 + intensity * 70) * u, 0.5, 0.9, 2.2, firstLand);
    this.own(this.glow.sprite);
    this.ring = new Ring(this.group, land, tone, (110 + 45 * intensity) * u, 0.55, -1.15, 0.08, firstLand);
    this.own(this.ring.sprite);
  }

  update(dt: number): boolean {
    this.age += dt;
    const u = this.eng.unit;
    const counts = this.counts;
    counts.fill(0);
    for (const c of this.chips) {
      const t = this.age - c.delay;
      if (t < 0) continue;
      let x: number;
      let y: number;
      let z: number;
      let rx: number;
      let rz: number;
      let s = this.r;
      if (t < c.dur) {
        const e = easeInOutSine(t / c.dur);
        x = bez(c.p0x, c.p1x, c.p2x, c.p3x, e);
        y = bez(c.p0y, c.p1y, c.p2y, c.p3y, e);
        const bump = Math.sin(Math.PI * e);
        z = bump * c.lift;
        s *= 1 + 0.45 * bump;
        rx = CHIP_FLAT + c.tumble * (1 - e);
        rz = c.rzEnd + c.spin * (1 - e);
        if (dt > 0) {
          const vx = (x - c.px) / dt;
          const vy = (y - c.py) / dt;
          const sp = Math.hypot(vx, vy);
          if (sp > 260 * u && Math.random() < 0.55 * this.eng.q) {
            this.streaks.add({
              x,
              y,
              vx: vx * 0.2,
              vy: vy * 0.2,
              life: 0.16,
              len: clamp(sp * 0.06, 14 * u, 80 * u),
              width: 4.5 * u,
              c: this.hot,
              drag: 6,
              grav: 0,
            });
          }
        }
      } else {
        const lt = t - c.dur;
        if (!c.landed) {
          c.landed = true;
          const k = Math.max(1, Math.round(3 * this.eng.q));
          for (let i = 0; i < k; i++) {
            const a = rand(Math.PI * 0.1, Math.PI * 0.9);
            const sp = rand(120, 360) * u;
            this.puffs.add({
              x: c.p3x,
              y: c.p3y,
              z: 200,
              vx: Math.cos(a) * sp * (Math.random() < 0.5 ? -1 : 1),
              vy: Math.sin(a) * sp,
              life: rand(0.25, 0.45),
              s0: rand(6, 12) * u,
              s1: 1,
              c0: WHITE,
              c1: this.hot,
              grav: -900 * u,
              drag: 2,
            });
          }
        }
        x = c.p3x;
        y = c.p3y + Math.abs(Math.sin((lt * Math.PI) / 0.09)) * 7 * u * Math.exp(-lt * 12);
        z = 0;
        rx = CHIP_FLAT + Math.sin(lt * 38) * 0.22 * Math.exp(-lt * 9);
        rz = c.rzEnd;
        if (this.age > this.holdEnd) s *= Math.max(0.0001, 1 - (this.age - this.holdEnd) / 0.22);
      }
      c.px = x;
      c.py = y;
      _p.set(x, y, z + 50);
      _q.setFromEuler(_e.set(rx, 0, rz));
      _s.set(s, s, s);
      _m.compose(_p, _q, _s);
      this.meshes[c.mesh].setMatrixAt(counts[c.mesh]++, _m);
    }
    this.meshes.forEach((m, i) => {
      m.count = counts[i];
      m.instanceMatrix.needsUpdate = true;
    });
    this.streaks.step(dt);
    this.puffs.step(dt);
    const g = this.glow.update(dt);
    const r = this.ring.update(dt);
    return this.age < this.holdEnd + 0.22 || g || r || this.streaks.count > 0 || this.puffs.count > 0;
  }
}

/* ---------- fluttering banknotes ---------- */

interface Bill {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  rx: number;
  ry: number;
  rz: number;
  wz: number;
  tilt: number;
  fA: number;
  fF: number;
  phase: number;
  side: number;
  size: number;
  age: number;
  delay: number;
  life: number;
  landed: boolean;
  landRx: number;
}

class BillBatch implements Disposable {
  readonly mesh: THREE.InstancedMesh;
  private readonly bills: Bill[] = [];
  private readonly bins = new Map<number, number>();
  private readonly binW: number;
  private readonly maxPile: number;

  constructor(
    eng: Engine,
    cap: number,
    private readonly floorY: number,
    private readonly grav: number,
  ) {
    this.mesh = new THREE.InstancedMesh(getBillGeometry(), getBillMaterial(), Math.max(1, cap));
    this.mesh.frustumCulled = false;
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.mesh.count = 0;
    this.binW = 42 * eng.unit;
    this.maxPile = 70 * eng.unit;
  }

  add(p: Partial<Bill> & Pick<Bill, 'x' | 'y' | 'size' | 'life'>): void {
    this.bills.push({
      z: rand(40, 240),
      vx: 0,
      vy: 0,
      rx: rand(0, Math.PI * 2),
      ry: 0,
      rz: rand(-Math.PI, Math.PI),
      wz: rand(-1.6, 1.6),
      tilt: rand(-0.4, 0.4),
      fA: rand(0.8, 1.5),
      fF: rand(4, 8.5),
      phase: rand(0, Math.PI * 2),
      side: rand(60, 170),
      age: 0,
      delay: 0,
      landed: false,
      landRx: 0,
      ...p,
    });
  }

  step(dt: number): boolean {
    let n = 0;
    let alive = false;
    const { mesh } = this;
    for (const b of this.bills) {
      b.age += dt;
      const t = b.age - b.delay;
      if (t < 0) {
        alive = true;
        continue;
      }
      if (t >= b.life) continue;
      alive = true;
      if (!b.landed) {
        // face-on bills catch more air than edge-on ones
        const face = Math.abs(Math.cos(b.rx));
        const d = Math.exp(-(1.0 + 2.4 * face) * dt);
        b.vx *= d;
        b.vy = b.vy * d + this.grav * dt;
        b.vx += Math.sin(b.phase + t * b.fF * 0.5) * b.side * dt;
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.rx = b.tilt + Math.sin(b.phase + t * b.fF) * b.fA;
        b.ry = Math.sin(b.phase * 1.3 + t * b.fF * 0.7) * 0.5;
        b.rz += b.wz * dt;
        const bin = Math.floor(b.x / this.binW);
        const h = this.bins.get(bin) ?? 0;
        if (b.vy < 0 && b.y - b.size * 0.16 <= this.floorY + h) {
          b.landed = true;
          b.y = this.floorY + h + b.size * 0.08;
          this.bins.set(bin, Math.min(this.maxPile, h + b.size * 0.07));
          b.vy = 0;
          b.vx *= 0.35;
          b.landRx = rand(1.0, 1.35) * (Math.random() < 0.5 ? -1 : 1);
        }
      } else {
        b.vx *= Math.exp(-5 * dt);
        b.x += b.vx * dt;
        b.rx += (b.landRx - b.rx) * Math.min(1, dt * 10);
        b.ry *= Math.exp(-8 * dt);
      }
      const k = t / b.life;
      const shrink = k > 0.86 ? 1 - (k - 0.86) / 0.14 : 1;
      const grow = Math.min(1, t / 0.08);
      const sc = Math.max(0.0001, b.size * shrink * grow);
      _p.set(b.x, b.y, b.z);
      _q.setFromEuler(_e.set(b.rx, b.ry, b.rz));
      _s.set(sc, sc, sc);
      _m.compose(_p, _q, _s);
      mesh.setMatrixAt(n++, _m);
    }
    mesh.count = n;
    mesh.instanceMatrix.needsUpdate = true;
    return alive;
  }

  dispose(): void {
    this.mesh.dispose();
  }
}

/* ---------- full-screen money rain ---------- */

class MoneyRainFx extends Fx {
  private bills: BillBatch;
  private coins: BodyBatch;
  private glints: Glints;
  private glitter: PointBatch;
  private glintAcc = 0;
  private glitterAcc = 0;
  private readonly glitterRate: number;

  constructor(eng: Engine, private readonly intensity: 1 | 2 | 3, private readonly duration: number) {
    super(eng);
    const u = eng.unit;
    const W = eng.width;
    const H = eng.height;
    const total = eng.n([60, 150, 320][intensity - 1]);
    const nb = Math.max(1, Math.round(total * 0.45));
    const nc = Math.max(1, total - nb);
    const spawnWindow = duration * 0.72;
    const when = () => Math.pow(Math.random(), 1.25) * spawnWindow;

    this.bills = this.own(new BillBatch(eng, nb, -H, -900 * u));
    this.group.add(this.bills.mesh);
    const billK = intensity === 3 ? 1.15 : 1;
    for (let i = 0; i < nb; i++) {
      const delay = when();
      this.bills.add({
        x: rand(-0.05, 1.05) * W,
        y: rand(40, 180) * u,
        vx: rand(-60, 60) * u,
        vy: rand(-150, -380) * u,
        size: rand(58, 96) * u * billK,
        delay,
        life: Math.max(1.2, duration + 0.9 - delay),
      });
    }

    this.coins = this.own(
      new BodyBatch(getCoinGeometry(), getCoinMaterial(), nc, -1800 * u, 0, 0.14, {
        floorY: -H,
        bounces: 2,
        rest: [0.25, 0.45],
      }),
    );
    this.group.add(this.coins.mesh);
    for (let i = 0; i < nc; i++) {
      const r = rand(10, 16) * u;
      this.coins.bodies.push(
        makeBody({
          x: rand(0, W),
          y: rand(30, 160) * u,
          z: rand(-40, 220),
          vx: rand(-80, 80) * u,
          vy: rand(-200, -650) * u,
          wx: rand(-16, 16),
          wy: rand(-10, 10),
          wz: rand(-4, 4),
          sx: r,
          sy: r,
          sz: r,
          delay: when(),
          life: rand(1.7, 2.3),
        }),
      );
    }

    this.glints = this.own(new Glints(eng, eng.n(30 + 25 * intensity), u));
    this.glints.attach(this.group);
    const gcap = eng.n(Math.round(50 * intensity * duration));
    this.glitterRate = gcap / Math.max(0.5, spawnWindow);
    this.glitter = this.own(new PointBatch(eng, gcap, 'add', 1.4, 0.9));
    this.group.add(this.glitter.obj);
  }

  update(dt: number): boolean {
    this.age += dt;
    const u = this.eng.unit;
    if (this.age < this.duration * 0.75) {
      this.glitterAcc += this.glitterRate * dt;
      while (this.glitterAcc >= 1) {
        this.glitterAcc -= 1;
        this.glitter.add({
          x: rand(0, this.eng.width),
          y: rand(-this.eng.height * 0.2, 20 * u),
          z: 260,
          vx: rand(-30, 30) * u,
          vy: rand(-60, -220) * u,
          life: rand(0.8, 1.6),
          s0: rand(4, 10) * u,
          s1: 1,
          c0: toneColor('gold', 'hot'),
          c1: toneColor('gold', 'base'),
          sway: rand(4, 14) * u,
          swayF: rand(3, 7),
        });
      }
    }
    this.glintAcc += dt * (14 + this.intensity * 14) * this.eng.q;
    while (this.glintAcc >= 1) {
      this.glintAcc -= 1;
      const b = this.coins.pickLive();
      if (b) this.glints.spark(b.x, b.y, Math.random() < 0.1);
    }
    const a = this.bills.step(dt);
    const c = this.coins.step(dt);
    this.glints.step(dt);
    this.glitter.step(dt);
    return a || c || this.glints.count > 0 || this.glitter.count > 0 || this.age < this.duration;
  }
}

/* ---------- jackpot explosion ---------- */

class JackpotBurstFx extends Fx {
  private pillar: ShaderSprite;
  private pillarW: number;
  private rings: Ring[];
  private flashes: Glow[];
  private coins: BodyBatch;
  private chips: BodyBatch[];
  private bills: BillBatch;
  private sparks: PointBatch;
  private streaks: StreakBatch;
  private glitter: PointBatch;
  private glints: Glints;
  private c: THREE.Vector3;
  private glitterAcc = 0;
  private glintAcc = 0;

  constructor(eng: Engine, at: FxPoint, private readonly I: 1 | 2 | 3) {
    super(eng);
    const u = eng.unit;
    const H = eng.height;
    const c = (this.c = eng.world(at, 0));
    const fx = eng.world(at, 20);

    this.pillarW = 150 * u * (0.8 + 0.3 * I);
    this.pillar = this.own(
      new ShaderSprite(PILLAR_FRAG, {
        uAlpha: { value: 0 },
        uTime: { value: 0 },
        uColor: { value: toneColor('gold', 'base') },
        uHot: { value: toneColor('gold', 'hot') },
      }),
    );
    const ph = H * 1.6;
    this.pillar.mesh.scale.set(this.pillarW, ph, 1);
    this.pillar.mesh.position.set(c.x, c.y + ph / 2 - ph * 0.04, -30);
    this.group.add(this.pillar.mesh);

    this.rings = [
      new Ring(this.group, fx, 'gold', (220 + 60 * I) * u, 0.7, 0, 0.07),
      new Ring(this.group, fx, 'white', (150 + 40 * I) * u, 0.45, -1.1, 0.09),
      new Ring(this.group, fx, 'gold', (320 + 90 * I) * u, 0.9, -1.2, 0.05, 0.18, 0.7),
      new Ring(this.group, fx, 'magenta', (260 + 70 * I) * u, 0.8, -0.5, 0.04, 0.3, 0.45),
    ];
    for (const r of this.rings) this.own(r.sprite);
    this.flashes = [
      new Glow(this.group, fx, 'gold', 120 * u, (380 + 120 * I) * u, 0.38, 1.3, 2.0),
      new Glow(this.group, fx, 'white', 60 * u, (160 + 40 * I) * u, 0.2, 1.2, 3.0),
    ];
    for (const g of this.flashes) this.own(g.sprite);

    const bounds: BodyBounds = { floorY: -H, minX: 0, maxX: eng.width, bounces: 2, rest: [0.3, 0.5] };
    const burst = (b: BodyBatch, n: number, size: [number, number], spMax: number) => {
      for (let i = 0; i < n; i++) {
        const a = rand(0, Math.PI * 2);
        const sp = rand(400, spMax) * u;
        const r = rand(size[0], size[1]) * u;
        b.bodies.push(
          makeBody({
            x: c.x + rand(-14, 14) * u,
            y: c.y + rand(-10, 10) * u,
            z: rand(-80, 260),
            vx: Math.cos(a) * sp,
            vy: Math.sin(a) * sp * 0.8 + rand(300, 750) * u,
            vz: rand(-400, 400),
            wx: rand(-18, 18),
            wy: rand(-12, 12),
            wz: rand(-6, 6),
            sx: r,
            sy: r,
            sz: r,
            delay: rand(0, 0.12),
            life: rand(1.8, 2.5),
          }),
        );
      }
    };
    const nCoins = eng.n([70, 140, 240][I - 1]);
    this.coins = this.own(new BodyBatch(getCoinGeometry(), getCoinMaterial(), nCoins, -2000 * u, 0, 0.16, bounds));
    this.group.add(this.coins.mesh);
    burst(this.coins, nCoins, [11, 18], 1100 + 220 * I);

    const nChips = eng.n([20, 40, 70][I - 1]);
    this.chips = (['gold', 'red', 'cyan'] as FxTone[]).map((t) => {
      const b = this.own(new BodyBatch(getChipGeometry(), getChipMaterials(t), Math.ceil(nChips / 3), -2000 * u, 0, 0.16, bounds));
      this.group.add(b.mesh);
      burst(b, Math.ceil(nChips / 3), [10, 15], 900 + 200 * I);
      return b;
    });

    const nBills = eng.n([16, 36, 70][I - 1]);
    this.bills = this.own(new BillBatch(eng, nBills, -H, -800 * u));
    this.group.add(this.bills.mesh);
    for (let i = 0; i < nBills; i++) {
      const a = rand(0, Math.PI * 2);
      const sp = rand(500, 1400) * u;
      this.bills.add({
        x: c.x + rand(-20, 20) * u,
        y: c.y + rand(-10, 10) * u,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp * 0.7 + rand(200, 600) * u,
        size: rand(70, 115) * u,
        delay: rand(0, 0.1),
        life: rand(2.0, 2.6),
      });
    }

    const nSparks = eng.n(80 + 60 * I);
    this.sparks = this.own(new PointBatch(eng, nSparks, 'add', 1.4, 0.9));
    this.group.add(this.sparks.obj);
    for (let i = 0; i < nSparks; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(200, 1300) * u;
      this.sparks.add({
        x: c.x,
        y: c.y,
        z: 200,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp + 160 * u,
        life: rand(0.4, 1.0),
        s0: rand(6, 14) * u,
        s1: 1,
        c0: i % 4 === 0 ? WHITE : toneColor('gold', 'hot'),
        c1: toneColor('gold', 'base'),
        grav: -700 * u,
        drag: 2,
      });
    }
    const nStreak = eng.n(30 + 15 * I);
    this.streaks = this.own(new StreakBatch(nStreak));
    this.group.add(this.streaks.mesh);
    for (let i = 0; i < nStreak; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = rand(900, 2000) * u;
      this.streaks.add({
        x: c.x,
        y: c.y,
        vx: Math.cos(a) * sp,
        vy: Math.sin(a) * sp,
        life: rand(0.25, 0.5),
        len: rand(70, 150) * u,
        width: rand(3, 7) * u,
        c: i % 3 === 0 ? WHITE : toneColor('gold', 'hot'),
        drag: 4,
        grav: 0,
      });
    }
    this.glitter = this.own(new PointBatch(eng, eng.n(90 * I), 'add', 1.3, 1));
    this.group.add(this.glitter.obj);
    this.glints = this.own(new Glints(eng, eng.n(40 + 25 * I), u));
    this.glints.attach(this.group);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age;
    const u = this.eng.unit;
    const env = Math.min(1, t / 0.08) * (t < 1.5 ? 1 : clamp01(1 - (t - 1.5) / 0.6));
    const p = this.pillar;
    p.u('uTime').value += dt;
    p.u('uAlpha').value = env * 1.5;
    const w = this.pillarW * (1 + 0.8 * Math.exp(-t * 6)) * (0.88 + 0.12 * Math.sin(t * 30));
    p.mesh.scale.x = w;

    if (t < 1.8) {
      this.glitterAcc += dt * 55 * this.I * this.eng.q;
      while (this.glitterAcc >= 1) {
        this.glitterAcc -= 1;
        const a = Math.random() * Math.PI * 2;
        const r = Math.sqrt(Math.random()) * 260 * u;
        this.glitter.add({
          x: this.c.x + Math.cos(a) * r,
          y: this.c.y + Math.sin(a) * r * 0.8 + 60 * u,
          z: 260,
          vx: rand(-20, 20) * u,
          vy: rand(-30, -120) * u,
          life: rand(0.5, 1.1),
          s0: rand(5, 13) * u,
          s1: 1,
          c0: WHITE,
          c1: toneColor('gold', 'hot'),
          sway: rand(3, 10) * u,
          swayF: rand(4, 9),
        });
      }
    }
    this.glintAcc += dt * 40 * this.eng.q;
    while (this.glintAcc >= 1) {
      this.glintAcc -= 1;
      const b = this.coins.pickLive();
      if (b) this.glints.spark(b.x, b.y, Math.random() < 0.15);
    }

    let alive = t < 2.1;
    for (const r of this.rings) alive = r.update(dt) || alive;
    for (const g of this.flashes) alive = g.update(dt) || alive;
    alive = this.coins.step(dt) || alive;
    for (const b of this.chips) alive = b.step(dt) || alive;
    alive = this.bills.step(dt) || alive;
    this.sparks.step(dt);
    this.streaks.step(dt);
    this.glitter.step(dt);
    this.glints.step(dt);
    return alive || this.sparks.count > 0 || this.glitter.count > 0 || this.glints.count > 0;
  }
}

/* ---------- chip tower that topples into coins ---------- */

interface TowerChip {
  mesh: number;
  dropDelay: number;
  slotY: number;
  x: number;
  y: number;
  vx: number;
  vy: number;
  rx: number;
  rz: number;
  wx: number;
  wz: number;
}

class ChipTowerFx extends Fx {
  private meshes: THREE.InstancedMesh[] = [];
  private counts: number[] = [];
  private chips: TowerChip[] = [];
  private coins: BodyBatch;
  private glints: Glints;
  private puffs: PointBatch;
  private flash: Glow;
  private ring: Ring;
  private readonly r: number;
  private readonly spacing: number;
  private readonly buildDur: number;
  private readonly explodeT: number;
  private readonly leanDir: number;
  private exploded = false;
  private c: THREE.Vector3;
  private glintAcc = 0;

  constructor(eng: Engine, at: FxPoint, amount: number, unit: number) {
    super(eng);
    const u = eng.unit;
    const c = (this.c = eng.world(at, 0));
    const n = clamp(Math.round(Math.log2(Math.max(1, amount / Math.max(1, unit))) * 2.6) + 4, 4, 24);
    this.r = 22 * u;
    this.spacing = this.r * 0.22;
    this.buildDur = clamp(n * 0.03, 0.25, 0.6);
    this.explodeT = this.buildDur + 0.42;
    this.leanDir = Math.random() < 0.5 ? -1 : 1;
    const tones: FxTone[] = ['gold', 'red', 'cyan'];
    for (const t of tones) {
      const m = new THREE.InstancedMesh(getChipGeometry(), getChipMaterials(t), n);
      m.frustumCulled = false;
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      m.count = 0;
      this.own(m);
      this.group.add(m);
      this.meshes.push(m);
      this.counts.push(0);
    }
    for (let i = 0; i < n; i++) {
      this.chips.push({
        mesh: i % tones.length,
        dropDelay: (i / n) * this.buildDur,
        slotY: c.y + i * this.spacing,
        x: c.x,
        y: c.y,
        vx: 0,
        vy: 0,
        rx: CHIP_FLAT,
        rz: 0,
        wx: 0,
        wz: 0,
      });
    }
    const nc = eng.n(50 + n * 6);
    this.coins = this.own(
      new BodyBatch(getCoinGeometry(), getCoinMaterial(), nc, -2000 * u, 0, 0.2, {
        floorY: -eng.height,
        minX: 0,
        maxX: eng.width,
        bounces: 2,
        rest: [0.3, 0.5],
      }),
    );
    this.group.add(this.coins.mesh);
    const towerH = n * this.spacing;
    for (let i = 0; i < nc; i++) {
      const r = rand(10, 15) * u;
      this.coins.bodies.push(
        makeBody({
          x: c.x + rand(-10, 10) * u,
          y: c.y + rand(0, towerH),
          z: rand(-40, 200),
          vx: (rand(-1, 1) * 600 + this.leanDir * 160) * u,
          vy: rand(300, 1050) * u,
          vz: rand(-300, 300),
          wx: rand(-18, 18),
          wy: rand(-12, 12),
          wz: rand(-5, 5),
          sx: r,
          sy: r,
          sz: r,
          delay: this.explodeT + rand(0, 0.06),
          life: rand(1.3, 1.8),
        }),
      );
    }
    this.glints = this.own(new Glints(eng, eng.n(50), u));
    this.glints.attach(this.group);
    this.puffs = this.own(new PointBatch(eng, eng.n(n * 2 + 30), 'add', 1.5, 0.8));
    this.group.add(this.puffs.obj);
    const mid = eng.world({ x: at.x, y: at.y - towerH / 2 }, 30);
    this.flash = new Glow(this.group, mid, 'gold', 80 * u, 300 * u, 0.35, 1.2, 2.2, this.explodeT);
    this.own(this.flash.sprite);
    this.ring = new Ring(this.group, mid, 'gold', 220 * u, 0.6, -1.1, 0.08, this.explodeT);
    this.own(this.ring.sprite);
  }

  update(dt: number): boolean {
    this.age += dt;
    const t = this.age;
    const u = this.eng.unit;
    const counts = this.counts;
    counts.fill(0);
    if (!this.exploded && t >= this.explodeT) {
      this.exploded = true;
      for (const ch of this.chips) {
        ch.vx = (rand(-1, 1) * 520 + this.leanDir * 260) * u;
        ch.vy = rand(250, 950) * u;
        ch.wx = rand(-14, 14);
        ch.wz = rand(-10, 10);
      }
      for (let i = 0; i < Math.round(30 * this.eng.q); i++) {
        const a = Math.random() * Math.PI * 2;
        const sp = rand(200, 800) * u;
        this.puffs.add({
          x: this.c.x,
          y: this.c.y + rand(0, this.chips.length * this.spacing),
          z: 200,
          vx: Math.cos(a) * sp,
          vy: Math.sin(a) * sp,
          life: rand(0.3, 0.7),
          s0: rand(8, 16) * u,
          s1: 1,
          c0: WHITE,
          c1: toneColor('gold', 'hot'),
          drag: 2.5,
        });
      }
    }
    const wob = t > this.buildDur && !this.exploded ? (t - this.buildDur) / (this.explodeT - this.buildDur) : 0;
    const lean = Math.sin(t * 24) * 0.06 * wob + wob * wob * 0.28 * this.leanDir;
    for (let i = 0; i < this.chips.length; i++) {
      const ch = this.chips[i];
      let s = this.r;
      if (!this.exploded) {
        const td = t - ch.dropDelay;
        if (td < 0) continue;
        const k = clamp01(td / 0.12);
        const h = ch.slotY - this.c.y;
        const land = k >= 1 ? Math.abs(Math.sin(((td - 0.12) * Math.PI) / 0.07)) * 3 * u * Math.exp(-(td - 0.12) * 20) : 0;
        if (k >= 1 && td - dt < 0.12) {
          this.puffs.add({
            x: this.c.x + rand(-this.r, this.r),
            y: ch.slotY,
            z: 200,
            vx: rand(-120, 120) * u,
            vy: rand(20, 120) * u,
            life: 0.25,
            s0: 7 * u,
            s1: 1,
            c0: toneColor('gold', 'hot'),
            drag: 3,
          });
        }
        ch.x = this.c.x - Math.sin(lean) * h;
        ch.y = this.c.y + Math.cos(lean) * h + (1 - easeOutCubic(k)) * 110 * u + land;
        ch.rz = -lean;
      } else {
        const te = t - this.explodeT;
        if (te > 0.65) continue;
        ch.vy += -2000 * u * dt;
        ch.x += ch.vx * dt;
        ch.y += ch.vy * dt;
        ch.rx += ch.wx * dt;
        ch.rz += ch.wz * dt;
        s *= Math.max(0.0001, 1 - Math.max(0, te - 0.35) / 0.3);
      }
      _p.set(ch.x, ch.y, 60);
      _q.setFromEuler(_eZYX.set(ch.rx, 0, ch.rz));
      _s.set(s, s, s);
      _m.compose(_p, _q, _s);
      this.meshes[ch.mesh].setMatrixAt(counts[ch.mesh]++, _m);
    }
    this.meshes.forEach((m, i) => {
      m.count = counts[i];
      m.instanceMatrix.needsUpdate = true;
    });
    if (this.exploded) {
      this.glintAcc += dt * 30 * this.eng.q;
      while (this.glintAcc >= 1) {
        this.glintAcc -= 1;
        const b = this.coins.pickLive();
        if (b) this.glints.spark(b.x, b.y, Math.random() < 0.12);
      }
    }
    const a = this.coins.step(dt);
    this.glints.step(dt);
    this.puffs.step(dt);
    const f = this.flash.update(dt);
    const r = this.ring.update(dt);
    return t < this.explodeT + 0.7 || a || f || r || this.glints.count > 0 || this.puffs.count > 0;
  }
}

/* ------------------------------------------------------------------ */
/* Engine                                                              */
/* ------------------------------------------------------------------ */

const MAX_EFFECTS = 40;

class Engine {
  readonly scene = new THREE.Scene();
  readonly camera = new THREE.OrthographicCamera(0, 1, 0, -1, 0.1, 4000);
  readonly pixelRatioUniform: THREE.IUniform<number> = { value: 1 };
  width = 1;
  height = 1;
  private renderer: THREE.WebGLRenderer | null = null;
  private envRT: THREE.WebGLRenderTarget | null = null;
  private effects: Fx[] = [];
  private raf = 0;
  private last = 0;
  private quality: 'high' | 'low' = 'high';
  private reduced = false;
  private token: object | null = null;
  private cleanup: Array<() => void> = [];

  constructor() {
    this.camera.position.set(0, 0, 1000);
    this.scene.add(new THREE.AmbientLight('#ffffff', 0.45));
    const key = new THREE.DirectionalLight('#fff1d6', 2.4);
    key.position.set(-300, 520, 800);
    this.scene.add(key);
    const rim = new THREE.DirectionalLight('#7fd8ff', 1.5);
    rim.position.set(650, 120, -300);
    this.scene.add(rim);
    const fill = new THREE.DirectionalLight('#c58bff', 0.6);
    fill.position.set(200, -400, 500);
    this.scene.add(fill);
  }

  /** UI scale factor so effects read similarly on phones and desktops. */
  get unit(): number {
    return clamp(Math.min(this.width, this.height) / 820, 0.55, 1.35);
  }

  /** Particle-count multiplier. */
  get q(): number {
    return (this.quality === 'low' ? 0.45 : 1) * (this.reduced ? 0.25 : 1);
  }

  n(count: number): number {
    return Math.max(1, Math.round(count * this.q));
  }

  world(p: FxPoint, z = 0): THREE.Vector3 {
    return new THREE.Vector3(p.x, -p.y, z);
  }

  get ready(): boolean {
    return this.renderer !== null;
  }

  mount(host: HTMLElement): () => void {
    this.unmountInternal();
    if (typeof window === 'undefined') return () => {};

    let renderer: THREE.WebGLRenderer;
    try {
      renderer = new THREE.WebGLRenderer({
        alpha: true,
        antialias: true,
        premultipliedAlpha: true,
        powerPreference: 'high-performance',
      });
    } catch {
      return () => {};
    }
    this.renderer = renderer;
    renderer.setClearColor(0x000000, 0);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.NoToneMapping;

    const canvas = renderer.domElement;
    Object.assign(canvas.style, {
      position: 'fixed',
      inset: '0',
      width: '100%',
      height: '100%',
      pointerEvents: 'none',
      display: 'block',
    } satisfies Partial<CSSStyleDeclaration>);
    canvas.setAttribute('aria-hidden', 'true');
    host.appendChild(canvas);

    try {
      const pmrem = new THREE.PMREMGenerator(renderer);
      const room = new RoomEnvironment();
      this.envRT = pmrem.fromScene(room, 0.04);
      this.scene.environment = this.envRT.texture;
      this.scene.environmentIntensity = 0.9;
      room.dispose();
      pmrem.dispose();
    } catch {
      this.scene.environment = null;
    }

    const onResize = () => this.resize();
    window.addEventListener('resize', onResize);
    window.visualViewport?.addEventListener('resize', onResize);
    this.cleanup.push(() => {
      window.removeEventListener('resize', onResize);
      window.visualViewport?.removeEventListener('resize', onResize);
    });

    const mq = window.matchMedia?.('(prefers-reduced-motion: reduce)');
    if (mq) {
      this.reduced = mq.matches;
      const onMq = (e: MediaQueryListEvent) => {
        this.reduced = e.matches;
      };
      mq.addEventListener('change', onMq);
      this.cleanup.push(() => mq.removeEventListener('change', onMq));
    }

    const onLost = (e: Event) => {
      e.preventDefault();
      this.clearEffects();
    };
    canvas.addEventListener('webglcontextlost', onLost);
    this.cleanup.push(() => canvas.removeEventListener('webglcontextlost', onLost));

    this.resize();
    const token = {};
    this.token = token;
    return () => {
      if (this.token === token) this.unmountInternal();
    };
  }

  private unmountInternal(): void {
    if (!this.renderer) return;
    this.token = null;
    if (this.raf) cancelAnimationFrame(this.raf);
    this.raf = 0;
    this.clearEffects();
    for (const fn of this.cleanup) fn();
    this.cleanup = [];
    this.scene.environment = null;
    this.envRT?.dispose();
    this.envRT = null;
    const r = this.renderer;
    this.renderer = null;
    r.domElement.remove();
    r.dispose();
    r.forceContextLoss();
  }

  setQuality(q: 'high' | 'low'): void {
    this.quality = q;
    this.resize();
  }

  private resize(): void {
    if (!this.renderer) return;
    this.width = Math.max(1, window.innerWidth);
    this.height = Math.max(1, window.innerHeight);
    const dpr = this.quality === 'low' ? 1 : Math.min(2, window.devicePixelRatio || 1);
    this.pixelRatioUniform.value = dpr;
    this.renderer.setPixelRatio(dpr);
    this.renderer.setSize(this.width, this.height, false);
    const cam = this.camera;
    cam.left = 0;
    cam.right = this.width;
    cam.top = 0;
    cam.bottom = -this.height;
    cam.updateProjectionMatrix();
    if (!this.raf) this.renderer.render(this.scene, this.camera);
  }

  add(make: () => Fx): void {
    if (!this.renderer) return;
    let fx: Fx;
    try {
      fx = make();
    } catch {
      return;
    }
    this.effects.push(fx);
    while (this.effects.length > MAX_EFFECTS) {
      this.effects.shift()?.dispose();
    }
    if (!this.raf) {
      this.last = performance.now();
      this.raf = requestAnimationFrame(this.tick);
    }
  }

  private tick = (now: number) => {
    this.raf = 0;
    const r = this.renderer;
    if (!r) return;
    const dt = Math.min(1 / 30, Math.max(0, (now - this.last) / 1000));
    this.last = now;
    for (let i = this.effects.length - 1; i >= 0; i--) {
      const fx = this.effects[i];
      let alive = false;
      try {
        alive = fx.update(dt);
      } catch {
        alive = false;
      }
      if (!alive) {
        fx.dispose();
        this.effects.splice(i, 1);
      }
    }
    r.render(this.scene, this.camera);
    if (this.effects.length > 0) this.raf = requestAnimationFrame(this.tick);
  };

  clearEffects(): void {
    for (const fx of this.effects) fx.dispose();
    this.effects = [];
    if (this.renderer && !this.renderer.getContext().isContextLost()) {
      this.renderer.render(this.scene, this.camera);
    }
  }
}

/* ------------------------------------------------------------------ */
/* Public API                                                          */
/* ------------------------------------------------------------------ */

const engine = new Engine();

export const fx3d = {
  mount(host: HTMLElement): () => void {
    return engine.mount(host);
  },
  setQuality(q: 'high' | 'low'): void {
    engine.setQuality(q);
  },
  dealCards(from: FxPoint, targets: FxPoint[], opts?: { stagger?: number; cardW?: number }): void {
    if (!targets.length) return;
    engine.add(() => new DealCardsFx(engine, from, targets, opts?.stagger ?? 0.07, opts?.cardW));
  },
  impact(at: FxPoint, opts?: { tone?: FxTone; scale?: number }): void {
    engine.add(() => new ImpactFx(engine, at, opts?.tone ?? 'gold', opts?.scale ?? 1));
  },
  revealBurst(at: FxPoint, opts?: { tone?: FxTone }): void {
    engine.add(() => new RevealBurstFx(engine, at, opts?.tone ?? 'gold'));
  },
  coinFountain(at: FxPoint, opts?: { intensity?: 1 | 2 | 3 }): void {
    engine.add(() => new CoinFountainFx(engine, at, opts?.intensity ?? 2));
  },
  winAura(at: FxPoint, opts?: { tone?: FxTone; duration?: number }): void {
    engine.add(() => new WinAuraFx(engine, at, opts?.tone ?? 'gold', opts?.duration ?? 2.4));
  },
  menacing(at: FxPoint, opts?: { duration?: number }): void {
    engine.add(() => new MenacingFx(engine, at, opts?.duration ?? 2.2));
  },
  shatter(at: FxPoint, opts?: { tone?: FxTone }): void {
    engine.add(() => new ShatterFx(engine, at, opts?.tone ?? 'purple'));
  },
  /** Without `intensity` this is the classic small arc; with it, an exaggerated chip storm. */
  chipsFly(from: FxPoint, to: FxPoint, opts?: { count?: number; tone?: FxTone; intensity?: 1 | 2 | 3 }): void {
    const tone = opts?.tone ?? 'gold';
    const count = opts?.count ?? 6;
    if (opts?.intensity) {
      const intensity = opts.intensity;
      engine.add(() => new ChipStormFx(engine, from, to, count, tone, intensity));
    } else {
      engine.add(() => new ChipsFlyFx(engine, from, to, count, tone));
    }
  },
  moneyRain(opts?: { intensity?: 1 | 2 | 3; duration?: number }): void {
    const intensity = opts?.intensity ?? 2;
    const duration = opts?.duration ?? [2.2, 3, 4][intensity - 1];
    engine.add(() => new MoneyRainFx(engine, intensity, duration));
  },
  jackpotBurst(at: FxPoint, opts?: { intensity?: 1 | 2 | 3 }): void {
    engine.add(() => new JackpotBurstFx(engine, at, opts?.intensity ?? 2));
  },
  chipTower(at: FxPoint, opts?: { amount?: number; unit?: number }): void {
    engine.add(() => new ChipTowerFx(engine, at, opts?.amount ?? 1000, opts?.unit ?? 20));
  },
  clear(): void {
    engine.clearEffects();
  },
};

export type Fx3d = typeof fx3d;
