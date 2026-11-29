import * as THREE from 'three';
import type { FxTone } from './fx3d.js';

/* ------------------------------------------------------------------ */
/* Palette                                                             */
/* ------------------------------------------------------------------ */

export const TONE_HEX: Record<FxTone, { base: string; hot: string; chip: string; chipMark: string }> = {
  gold: { base: '#ffd34d', hot: '#fff2b0', chip: '#d99a1e', chipMark: '#fff6da' },
  magenta: { base: '#ff3df2', hot: '#ffc2fb', chip: '#c81f94', chipMark: '#ffe3f7' },
  purple: { base: '#8a3cff', hot: '#d9c2ff', chip: '#5d24c4', chipMark: '#efe6ff' },
  cyan: { base: '#3df5ff', hot: '#d6fdff', chip: '#1593b3', chipMark: '#e6fbff' },
  red: { base: '#ff3b3b', hot: '#ffc4b8', chip: '#c42222', chipMark: '#fff0ec' },
  white: { base: '#ffffff', hot: '#ffffff', chip: '#e9e7ef', chipMark: '#2a2433' },
};

const toneColorCache = new Map<string, THREE.Color>();
export function toneColor(tone: FxTone, which: 'base' | 'hot' = 'base'): THREE.Color {
  const key = `${tone}:${which}`;
  let c = toneColorCache.get(key);
  if (!c) {
    c = new THREE.Color(TONE_HEX[tone][which]);
    toneColorCache.set(key, c);
  }
  return c;
}

/* ------------------------------------------------------------------ */
/* Canvas helpers                                                      */
/* ------------------------------------------------------------------ */

function makeCanvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('2D canvas unavailable');
  return [canvas, ctx];
}

function roundRectPath(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.lineTo(x + w - r, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r);
  ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  ctx.lineTo(x + r, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - r);
  ctx.lineTo(x, y + r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.closePath();
}

function finishTexture(canvas: HTMLCanvasElement): THREE.CanvasTexture {
  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  tex.needsUpdate = true;
  return tex;
}

/* ------------------------------------------------------------------ */
/* Textures                                                            */
/* ------------------------------------------------------------------ */

let cardBackTex: THREE.CanvasTexture | null = null;
export function getCardBackTexture(): THREE.CanvasTexture {
  if (cardBackTex) return cardBackTex;
  const W = 256;
  const H = 358;
  const [canvas, ctx] = makeCanvas(W, H);

  // ivory card stock margin
  ctx.fillStyle = '#f4efe6';
  ctx.fillRect(0, 0, W, H);

  // deep navy / purple field
  const field = ctx.createLinearGradient(0, 0, W, H);
  field.addColorStop(0, '#1d1458');
  field.addColorStop(0.5, '#2c0f4f');
  field.addColorStop(1, '#0d1338');
  roundRectPath(ctx, 10, 10, W - 20, H - 20, 16);
  ctx.fillStyle = field;
  ctx.fill();

  // diamond lattice
  ctx.save();
  roundRectPath(ctx, 22, 22, W - 44, H - 44, 10);
  ctx.clip();
  ctx.strokeStyle = 'rgba(255, 211, 77, 0.34)';
  ctx.lineWidth = 2;
  const step = 22;
  for (let i = -H; i < W + H; i += step) {
    ctx.beginPath();
    ctx.moveTo(i, 0);
    ctx.lineTo(i + H, H);
    ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(i, H);
    ctx.lineTo(i + H, 0);
    ctx.stroke();
  }
  // glints at lattice nodes
  ctx.fillStyle = 'rgba(255, 242, 176, 0.55)';
  for (let y = 0; y < H + step; y += step) {
    for (let x = (y / step) % 2 === 0 ? 0 : step / 2; x < W + step; x += step) {
      ctx.fillRect(x - 1.5, y - 1.5, 3, 3);
    }
  }
  // inner vignette
  const vig = ctx.createRadialGradient(W / 2, H / 2, 20, W / 2, H / 2, H * 0.7);
  vig.addColorStop(0, 'rgba(138, 60, 255, 0.25)');
  vig.addColorStop(1, 'rgba(5, 3, 20, 0.6)');
  ctx.fillStyle = vig;
  ctx.fillRect(0, 0, W, H);
  ctx.restore();

  // gold border
  roundRectPath(ctx, 18, 18, W - 36, H - 36, 12);
  ctx.strokeStyle = '#e8b84a';
  ctx.lineWidth = 5;
  ctx.stroke();
  roundRectPath(ctx, 27, 27, W - 54, H - 54, 8);
  ctx.strokeStyle = 'rgba(255, 242, 176, 0.6)';
  ctx.lineWidth = 1.5;
  ctx.stroke();

  // central emblem
  const cx = W / 2;
  const cy = H / 2;
  ctx.beginPath();
  ctx.moveTo(cx, cy - 56);
  ctx.lineTo(cx + 38, cy);
  ctx.lineTo(cx, cy + 56);
  ctx.lineTo(cx - 38, cy);
  ctx.closePath();
  const emb = ctx.createLinearGradient(cx - 38, cy - 56, cx + 38, cy + 56);
  emb.addColorStop(0, '#fff2b0');
  emb.addColorStop(0.5, '#e8b84a');
  emb.addColorStop(1, '#8a5a12');
  ctx.fillStyle = emb;
  ctx.fill();
  ctx.lineWidth = 3;
  ctx.strokeStyle = '#140a2e';
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(cx, cy - 32);
  ctx.lineTo(cx + 21, cy);
  ctx.lineTo(cx, cy + 32);
  ctx.lineTo(cx - 21, cy);
  ctx.closePath();
  ctx.fillStyle = '#24104d';
  ctx.fill();

  cardBackTex = finishTexture(canvas);
  return cardBackTex;
}

let streakTex: THREE.CanvasTexture | null = null;
/** Horizontal streak: bright head at u=1, fading tail toward u=0. */
export function getStreakTexture(): THREE.CanvasTexture {
  if (streakTex) return streakTex;
  const W = 128;
  const H = 16;
  const [canvas, ctx] = makeCanvas(W, H);
  const img = ctx.createImageData(W, H);
  for (let y = 0; y < H; y++) {
    const vy = 1 - Math.abs((y + 0.5) / H - 0.5) * 2;
    const fy = Math.pow(Math.max(0, vy), 1.8);
    for (let x = 0; x < W; x++) {
      const u = x / (W - 1);
      const fx = Math.pow(u, 1.6) * (1 - Math.pow(Math.max(0, (u - 0.92) / 0.08), 2));
      const a = Math.max(0, Math.min(1, fx * fy));
      const i = (y * W + x) * 4;
      img.data[i] = 255;
      img.data[i + 1] = 255;
      img.data[i + 2] = 255;
      img.data[i + 3] = Math.round(a * 255);
    }
  }
  ctx.putImageData(img, 0, 0);
  streakTex = new THREE.CanvasTexture(canvas);
  streakTex.needsUpdate = true;
  return streakTex;
}

const chipSideTex = new Map<FxTone, THREE.CanvasTexture>();
const chipTopTex = new Map<FxTone, THREE.CanvasTexture>();

function getChipSideTexture(tone: FxTone): THREE.CanvasTexture {
  let t = chipSideTex.get(tone);
  if (t) return t;
  const W = 256;
  const H = 32;
  const [canvas, ctx] = makeCanvas(W, H);
  const { chip, chipMark } = TONE_HEX[tone];
  ctx.fillStyle = chip;
  ctx.fillRect(0, 0, W, H);
  ctx.fillStyle = chipMark;
  const spots = 8;
  for (let i = 0; i < spots; i++) {
    ctx.fillRect((i / spots) * W + 6, 3, W / spots / 2.4, H - 6);
  }
  ctx.fillStyle = 'rgba(0,0,0,0.35)';
  ctx.fillRect(0, 0, W, 2);
  ctx.fillRect(0, H - 2, W, 2);
  t = finishTexture(canvas);
  chipSideTex.set(tone, t);
  return t;
}

function getChipTopTexture(tone: FxTone): THREE.CanvasTexture {
  let t = chipTopTex.get(tone);
  if (t) return t;
  const S = 128;
  const [canvas, ctx] = makeCanvas(S, S);
  const { chip, chipMark } = TONE_HEX[tone];
  const c = S / 2;
  ctx.fillStyle = chip;
  ctx.fillRect(0, 0, S, S);
  // edge dashes
  ctx.save();
  ctx.translate(c, c);
  ctx.fillStyle = chipMark;
  for (let i = 0; i < 8; i++) {
    ctx.rotate(Math.PI / 4);
    ctx.fillRect(-9, -c, 18, 16);
  }
  ctx.restore();
  // inner ring
  ctx.beginPath();
  ctx.arc(c, c, c * 0.68, 0, Math.PI * 2);
  ctx.strokeStyle = chipMark;
  ctx.lineWidth = 3;
  ctx.setLineDash([7, 5]);
  ctx.stroke();
  ctx.setLineDash([]);
  const inner = ctx.createRadialGradient(c - 10, c - 12, 4, c, c, c * 0.6);
  inner.addColorStop(0, 'rgba(255,255,255,0.35)');
  inner.addColorStop(1, 'rgba(0,0,0,0.2)');
  ctx.beginPath();
  ctx.arc(c, c, c * 0.58, 0, Math.PI * 2);
  ctx.fillStyle = inner;
  ctx.fill();
  t = finishTexture(canvas);
  chipTopTex.set(tone, t);
  return t;
}

/* ------------------------------------------------------------------ */
/* Shared geometries                                                   */
/* ------------------------------------------------------------------ */

let unitPlane: THREE.PlaneGeometry | null = null;
export function getUnitPlane(): THREE.PlaneGeometry {
  return (unitPlane ??= new THREE.PlaneGeometry(1, 1));
}

let cardGeom: THREE.ExtrudeGeometry | null = null;
/** Rounded card, width 1 × height 1.4, centered. Group 0 = faces, group 1 = edges. */
export function getCardGeometry(): THREE.ExtrudeGeometry {
  if (cardGeom) return cardGeom;
  const w = 1;
  const h = 1.4;
  const r = 0.08;
  const s = new THREE.Shape();
  s.moveTo(r, 0);
  s.lineTo(w - r, 0);
  s.quadraticCurveTo(w, 0, w, r);
  s.lineTo(w, h - r);
  s.quadraticCurveTo(w, h, w - r, h);
  s.lineTo(r, h);
  s.quadraticCurveTo(0, h, 0, h - r);
  s.lineTo(0, r);
  s.quadraticCurveTo(0, 0, r, 0);
  const g = new THREE.ExtrudeGeometry(s, {
    depth: 0.014,
    bevelEnabled: true,
    bevelThickness: 0.006,
    bevelSize: 0.006,
    bevelSegments: 2,
    curveSegments: 6,
  });
  g.center();
  const pos = g.getAttribute('position');
  const uv = g.getAttribute('uv');
  for (let i = 0; i < pos.count; i++) {
    uv.setXY(i, pos.getX(i) / w + 0.5, pos.getY(i) / h + 0.5);
  }
  uv.needsUpdate = true;
  g.computeVertexNormals();
  cardGeom = g;
  return g;
}

let coinGeom: THREE.LatheGeometry | null = null;
/** Beveled coin, radius 1, axis along Z (faces the camera at rest). */
export function getCoinGeometry(): THREE.LatheGeometry {
  if (coinGeom) return coinGeom;
  const profile = [
    [0, -0.07],
    [0.72, -0.07],
    [0.8, -0.1],
    [0.95, -0.1],
    [1.0, -0.06],
    [1.0, 0.06],
    [0.95, 0.1],
    [0.8, 0.1],
    [0.72, 0.07],
    [0, 0.07],
  ].map(([x, y]) => new THREE.Vector2(x, y));
  const g = new THREE.LatheGeometry(profile, 36);
  g.rotateX(Math.PI / 2);
  coinGeom = g;
  return g;
}

let chipGeom: THREE.CylinderGeometry | null = null;
/** Poker chip, radius 1, axis along Z. Groups: 0 side, 1 top, 2 bottom. */
export function getChipGeometry(): THREE.CylinderGeometry {
  if (chipGeom) return chipGeom;
  const g = new THREE.CylinderGeometry(1, 1, 0.2, 36, 1);
  g.rotateX(Math.PI / 2);
  chipGeom = g;
  return g;
}

let tetraGeom: THREE.TetrahedronGeometry | null = null;
export function getTetraGeometry(): THREE.TetrahedronGeometry {
  return (tetraGeom ??= new THREE.TetrahedronGeometry(1, 0));
}

let shardGeom: THREE.BufferGeometry | null = null;
export function getShardGeometry(): THREE.BufferGeometry {
  if (shardGeom) return shardGeom;
  const g = new THREE.BufferGeometry();
  g.setAttribute(
    'position',
    new THREE.Float32BufferAttribute([-0.5, -0.45, 0, 0.55, -0.2, 0, -0.05, 0.6, 0], 3),
  );
  g.computeVertexNormals();
  shardGeom = g;
  return g;
}

let diamondGeom: THREE.ShapeGeometry | null = null;
export function getDiamondGeometry(): THREE.ShapeGeometry {
  if (diamondGeom) return diamondGeom;
  const s = new THREE.Shape();
  s.moveTo(0, 1);
  s.lineTo(0.55, 0);
  s.lineTo(0, -1);
  s.lineTo(-0.55, 0);
  s.closePath();
  diamondGeom = new THREE.ShapeGeometry(s);
  return diamondGeom;
}

/* ------------------------------------------------------------------ */
/* Shared materials                                                    */
/* ------------------------------------------------------------------ */

let coinMat: THREE.MeshStandardMaterial | null = null;
export function getCoinMaterial(): THREE.MeshStandardMaterial {
  return (coinMat ??= new THREE.MeshStandardMaterial({
    color: '#ffc93c',
    metalness: 1,
    roughness: 0.26,
    emissive: '#5a3400',
    emissiveIntensity: 0.55,
    envMapIntensity: 1.3,
  }));
}

let cardBackMat: THREE.MeshStandardMaterial | null = null;
let cardEdgeMat: THREE.MeshStandardMaterial | null = null;
export function getCardMaterials(): [THREE.MeshStandardMaterial, THREE.MeshStandardMaterial] {
  cardBackMat ??= new THREE.MeshStandardMaterial({
    map: getCardBackTexture(),
    roughness: 0.42,
    metalness: 0.12,
    envMapIntensity: 0.6,
  });
  cardEdgeMat ??= new THREE.MeshStandardMaterial({ color: '#f4efe6', roughness: 0.6 });
  return [cardBackMat, cardEdgeMat];
}

const chipMats = new Map<FxTone, THREE.MeshStandardMaterial[]>();
export function getChipMaterials(tone: FxTone): THREE.MeshStandardMaterial[] {
  let m = chipMats.get(tone);
  if (m) return m;
  const side = new THREE.MeshStandardMaterial({ map: getChipSideTexture(tone), roughness: 0.45, metalness: 0.05 });
  const top = new THREE.MeshStandardMaterial({ map: getChipTopTexture(tone), roughness: 0.4, metalness: 0.05 });
  m = [side, top, top];
  chipMats.set(tone, m);
  return m;
}

const debrisMats = new Map<FxTone, THREE.MeshStandardMaterial>();
export function getDebrisMaterial(tone: FxTone): THREE.MeshStandardMaterial {
  let m = debrisMats.get(tone);
  if (m) return m;
  m = new THREE.MeshStandardMaterial({
    color: toneColor(tone, 'base'),
    emissive: toneColor(tone, 'base'),
    emissiveIntensity: 0.45,
    metalness: 0.5,
    roughness: 0.3,
    flatShading: true,
  });
  debrisMats.set(tone, m);
  return m;
}

const shardMats = new Map<FxTone, THREE.MeshStandardMaterial>();
/** Dark glass with a fresnel-like rim in the tone color. */
export function getShardMaterial(tone: FxTone): THREE.MeshStandardMaterial {
  let m = shardMats.get(tone);
  if (m) return m;
  const rimColor = toneColor(tone, 'base').clone();
  const mat = new THREE.MeshStandardMaterial({
    color: '#1a0f24',
    metalness: 0.65,
    roughness: 0.12,
    emissive: rimColor.clone().multiplyScalar(0.18),
    side: THREE.DoubleSide,
    envMapIntensity: 1.4,
  });
  mat.onBeforeCompile = (shader) => {
    shader.uniforms.uRimColor = { value: rimColor };
    shader.fragmentShader = shader.fragmentShader
      .replace('void main() {', 'uniform vec3 uRimColor;\nvoid main() {')
      .replace(
        '#include <emissivemap_fragment>',
        '#include <emissivemap_fragment>\n  float fxRim = pow(1.0 - abs(normal.z), 2.2);\n  totalEmissiveRadiance += uRimColor * (0.25 + fxRim * 2.4);',
      );
  };
  shardMats.set(tone, mat);
  m = mat;
  return m;
}
