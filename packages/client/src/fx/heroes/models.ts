import * as THREE from 'three';
import { getCharacter } from './characters.js';
import {
  type BuildMode,
  Builder,
  type Chain,
  type Follower,
  type Joints,
  type Pose,
  applyPose,
  ellipsoid,
  limb,
  slab,
  spike,
  updateChains,
  updateFollowers,
} from './rig.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { comb, mergeStrands, scalpPoint, strandGeometry } from './hair.js';
import { type HeadOut, buildHead, skinRamp, skinShadow, clumpGeometry, gathered, hairMaterials, sidePart, slickBack, wolfCut } from './heads.js';
import { tattooTexture } from './textures.js';
import { glowSprite, softGradient } from './toon.js';

export type PoseName = 'idle' | 'allin' | 'win' | 'win2';
export type DealerPoseName = 'shuffle' | 'deal' | 'reveal' | 'gasp' | 'announce' | 'celebrate' | 'wink' | 'point';

export interface HeroModel {
  id: number;
  root: THREE.Group;
  joints: Joints;
  chains: Chain[];
  followers: Follower[];
  /** Eye meshes (for blinks / winks); even index = left */
  eyes: THREE.Mesh[];
  eyeGlows: THREE.Sprite[];
  propGlows: THREE.Sprite[];
  poses: Record<PoseName, Pose> & Partial<Record<DealerPoseName, Pose>>;
  height: number;
  /** Main prop tip (cigar ember, tanto point, pipe bowl, right muzzle, dealer fingertips) */
  tip: THREE.Object3D;
  /** Secondary tip (left muzzle) */
  tip2: THREE.Object3D | null;
  /** Where smoke comes from (cigar / pipe), if any */
  smoke: THREE.Object3D | null;
  spiritMat: THREE.ShaderMaterial | null;
  materials: THREE.Material[];
}

interface Proportions {
  female: boolean;
  sh: number;
  lim: number;
  legLen: number;
  legR?: number;
  waist?: number;
  skin: string;
  chest: string;
  abdomen: string;
  pelvis: string;
  upperArm: string;
  foreArm: string;
  hand: string;
  thigh: string;
  shin: string;
  shoe: string;
  chestMap?: THREE.Texture;
  bust?: boolean;
  /** elegant slim hands & arms (dealer) */
  slim?: boolean;
  /** nail polish colour */
  nail?: string;
}

const SIDES: Array<[1 | -1, 'L' | 'R']> = [
  [1, 'L'],
  [-1, 'R'],
];

interface Built {
  J: Joints;
  tip: THREE.Object3D;
  tip2?: THREE.Object3D | null;
  smoke?: THREE.Object3D | null;
  poses: HeroModel['poses'];
  height: number;
}

interface Ctx {
  b: Builder;
  glows: THREE.Sprite[];
  props: THREE.Sprite[];
  eyes: THREE.Mesh[];
  /** skin colours used (their shadow band gets lifted so faces don't go muddy) */
  skins: Set<string>;
  skinFemale?: boolean;
}

/** Articulated hand. The palm faces the body; z-rotation of fingers/index/thumb curls them. */
function buildHand(b: Builder, J: Joints, k: 'L' | 'R', s: 1 | -1, p: Proportions): void {
  const hand = J[`hand${k}`];
  const slim = !!p.slim;
  const hs = slim ? 0.92 : p.female ? 0.86 : 1;
  const palmLen = 0.078 * hs;
  const palmW = (slim ? 0.06 : 0.072) * hs;
  const palmT = (slim ? 0.021 : 0.027) * hs;
  const fl = (slim ? 0.084 : 0.076) * hs;
  const fr = (slim ? 0.0074 : 0.0098) * hs;
  const m = b.mat(p.hand, { soft: 0.8, sss: 0.45 });
  const palm = new RoundedBoxGeometry(palmT, palmLen, palmW, 3, Math.min(palmT, palmW) * 0.45);
  {
    const P = palm.attributes.position as THREE.BufferAttribute;
    for (let i = 0; i < P.count; i++) {
      const t = (P.getY(i) + palmLen / 2) / palmLen; // 0 knuckles .. 1 wrist
      P.setZ(i, P.getZ(i) * (1 - 0.2 * t));
      P.setX(i, P.getX(i) * (1 - 0.15 * t) + (P.getX(i) * s < 0 ? 0 : s * 0.002 * Math.sin(Math.PI * (P.getZ(i) / palmW + 0.5))));
    }
    palm.computeVertexNormals();
  }
  const top = -0.004;
  b.add(hand, palm, m, [0, top - palmLen / 2, 0.003]);
  // thenar pad on the palm side
  b.add(hand, ellipsoid(palmT * 0.42, palmLen * 0.34, palmW * 0.2, 16, 12), m, [-s * palmT * 0.22, top - palmLen * 0.55, palmW * 0.3], [0, 0, 0], { outline: false });
  const kY = top - palmLen + 0.006;
  const fingers = b.pivot(hand, [0, kY, 0]);
  J[`fingers${k}`] = fingers;
  const index = b.pivot(hand, [0, kY + 0.001, palmW * 0.36]);
  J[`index${k}`] = index;
  const nail = p.nail ? b.mat(p.nail, { gloss: 1, shin: 80 }) : null;
  const finger = (parent: THREE.Object3D, driver: THREE.Object3D, pos: [number, number, number], len: number, r: number, spread: number) => {
    let cur = b.pivot(parent, pos, [spread, 0, 0]);
    const segs = [0.47, 0.29, 0.24];
    for (let i = 0; i < 3; i++) {
      const l = len * segs[i];
      const r0 = r * (1 - 0.07 * i);
      const r1 = r * (0.93 - 0.09 * i);
      b.add(cur, limb(l, r0, r1, 12), m);
      if (i === 2 && nail) b.add(cur, ellipsoid(r1 * 0.55, l * 0.42, r1 * 0.75, 10, 8), nail, [s * r1 * 0.62, -l * 0.62, 0], [0, 0, 0], { outline: false });
      if (i < 2) {
        const nx = b.pivot(cur, [0, -l, 0]);
        b.followers.push({ src: driver, dst: nx, k: i === 0 ? 1.05 : 0.72, sgn: s });
        cur = nx;
      }
    }
  };
  finger(index, index, [0, 0, 0], fl * 0.94, fr, 5);
  finger(fingers, fingers, [0, 0, palmW * 0.12], fl, fr * 1.02, 0);
  finger(fingers, fingers, [0, 0.001, -palmW * 0.12], fl * 0.95, fr * 0.97, -4);
  finger(fingers, fingers, [0, 0.005, -palmW * 0.34], fl * 0.76, fr * 0.86, -9);
  const thumb = b.pivot(hand, [-s * palmT * 0.15, top - palmLen * 0.28, palmW * 0.42], [-38, 0, 10 * s]);
  J[`thumb${k}`] = thumb;
  b.add(thumb, limb(0.03 * hs, fr * 1.35, fr * 1.2, 12), m);
  const t2 = b.pivot(thumb, [0, -0.03 * hs, 0], [0, 0, 0]);
  b.followers.push({ src: thumb, dst: t2, k: 0.8, sgn: s });
  b.add(t2, limb(0.026 * hs, fr * 1.15, fr * 1.02, 12), m);
  const t3 = b.pivot(t2, [0, -0.026 * hs, 0]);
  b.followers.push({ src: thumb, dst: t3, k: 0.6, sgn: s });
  b.add(t3, limb(0.022 * hs, fr * 1.02, fr * 0.9, 12), m);
  if (nail) b.add(t3, ellipsoid(fr * 0.6, 0.009, fr * 0.8, 10, 8), nail, [s * fr * 0.7, -0.013, 0], [0, 0, 0], { outline: false });
}

/* ───────────────────────── base humanoid ───────────────────────── */

function humanoid(b: Builder, p: Proportions): Joints {
  const J = {} as Joints;
  const root = new THREE.Group();
  J.root = root;
  const thighLen = 0.5 * p.legLen;
  const shinLen = 0.47 * p.legLen;
  const hipsY = thighLen + shinLen + 0.08;
  const lr = p.legR ?? 1;
  const f = p.female;
  const chestMat = () => (p.chestMap ? b.mat('#ffffff', { map: p.chestMap }) : null);

  J.hips = b.pivot(root, [0, hipsY, 0]);
  b.add(J.hips, ellipsoid(f ? 0.168 : 0.15, 0.11, f ? 0.118 : 0.105), b.mat(p.pelvis), [0, -0.01, 0]);
  J.spine = b.pivot(J.hips, [0, 0.09, 0]);
  {
    const wst = (f ? 0.092 : 0.118) * (p.waist ?? 1);
    const top = f ? 0.125 : 0.15 * Math.min(1.2, p.sh);
    const bot = f ? 0.155 : 0.138;
    const torso = new THREE.LatheGeometry(
      [
        new THREE.Vector2(0.001, -0.08),
        new THREE.Vector2(bot * 0.85, -0.075),
        new THREE.Vector2(bot, -0.03),
        new THREE.Vector2(wst, 0.07),
        new THREE.Vector2(top * 0.95, 0.19),
        new THREE.Vector2(top, 0.24),
        new THREE.Vector2(0.001, 0.26),
      ],
      22,
    );
    torso.scale(1, 1, f ? 0.72 : 0.7);
    b.add(J.spine, torso, chestMat() ?? b.mat(p.abdomen));
  }
  J.chest = b.pivot(J.spine, [0, 0.15, 0]);
  b.add(J.chest, ellipsoid(0.17 * p.sh, 0.165, f ? 0.105 : 0.118), chestMat() ?? b.mat(p.chest), [0, 0.13, 0]);
  if (f && p.bust !== false) {
    for (const [s] of SIDES) b.add(J.chest, ellipsoid(0.05, 0.046, 0.046), b.mat(p.chest), [0.053 * s, 0.11, 0.07], [0, 0, 0], { outline: false });
  } else if (!f) {
    for (const [s] of SIDES) b.add(J.chest, ellipsoid(0.085 * p.sh, 0.07, 0.06), chestMat() ?? b.mat(p.chest), [0.075 * s * p.sh, 0.17, 0.06]);
  }
  J.neck = b.pivot(J.chest, [0, 0.29, 0]);
  b.add(J.neck, limb(0.13, f ? 0.034 : 0.047, f ? 0.04 : 0.057, 28), b.mat(p.skin), [0, 0.09, -0.004]);
  J.head = b.pivot(J.neck, [0, f ? 0.062 : 0.064, 0]);
  // slightly larger heads: anime adult proportions, faces read better in close-ups
  J.head.scale.setScalar(f ? 1.1 : 1.06);

  for (const [s, k] of SIDES) {
    const clav = b.pivot(J.chest, [0.05 * s, 0.25, 0]);
    const sh = b.pivot(clav, [0.13 * s * p.sh, 0, 0]);
    J[`clav${k}`] = clav;
    J[`shoulder${k}`] = sh;
    if (p.slim) {
      b.add(sh, ellipsoid(0.04, 0.044, 0.04), b.mat(p.upperArm), [0, -0.016, 0]);
      b.add(sh, limb(0.27, 0.039, 0.031), b.mat(p.upperArm));
    } else {
      b.add(sh, ellipsoid(0.068 * p.lim, 0.072 * p.lim, 0.068 * p.lim), b.mat(p.upperArm), [0, -0.01, 0]);
      b.add(sh, limb(0.27, 0.058 * p.lim, 0.046 * p.lim, 22, 0.1), b.mat(p.upperArm));
    }
    const el = b.pivot(sh, [0, -0.28, 0]);
    J[`elbow${k}`] = el;
    b.add(el, ellipsoid(0.047 * p.lim, 0.047 * p.lim, 0.047 * p.lim, 10, 8), b.mat(p.foreArm), [0, 0, 0], [0, 0, 0], { outline: false });
    if (p.slim) b.add(el, limb(0.24, 0.033, 0.022), b.mat(p.foreArm));
    else b.add(el, limb(0.24, 0.046 * p.lim, 0.034 * p.lim, 22, 0.12), b.mat(p.foreArm));
    const hand = b.pivot(el, [0, -0.255, 0]);
    J[`hand${k}`] = hand;
    buildHand(b, J, k, s, p);

    const th = b.pivot(J.hips, [(f ? 0.098 : 0.092) * s, -0.03, 0]);
    J[`thigh${k}`] = th;
    b.add(th, limb(thighLen, (f ? 0.082 : 0.096) * lr, (f ? 0.05 : 0.064) * lr), b.mat(p.thigh));
    const kn = b.pivot(th, [0, -thighLen, 0]);
    J[`knee${k}`] = kn;
    b.add(kn, limb(shinLen, (f ? 0.05 : 0.064) * lr, (f ? 0.032 : 0.044) * lr), b.mat(p.shin));
    const ft = b.pivot(kn, [0, -shinLen, 0]);
    J[`foot${k}`] = ft;
    if (f) {
      b.add(ft, ellipsoid(0.036, 0.034, 0.1), b.mat(p.shoe), [0, -0.03, 0.05], [-14, 0, 0]);
      b.add(ft, new THREE.CylinderGeometry(0.008, 0.01, 0.07, 6), b.mat(p.shoe), [0, -0.06, -0.035]);
    } else {
      b.add(ft, ellipsoid(0.048, 0.04, 0.12), b.mat(p.shoe), [0, -0.035, 0.045]);
    }
  }
  return J;
}

/* ───────────────────────── 0 龙哥 · Macau triad boss ───────────────────────── */

function buildDragonBoss(c: Ctx): Built {
  const { b } = c;
  const white = '#f1ece1';
  const shade = '#d9d1c0';
  const gold = '#ffcf3a';
  const red = '#c8102e';
  const skin = '#e3ab8e';
  const J = humanoid(b, {
    female: false,
    sh: 1.26,
    lim: 1.18,
    legLen: 1.02,
    waist: 1.05,
    skin,
    chest: white,
    abdomen: white,
    pelvis: white,
    upperArm: white,
    foreArm: white,
    hand: skin,
    thigh: white,
    shin: white,
    shoe: '#1a1210',
  });
  const h = buildHead(c, J, {
    key: 'dragon',
    spec: { female: false, jaw: 0.95, age: 0.6, nose: 1.1, brow: 1.25, width: 1.0 },
    look: { skin, brow: '#1a1012', browStyle: 'angry', browThick: 1.45, stubble: 0.55, age: 0.5, scar: true },
    eye: { female: false, iris: '#6a3412', narrow: 0.45 },
    flare: '#ffcf3a',
  });

  b.add(J.chest, ellipsoid(0.07, 0.15, 0.03), b.mat('#16080c'), [0, 0.17, 0.11]);
  b.add(J.chest, slab(0.24, 0.028, 0.05, 0.012), b.mat(red), [0, 0.3, 0.13], [-10, 0, 0]);
  for (const [s] of SIDES) b.add(J.chest, slab(0.24, 0.07, 0.03, 0.016), b.mat(shade), [0.06 * s, 0.31, 0.12], [-8, 0, 18 * s]);
  for (let i = 0; i < 4; i++) {
    b.add(J.spine, ellipsoid(0.011, 0.011, 0.008, 8, 6), b.mat(gold), [i % 2 ? 0.035 : -0.035, 0.12 - Math.floor(i / 2) * 0.07, 0.095], [0, 0, 0], {
      outline: false,
    });
  }
  b.add(J.chest, new THREE.BoxGeometry(0.045, 0.025, 0.01), b.mat(red), [0.11, 0.2, 0.105], [0, 15, 0], { outline: false });
  b.add(J.chest, new THREE.TorusGeometry(0.09, 0.009, 6, 30), b.mat(gold), [0, 0.3, 0.035], [72, 0, 0]);
  b.add(J.chest, new THREE.CylinderGeometry(0.022, 0.022, 0.008, 14), b.mat(gold), [0, 0.215, 0.12], [80, 0, 0]);
  for (const [, k] of SIDES) b.add(J[`fingers${k}`], new THREE.TorusGeometry(0.0115, 0.0035, 8, 18), b.mat(gold, { gloss: 1.2, shin: 70, spec: '#fff6d0' }), [0, -0.012, -0.0086], [90, 0, 0], { outline: false });
  b.add(J.elbowL, new THREE.CylinderGeometry(0.044, 0.044, 0.03, 12), b.mat(gold), [0, -0.21, 0]);
  slickBack(b, J, h, hairMaterials(b, '#121318', '#8fa0c8', '#9a98a4'));
  const mouth = h.probe(0.009, h.L.mouthY - 0.001).p;
  const cigar = b.pivot(J.head, [mouth.x, mouth.y, mouth.z - 0.012], [6, 25, 0]);
  b.add(cigar, new THREE.CylinderGeometry(0.011, 0.012, 0.11, 8), b.mat('#4a2a14'), [0, 0, 0.05], [90, 0, 0]);
  b.add(cigar, new THREE.CylinderGeometry(0.0125, 0.0125, 0.014, 8), b.mat(gold), [0, 0, 0.02], [90, 0, 0], { outline: false });
  const ember = b.pivot(cigar, [0, 0, 0.108]);
  b.add(ember, new THREE.CylinderGeometry(0.011, 0.011, 0.006, 8), b.basic('#ff6a1a'), [0, 0, 0], [90, 0, 0], { outline: false });
  if (b.mode === 'toon') {
    const g = glowSprite('#ff7a2a', 0.08, 0.9);
    ember.add(g);
    c.props.push(g);
  }

  const poses: HeroModel['poses'] = {
    idle: {
      shoulderL: [6, 0, 8],
      shoulderR: [6, 0, 8],
      elbowL: [-14, 0, 0],
      elbowR: [-14, 0, 0],
      fingersL: [0, 0, -90],
      fingersR: [0, 0, -90],
      indexL: [0, 0, -90],
      indexR: [0, 0, -90],
      thighL: [0, 0, 6],
      thighR: [0, 0, 6],
      head: [4, 0, 0],
    },
    allin: {
      lift: -0.05,
      hips: [0, -12, 0],
      spine: [14, 0, 0],
      chest: [6, 22, 0],
      neck: [6, -10, 0],
      head: [8, -14, 4],
      shoulderR: [-84, -6, 6],
      elbowR: [-8, 0, 0],
      fingersR: [0, 0, -105],
      indexR: [0, 0, 0],
      thumbR: [-30, 0, -25],
      shoulderL: [-30, 0, 30],
      elbowL: [-70, 0, 0],
      fingersL: [0, 0, 8],
      thighL: [-30, 0, 16],
      kneeL: [36, 0, 0],
      thighR: [18, 0, 12],
      kneeR: [22, 0, 0],
    },
    win: {
      hips: [0, 6, 0],
      spine: [-9, 0, 0],
      chest: [-4, -8, 4],
      neck: [-2, 0, 0],
      head: [-4, 8, 6],
      shoulderL: [-40, 0, 72],
      elbowL: [-28, 0, 0],
      fingersL: [0, 0, 10],
      shoulderR: [-40, 0, 72],
      elbowR: [-28, 0, 0],
      fingersR: [0, 0, 10],
      thighL: [-6, 0, 18],
      thighR: [0, 0, 16],
      kneeR: [10, 0, 0],
    },
    win2: {
      hips: [0, 10, 0],
      spine: [-4, 0, 0],
      chest: [0, -10, 0],
      head: [10, 8, 0],
      shoulderL: [-72, 0, -34],
      elbowL: [-104, 46, 0],
      shoulderR: [-66, 0, -30],
      elbowR: [-100, 40, 0],
      fingersL: [0, 0, -100],
      fingersR: [0, 0, -100],
      indexL: [0, 0, -100],
      indexR: [0, 0, -100],
      thighL: [-6, 0, 20],
      thighR: [-6, 0, 20],
    },
  };
  return { J, tip: ember, smoke: ember, poses, height: 1.98 };
}

/* ───────────────────────── 1 刃 · yakuza enforcer ───────────────────────── */

function buildBlade(c: Ctx): Built {
  const { b } = c;
  const black = '#0d0c12';
  const shirt = '#f2f0ea';
  const skin = '#e2b090';
  const tat = b.mode === 'toon' ? tattooTexture() : undefined;
  const J = humanoid(b, {
    female: false,
    sh: 1.16,
    lim: 1.1,
    legLen: 1.05,
    waist: 0.9,
    skin,
    chest: skin,
    abdomen: skin,
    pelvis: black,
    upperArm: shirt,
    foreArm: skin,
    hand: skin,
    thigh: black,
    shin: black,
    shoe: '#09080b',
    chestMap: tat,
  });
  const h = buildHead(c, J, {
    key: 'blade',
    spec: { female: false, jaw: 0.75, age: 0.15, nose: 1.0, brow: 1.1, width: 0.98 },
    look: { skin, brow: '#0e0a0c', browStyle: 'angry', browThick: 1.35, stubble: 0.3, age: 0.15 },
    eye: { female: false, iris: '#2a1a14', narrow: 0.5 },
    glasses: true,
  });
  if (tat) {
    for (const [, k] of SIDES) b.add(J[`elbow${k}`], limb(0.2, 0.048 * 1.12, 0.04 * 1.12), b.mat('#ffffff', { map: tat }), [0, -0.02, 0]);
  }
  for (const [s] of SIDES) {
    b.chain(
      J.chest,
      [0.1 * s, 0.32, 0.06],
      [0, 0, 14 * s],
      2,
      0.24,
      (_k, jt) => b.add(jt, slab(0.25, 0.08, 0.07, 0.012), b.mat(shirt)),
      { amp: 0.05, freq: 3, phase: s, axis: 'z', whip: 1 },
    );
  }
  b.add(J.hips, new THREE.TorusGeometry(0.15, 0.016, 6, 26), b.mat('#2a1c14'), [0, 0.05, 0], [90, 0, 0]);
  b.add(J.chest, new THREE.CylinderGeometry(0.22, 0.29, 0.56, 26, 1, true, 1.0, Math.PI * 2 - 2.0), b.mat(black, { side: THREE.DoubleSide }), [0, 0.07, -0.04]);
  b.add(J.chest, new THREE.CylinderGeometry(0.13, 0.2, 0.12, 20, 1, true, 0.9, Math.PI * 2 - 1.8), b.mat(black, { side: THREE.DoubleSide }), [0, 0.36, -0.03], [-8, 0, 0]);
  for (const [s] of SIDES) {
    b.chain(
      J.chest,
      [0.3 * s, 0.28, -0.02],
      [4, 0, 6 * s],
      3,
      0.18,
      (_k, jt) => b.add(jt, slab(0.19, 0.085, 0.075, 0.03), b.mat(black)),
      { amp: 0.12, freq: 2.6, phase: s * 2, axis: 'xz', whip: 1.6 },
    );
  }
  wolfCut(b, J, h, hairMaterials(b, '#0c0b10', '#7f8fb8'));
  {
    const m = h.probe(-0.008, h.L.mouthY).p;
    b.add(J.head, new THREE.CylinderGeometry(0.0022, 0.0022, 0.07, 6), b.mat('#e7d3a0'), [m.x - 0.012, m.y - 0.003, m.z + 0.022], [80, -30, 0], { outline: false });
  }
  const kn = b.pivot(J.handR, [0, -0.06, 0.012], [90, 0, 0]);
  b.add(kn, new THREE.CylinderGeometry(0.016, 0.016, 0.15, 8), b.mat('#e4d4b0'), [0, -0.01, 0]);
  b.add(kn, new THREE.BoxGeometry(0.01, 0.3, 0.03), b.mat('#eef2f8', { emissive: '#30384a' }), [0, 0.22, 0]);
  const tip = b.pivot(kn, [0, 0.37, 0]);
  if (b.mode === 'toon') {
    const g = glowSprite('#ffffff', 0.08, 0.7);
    tip.add(g);
    c.props.push(g);
  }

  const poses: HeroModel['poses'] = {
    idle: {
      shoulderL: [4, 0, 8],
      elbowL: [-10, 0, 0],
      fingersL: [0, 0, -60],
      shoulderR: [-10, 0, 8],
      elbowR: [-30, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -100],
      thighL: [0, 0, 6],
      thighR: [-4, 0, 4],
      kneeR: [8, 0, 0],
      head: [6, 0, 0],
    },
    allin: {
      lift: -0.12,
      hips: [8, 24, 0],
      spine: [18, 0, 0],
      chest: [8, -24, 0],
      neck: [-6, 0, 0],
      head: [-10, -10, 0],
      shoulderR: [-120, 0, 30],
      elbowR: [-120, 0, 0],
      handR: [60, 0, 0],
      fingersR: [0, 0, -105],
      indexR: [0, 0, -105],
      shoulderL: [-74, 0, 16],
      elbowL: [-14, 0, 0],
      fingersL: [0, 0, 10],
      indexL: [0, 0, 14],
      thighL: [-48, 0, 22],
      kneeL: [70, 0, 0],
      thighR: [30, 0, 18],
      kneeR: [44, 0, 0],
    },
    win: {
      hips: [0, -20, 0],
      spine: [-10, 0, 0],
      chest: [-4, -32, 4],
      neck: [-2, 16, 0],
      head: [-5, 18, 6],
      shoulderR: [-84, 24, 4],
      elbowR: [-6, 0, 0],
      handR: [-80, 0, 0],
      fingersR: [0, 0, -105],
      indexR: [0, 0, -105],
      shoulderL: [-138, 0, 14],
      elbowL: [-132, 0, 0],
      handL: [0, 0, -34],
      fingersL: [0, 0, 18],
      thighL: [-14, 0, 20],
      kneeL: [10, 0, 0],
      thighR: [6, 0, 16],
      kneeR: [24, 0, 0],
    },
    win2: {
      hips: [0, 30, 0],
      chest: [-6, 30, 0],
      head: [6, -34, 0],
      shoulderL: [10, 0, 12],
      elbowL: [-10, 0, 0],
      shoulderR: [10, 0, 12],
      elbowR: [-30, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -100],
      thighL: [-6, 0, 14],
      thighR: [4, 0, 10],
    },
  };
  return { J, tip, poses, height: 2.0 };
}

/* ───────────────────────── 2 蝶姐 · boss lady ───────────────────────── */

function buildButterfly(c: Ctx): Built {
  const { b } = c;
  const black = '#120a0e';
  const red = '#c8102e';
  const gold = '#ffcf3a';
  const skin = '#f4dccc';
  const J = humanoid(b, {
    female: true,
    sh: 0.86,
    lim: 0.82,
    legLen: 1.06,
    bust: false,
    skin,
    chest: skin,
    abdomen: black,
    pelvis: black,
    upperArm: black,
    foreArm: black,
    hand: skin,
    thigh: black,
    shin: black,
    shoe: '#1a0a0e',
  });
  const h = buildHead(c, J, {
    key: 'butterfly',
    spec: { female: true, jaw: 0.1, nose: 0.86, lips: 1.12, width: 0.98 },
    look: { skin, brow: '#160a0c', browStyle: 'arched', browThick: 0.75, lips: '#a50a24', shadow: '#8a1030', blush: 0.22, smirk: true, mole: [-0.019, -0.052] },
    eye: { female: true, iris: '#5a1a1c', liner: true, lashes: true, narrow: 0.25, irisSize: 1.08 },
    flare: '#ff3a5a',
  });
  const bod = new THREE.SphereGeometry(1, 26, 14, 0, Math.PI * 2, 1.05, 2.0);
  bod.scale(0.165, 0.2, 0.12);
  b.add(J.chest, bod, b.mat(black), [0, 0.13, 0]);
  b.add(J.chest, new THREE.TorusGeometry(0.15, 0.012, 6, 30), b.mat(red), [0, 0.22, 0.0], [92, 0, 0]);
  const bf = new THREE.Shape();
  bf.moveTo(0, 0);
  bf.bezierCurveTo(0.03, 0.04, 0.045, 0.01, 0.02, -0.005);
  bf.bezierCurveTo(0.035, -0.03, 0.01, -0.035, 0, -0.005);
  bf.bezierCurveTo(-0.01, -0.035, -0.035, -0.03, -0.02, -0.005);
  bf.bezierCurveTo(-0.045, 0.01, -0.03, 0.04, 0, 0);
  b.add(J.chest, new THREE.ShapeGeometry(bf, 6), b.basic(red), [0.11, 0.27, 0.07], [-30, 30, 10], { outline: false });
  b.add(J.spine, new THREE.CylinderGeometry(0.112, 0.118, 0.13, 22), b.mat(gold), [0, 0.08, 0]);
  b.add(J.spine, new THREE.TorusGeometry(0.116, 0.007, 6, 26), b.mat(red), [0, 0.08, 0], [90, 0, 0], { outline: false });
  b.add(J.spine, ellipsoid(0.09, 0.06, 0.04), b.mat(gold), [0, 0.08, -0.12]);
  const sk = new THREE.LatheGeometry(
    [
      new THREE.Vector2(0.001, 0.06),
      new THREE.Vector2(0.17, 0.05),
      new THREE.Vector2(0.18, -0.2),
      new THREE.Vector2(0.17, -0.55),
      new THREE.Vector2(0.2, -0.88),
      new THREE.Vector2(0.21, -0.9),
    ],
    26,
  );
  b.add(J.hips, sk, b.mat(black, { side: THREE.DoubleSide }));
  b.add(J.hips, new THREE.TorusGeometry(0.2, 0.016, 6, 28), b.mat(red), [0, -0.87, 0], [90, 0, 0], { outline: false });
  for (const [s, k] of SIDES) {
    b.chain(
      J[`shoulder${k}`],
      [0, -0.24, -0.02],
      [0, 0, 0],
      3,
      0.13,
      (i, jt) => b.add(jt, slab(0.14, 0.14 + i * 0.02, 0.16 + i * 0.02, 0.018), b.mat(i === 2 ? red : black)),
      { amp: 0.12, freq: 2.4, phase: s, axis: 'xz', whip: 1.5 },
    );
  }
  {
    const hm = hairMaterials(b, '#0d080b', '#b28aa0');
    const bunAt = scalpPoint(h.scalp, 180, 38).add(new THREE.Vector3(0, 0.01, -0.01));
    gathered(b, J, h, hm, bunAt, {
      hairline: [
        [0, 36],
        [40, 30],
        [70, 17],
        [95, 13],
        [125, -8],
        [180, -32],
      ],
      rows: 3,
      seed: 9,
    });
    // coiled bun
    b.add(J.head, ellipsoid(0.044, 0.036, 0.034), hm.strand, [bunAt.x, bunAt.y + 0.006, bunAt.z - 0.022]);
    b.add(J.head, new THREE.TorusGeometry(0.036, 0.011, 12, 32), hm.strand, [bunAt.x, bunAt.y + 0.004, bunAt.z - 0.012], [-20, 0, 0]);
    for (const [s] of SIDES) {
      b.add(J.head, new THREE.CylinderGeometry(0.0028, 0.0028, 0.17, 8), b.mat(gold, { gloss: 1.2, shin: 70 }), [bunAt.x + 0.01 * s, bunAt.y + 0.02, bunAt.z - 0.02], [0, 0, 62 * s], { outline: false });
      b.add(J.head, ellipsoid(0.007, 0.007, 0.007, 10, 8), b.mat(red), [bunAt.x + 0.083 * s, bunAt.y + 0.06, bunAt.z - 0.02], [0, 0, 0], { outline: false });
    }
    // red silk flower behind the left temple
    const fl = scalpPoint(h.scalp, 60, 34);
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2;
      b.add(J.head, ellipsoid(0.015, 0.009, 0.004, 12, 8), b.mat(red, { gloss: 0.5 }), [fl.x + Math.cos(a) * 0.012, fl.y + Math.sin(a) * 0.012, fl.z + 0.004], [0, 50, (a * 180) / Math.PI], { outline: false });
    }
    b.add(J.head, ellipsoid(0.006, 0.006, 0.006, 10, 8), b.mat(gold), [fl.x, fl.y, fl.z + 0.008], [0, 0, 0], { outline: false });
    // two loose locks framing the face
    const locks: THREE.BufferGeometry[] = [];
    for (const s of [1, -1]) {
      for (let i = 0; i < 2; i++) {
        const st = scalpPoint(h.scalp, s * (66 + i * 6), 26 - i * 4);
        const pts = comb(h.scalp, st, {
          steps: 12,
          step: 0.013,
          flow: () => new THREE.Vector3(0, -1, 0.2),
          lift: () => 0.004,
          freeBelow: h.scalp.c.y - 0.01,
          fall: (_p, k) => new THREE.Vector3(Math.sin(k * 7 + i) * 0.35 * s, -1, 0.12),
        });
        locks.push(strandGeometry(pts, { width: 0.008, flat: 0.5, center: h.scalp.c.clone().setZ(h.scalp.c.z - 0.05) }));
      }
    }
    b.add(J.head, mergeStrands(locks), hm.strand);
  }
  const pipe = b.pivot(J.handR, [0, -0.06, 0.012], [90, 0, 0]);
  b.add(pipe, new THREE.CylinderGeometry(0.0055, 0.0055, 0.42, 6), b.mat('#1a0a0e'), [0, 0.1, 0]);
  b.add(pipe, new THREE.CylinderGeometry(0.009, 0.007, 0.05, 8), b.mat(gold), [0, -0.12, 0]);
  b.add(pipe, new THREE.CylinderGeometry(0.014, 0.009, 0.03, 8), b.mat(gold), [0, 0.31, 0.008]);
  const bowl = b.pivot(pipe, [0, 0.33, 0.01]);
  if (b.mode === 'toon') {
    const g = glowSprite('#ff6a2a', 0.06, 0.9);
    bowl.add(g);
    c.props.push(g);
  }

  const poses: HeroModel['poses'] = {
    idle: {
      shoulderR: [-30, 0, 12],
      elbowR: [-100, 0, 0],
      handR: [-10, 0, 0],
      fingersR: [0, 0, -95],
      indexR: [0, 0, -95],
      shoulderL: [-10, 0, 10],
      elbowL: [-60, 0, 0],
      fingersL: [0, 0, -20],
      hips: [0, 0, -5],
      head: [-2, -6, 4],
      thighR: [-6, 0, 2],
      kneeR: [10, 0, 0],
    },
    allin: {
      hips: [0, -10, -7],
      spine: [-6, 0, 0],
      chest: [0, 22, 5],
      neck: [-3, -8, 0],
      head: [-8, -12, 4],
      shoulderR: [-82, 10, 8],
      elbowR: [-10, 0, 0],
      handR: [-80, 0, 0],
      fingersR: [0, 0, -95],
      indexR: [0, 0, -95],
      shoulderL: [6, 0, 32],
      elbowL: [-100, -40, 0],
      handL: [0, 0, -30],
      thighL: [-8, 0, 6],
      thighR: [2, 0, 4],
      kneeR: [14, 0, 0],
    },
    win: {
      hips: [0, 16, 8],
      spine: [-10, 0, 0],
      chest: [-6, -26, 0],
      neck: [-4, 10, 0],
      head: [-6, 16, 8],
      shoulderR: [-120, 0, 26],
      elbowR: [-110, 0, 0],
      handR: [-20, 0, 0],
      fingersR: [0, 0, -95],
      indexR: [0, 0, -95],
      shoulderL: [-20, 0, 70],
      elbowL: [-24, 0, 0],
      fingersL: [0, 0, 14],
      thighL: [-6, 0, 6],
      thighR: [6, 0, 6],
    },
    win2: {
      hips: [0, 14, 6],
      chest: [0, -24, 0],
      head: [-10, 22, 10],
      shoulderR: [-70, 0, -20],
      elbowR: [-110, 30, 0],
      fingersR: [0, 0, -95],
      indexR: [0, 0, -95],
      shoulderL: [-60, 0, -24],
      elbowL: [-120, 40, 0],
      fingersL: [0, 0, 10],
    },
  };
  return { J, tip: bowl, smoke: bowl, poses, height: 2.0 };
}

/* ───────────────────────── 3 红玫 · femme fatale gunslinger ───────────────────────── */

function pistol(b: Builder, hand: THREE.Object3D): THREE.Object3D {
  const gold = '#ffcf3a';
  const p = b.pivot(hand, [0, -0.05, 0.02]);
  b.add(p, new THREE.BoxGeometry(0.024, 0.06, 0.04), b.mat('#2a1408'), [0, -0.005, -0.012]);
  b.add(p, new THREE.BoxGeometry(0.028, 0.2, 0.045), b.mat(gold), [0, -0.07, 0.03]);
  b.add(p, new THREE.CylinderGeometry(0.011, 0.011, 0.06, 8), b.mat('#b88a1a'), [0, -0.19, 0.038]);
  return b.pivot(p, [0, -0.22, 0.038]);
}

function buildRose(c: Ctx): Built {
  const { b } = c;
  const red = '#d40f2a';
  const gold = '#ffcf3a';
  const skin = '#f2d2bd';
  const J = humanoid(b, {
    female: true,
    sh: 0.84,
    lim: 0.8,
    legLen: 1.1,
    skin,
    chest: red,
    abdomen: red,
    pelvis: red,
    upperArm: skin,
    foreArm: skin,
    hand: skin,
    thigh: skin,
    shin: skin,
    shoe: '#0c0608',
  });
  const h = buildHead(c, J, {
    key: 'rose',
    spec: { female: true, jaw: 0.15, nose: 0.84, lips: 1.25, width: 0.97 },
    look: { skin, brow: '#3a1410', browStyle: 'arched', browThick: 0.7, lips: '#c8001e', shadow: '#9a4a24', blush: 0.24 },
    eye: { female: true, iris: '#8a5216', liner: true, lashes: true, irisSize: 1.12 },
    flare: '#ffd34d',
  });
  b.add(J.chest, new THREE.CylinderGeometry(0.05, 0.06, 0.07, 16), b.mat(red), [0, 0.32, 0]);
  b.add(J.chest, new THREE.TorusGeometry(0.052, 0.006, 6, 20), b.mat(gold), [0, 0.355, 0], [90, 0, 0], { outline: false });
  for (let i = 0; i < 4; i++) {
    b.add(J.chest, ellipsoid(0.016, 0.008, 0.006, 8, 6), b.mat(gold), [0.03 + i * 0.022, 0.27 - i * 0.04, 0.1 - i * 0.004], [0, 0, -30], { outline: false });
  }
  b.add(J.chest, slab(0.2, 0.012, 0.012, 0.008), b.mat(gold), [0.02, 0.31, 0.105], [0, 0, 32], { outline: false });
  for (const [z, rx, i] of [
    [0.1, -4, 0],
    [-0.1, 6, 1],
  ] as const) {
    b.chain(
      J.hips,
      [0, -0.02, z],
      [rx, 0, 0],
      3,
      0.2,
      (k, jt) => {
        b.add(jt, slab(0.21, 0.2 - k * 0.01, 0.19 - k * 0.01, 0.014), b.mat(red));
        if (k === 2) b.add(jt, slab(0.012, 0.18, 0.18, 0.016), b.mat(gold), [0, -0.2, 0], [0, 0, 0], { outline: false });
      },
      { amp: 0.07, freq: 2.8, phase: i, axis: 'x', whip: 1.4 },
    );
  }
  for (const [, k] of SIDES) {
    b.add(J[`elbow${k}`], new THREE.TorusGeometry(0.036, 0.007, 6, 16), b.mat(gold), [0, -0.21, 0], [90, 0, 0], { outline: false });
  }
  const hm = hairMaterials(b, '#4a0c14', '#ff9a7a');
  sidePart(b, J, h, hm);
  for (let i = 0; i < 8; i++) {
    const t = i / 7 - 0.5;
    b.chain(
      J.head,
      [t * 0.18, 0.15 - Math.abs(t) * 0.05, -0.07 + Math.abs(t) * 0.04],
      [12, 0, t * 34],
      6,
      0.1,
      (k, jt) => b.add(jt, clumpGeometry(0.1, 0.05 - k * 0.004, i * 10 + k, 0.006), hm.strand, [Math.sin(k * 1.4) * 0.012, 0, 0], [0, 0, Math.sin(k * 1.6 + i) * 14]),
      { amp: 0.07, freq: 2.1, phase: i * 0.7, axis: 'xz', whip: 1.4, bend: 3 },
    );
  }
  const tipR = pistol(b, J.handR);
  const tipL = pistol(b, J.handL);

  const poses: HeroModel['poses'] = {
    idle: {
      shoulderR: [-10, 0, 10],
      elbowR: [-24, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -20],
      shoulderL: [-10, 0, 10],
      elbowL: [-24, 0, 0],
      fingersL: [0, 0, -100],
      indexL: [0, 0, -20],
      hips: [0, 0, -7],
      thighR: [-10, 0, 0],
      kneeR: [16, 0, 0],
      head: [-4, -6, 6],
    },
    allin: {
      hips: [0, 0, -6],
      spine: [-4, 0, 0],
      head: [-6, 0, 8],
      shoulderR: [-86, -22, 0],
      elbowR: [-8, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -30],
      shoulderL: [-86, -22, 0],
      elbowL: [-8, 0, 0],
      fingersL: [0, 0, -100],
      indexL: [0, 0, -30],
      thighL: [-14, 0, 12],
      thighR: [-4, 0, 10],
      kneeR: [12, 0, 0],
    },
    win: {
      hips: [0, 18, -10],
      spine: [-8, 0, 0],
      chest: [-4, -20, 6],
      neck: [-2, 10, 0],
      head: [-5, 14, 8],
      shoulderR: [-176, 0, 6],
      elbowR: [-10, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -30],
      shoulderL: [-84, 20, 6],
      elbowL: [-6, 0, 0],
      fingersL: [0, 0, -100],
      indexL: [0, 0, -30],
      thighL: [-34, 0, 18],
      kneeL: [20, 0, 0],
      footL: [-20, 0, 0],
      thighR: [6, 0, 6],
    },
    win2: {
      hips: [0, -16, 10],
      chest: [0, 26, 0],
      head: [-10, -22, -8],
      shoulderR: [-150, 0, -10],
      elbowR: [-120, 0, 0],
      fingersR: [0, 0, -100],
      indexR: [0, 0, -30],
      shoulderL: [-30, 0, 40],
      elbowL: [-60, 0, 0],
      fingersL: [0, 0, -100],
      indexL: [0, 0, -30],
      thighL: [-10, 0, 8],
      thighR: [8, 0, 8],
      kneeR: [18, 0, 0],
    },
  };
  return { J, tip: tipR, tip2: tipL, poses, height: 2.06 };
}

/* ───────────────────────── 99 莉莎 · casino dealer ───────────────────────── */

/** Chest shell with a deep V cut out of the front (fitted waistcoat). */
function vestGeometry(rx: number, ry: number, rz: number, apexY: number, slope: number): THREE.BufferGeometry {
  const src = new THREE.SphereGeometry(1, 44, 26, 0, Math.PI * 2, 0.34, Math.PI - 0.34).toNonIndexed();
  src.scale(rx, ry, rz);
  const P = src.attributes.position as THREE.BufferAttribute;
  const N = src.attributes.normal as THREE.BufferAttribute;
  const U = src.attributes.uv as THREE.BufferAttribute;
  const pos: number[] = [];
  const nor: number[] = [];
  const uv: number[] = [];
  for (let i = 0; i < P.count; i += 3) {
    const cx = (P.getX(i) + P.getX(i + 1) + P.getX(i + 2)) / 3;
    const cy = (P.getY(i) + P.getY(i + 1) + P.getY(i + 2)) / 3;
    const cz = (P.getZ(i) + P.getZ(i + 1) + P.getZ(i + 2)) / 3;
    const cut = cz > 0 && cy > apexY && Math.abs(cx) < (cy - apexY) * slope;
    if (cut) continue;
    for (let k = 0; k < 3; k++) {
      pos.push(P.getX(i + k), P.getY(i + k), P.getZ(i + k));
      nor.push(N.getX(i + k), N.getY(i + k), N.getZ(i + k));
      uv.push(U.getX(i + k), U.getY(i + k));
    }
  }
  src.dispose();
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return g;
}

function buildDealer(c: Ctx): Built {
  const { b } = c;
  const black = '#0e0c14';
  const satin = '#3a3446';
  const shirt = '#fbfaf6';
  const cuff = '#e4e0da';
  const red = '#c8102e';
  const gold = '#ffcf3a';
  const skin = '#f3cdb2';
  const J = humanoid(b, {
    female: true,
    slim: true,
    sh: 0.8,
    lim: 0.78,
    legLen: 1.08,
    waist: 0.82,
    skin,
    chest: shirt,
    abdomen: black,
    pelvis: black,
    upperArm: shirt,
    foreArm: skin,
    hand: skin,
    thigh: '#1c1720',
    shin: '#1c1720',
    shoe: '#0c0608',
  });
  const h = buildHead(c, J, {
    key: 'dealer',
    spec: { female: true, jaw: 0.1, nose: 0.82, lips: 1.15, width: 0.96 },
    look: { skin, brow: '#2a160e', browStyle: 'arched', browThick: 0.7, lips: '#b8082a', shadow: '#6a2a3c', blush: 0.2, smirk: true, mole: [0.034, -0.026] },
    eye: { female: true, iris: '#4a2412', liner: true, lashes: true, irisSize: 1.12 },
    flare: '#fff1b0',
  });

  // fitted black waistcoat: deep V, satin lapels, gold buttons + badge
  b.add(J.chest, vestGeometry(0.158, 0.188, 0.122, -0.11, 0.62), b.mat(black, { side: THREE.DoubleSide }), [0, 0.12, 0]);
  for (const [s] of SIDES) {
    b.add(J.chest, slab(0.2, 0.026, 0.012, 0.012), b.mat(satin, { emissive: '#14101c' }), [0.052 * s, 0.29, 0.1], [-14, 0, 17 * s], { outline: false });
  }
  for (let i = 0; i < 3; i++) {
    b.add(J.spine, ellipsoid(0.009, 0.009, 0.006, 8, 6), b.mat(gold, { emissive: '#4a3000' }), [0, 0.2 - i * 0.055, 0.074 - i * 0.003], [0, 0, 0], { outline: false });
  }
  b.add(J.chest, new THREE.BoxGeometry(0.05, 0.016, 0.006), b.mat(gold, { emissive: '#5a3a00' }), [-0.085, 0.215, 0.098], [0, -24, 0]);
  // shirt collar + red bow tie
  for (const [s] of SIDES) {
    b.add(J.chest, new THREE.ConeGeometry(0.02, 0.05, 3), b.mat(shirt), [0.026 * s, 0.312, 0.05], [-70, 0, 140 * s], { outline: false });
    b.add(J.chest, ellipsoid(0.03, 0.017, 0.013, 10, 6), b.mat(red), [0.024 * s, 0.305, 0.072], [0, 14 * s, 16 * s]);
  }
  b.add(J.chest, ellipsoid(0.011, 0.011, 0.012, 8, 6), b.mat(red), [0, 0.305, 0.08]);
  // rolled shirt sleeves to mid-forearm with a folded cuff
  for (const [, k] of SIDES) {
    b.add(J[`elbow${k}`], limb(0.1, 0.04, 0.036), b.mat(shirt), [0, 0.01, 0]);
    b.add(J[`elbow${k}`], new THREE.CylinderGeometry(0.039, 0.041, 0.034, 16), b.mat(cuff), [0, -0.1, 0]);
    b.add(J[`elbow${k}`], new THREE.TorusGeometry(0.039, 0.004, 6, 18), b.mat('#b9b2a8'), [0, -0.084, 0], [90, 0, 0], { outline: false });
    // thin gold bracelet / watch
    b.add(J[`hand${k}`], new THREE.TorusGeometry(0.027, 0.004, 6, 16), b.mat(gold), [0, 0.008, 0], [90, 0, 0], { outline: false });
  }
  // pencil skirt
  const sk = new THREE.LatheGeometry(
    [new THREE.Vector2(0.001, 0.05), new THREE.Vector2(0.17, 0.04), new THREE.Vector2(0.175, -0.2), new THREE.Vector2(0.15, -0.46), new THREE.Vector2(0.001, -0.47)],
    24,
  );
  b.add(J.hips, sk, b.mat(black));
  // sleek hair swept into a high ponytail, side fringe, gold hairpin
  const hm = hairMaterials(b, '#160c12', '#c9a0b8');
  const tie = scalpPoint(h.scalp, 180, 52);
  gathered(b, J, h, hm, tie, {
    hairline: [
      [0, 37],
      [40, 31],
      [70, 18],
      [95, 14],
      [125, -8],
      [180, -30],
    ],
    rows: 3,
    seed: 21,
    fringe: 'left',
  });
  b.add(J.head, new THREE.TorusGeometry(0.017, 0.007, 10, 24), b.mat(gold, { gloss: 1.2, shin: 70 }), [tie.x, tie.y - 0.004, tie.z - 0.01], [60, 0, 0]);
  b.add(J.head, ellipsoid(0.008, 0.008, 0.008, 10, 8), b.mat(red, { gloss: 0.8 }), [tie.x + 0.016, tie.y + 0.006, tie.z - 0.006], [0, 0, 0], { outline: false });
  b.chain(
    J.head,
    [tie.x, tie.y - 0.004, tie.z - 0.02],
    [146, 0, 0],
    8,
    0.078,
    (k, jt) => {
      b.add(jt, clumpGeometry(0.08, 0.06 - k * 0.005, 40 + k, 0.004), hm.strand, [0, 0, 0]);
    },
    { amp: 0.12, freq: 2.2, phase: 0.3, axis: 'xz', whip: 1.8, bend: -20 },
  );
  // drop earrings with glints
  for (const [s] of SIDES) {
    const lobe = h.lobes[s > 0 ? 0 : 1];
    b.add(J.head, ellipsoid(0.0035, 0.0035, 0.0035, 10, 8), b.mat(gold, { gloss: 1.2, shin: 70 }), [lobe.x, lobe.y, lobe.z], [0, 0, 0], { outline: false });
    b.add(J.head, ellipsoid(0.005, 0.014, 0.005, 12, 10), b.mat(gold, { emissive: '#5a3a00', gloss: 1.2, shin: 70 }), [lobe.x, lobe.y - 0.018, lobe.z], [0, 0, 0], { outline: false });
    if (b.mode === 'toon') {
      const g = glowSprite('#fff1b0', 0.045, 0.75);
      const lobe = h.lobes[s > 0 ? 0 : 1];
      g.position.set(lobe.x, lobe.y - 0.02, lobe.z + 0.008);
      J.head.add(g);
      c.props.push(g);
    }
  }
  const tip = b.pivot(J.handR, [0, -0.1, 0]);

  const idle: Pose = {
    shoulderL: [-14, 0, 10],
    elbowL: [-46, 0, 0],
    handL: [0, 0, 8],
    fingersL: [0, 0, -14],
    indexL: [0, 0, -8],
    shoulderR: [-14, 0, 10],
    elbowR: [-46, 0, 0],
    handR: [0, 0, 8],
    fingersR: [0, 0, -14],
    indexR: [0, 0, -8],
    hips: [0, 0, -5],
    chest: [-3, 0, 2],
    head: [-3, -6, 5],
    thighR: [-4, 0, 0],
    kneeR: [8, 0, 0],
  };
  const gasp: Pose = {
    spine: [-6, 0, 0],
    head: [-10, 0, 0],
    shoulderR: [-130, 0, -24],
    elbowR: [-140, 0, 0],
    handR: [0, 0, -10],
    fingersR: [0, 0, 6],
    shoulderL: [-30, 0, 10],
    elbowL: [-50, 0, 0],
    fingersL: [0, 0, 10],
  };
  const wink: Pose = {
    hips: [0, 0, -6],
    head: [0, -10, 14],
    shoulderR: [-150, 0, -14],
    elbowR: [-120, 0, 0],
    fingersR: [0, 0, -100],
    indexR: [0, 0, 0],
    shoulderL: [-22, 0, 4],
    elbowL: [-58, 0, 0],
  };
  const point: Pose = {
    chest: [0, -12, 0],
    head: [-6, 10, 10],
    shoulderR: [-86, 10, 4],
    elbowR: [-6, 0, 0],
    fingersR: [0, 0, -100],
    indexR: [0, 0, 0],
    shoulderL: [6, 0, 30],
    elbowL: [-100, -40, 0],
  };
  const poses: HeroModel['poses'] = {
    idle,
    allin: gasp,
    win: wink,
    win2: point,
    gasp,
    wink,
    point,
    shuffle: {
      spine: [6, 0, 0],
      head: [10, 0, 0],
      shoulderL: [-38, 0, -14],
      elbowL: [-78, 20, 0],
      fingersL: [0, 0, -40],
      shoulderR: [-38, 0, -14],
      elbowR: [-78, 20, 0],
      fingersR: [0, 0, -40],
    },
    deal: {
      chest: [0, -16, 0],
      head: [0, 10, 0],
      shoulderR: [-70, -30, 10],
      elbowR: [-20, 0, 0],
      handR: [-20, 0, 0],
      shoulderL: [-30, 0, 4],
      elbowL: [-70, 0, 0],
      fingersL: [0, 0, -40],
    },
    reveal: {
      chest: [0, 14, 0],
      head: [8, -10, 0],
      shoulderR: [-60, 30, 40],
      elbowR: [-14, 0, 0],
      handR: [0, 80, 0],
      fingersR: [0, 0, 6],
      shoulderL: [-24, 0, 6],
      elbowL: [-60, 0, 0],
    },
    announce: {
      spine: [-4, 0, 0],
      chest: [0, 10, 0],
      head: [-14, -6, 0],
      shoulderR: [-70, 20, 30],
      elbowR: [-10, 0, 0],
      handR: [0, 90, -20],
      fingersR: [0, 0, 8],
      shoulderL: [-26, 0, 4],
      elbowL: [-64, 0, 0],
    },
    celebrate: {
      head: [-10, -8, 8],
      chest: [-4, 0, 0],
      shoulderL: [-42, 0, -14],
      elbowL: [-92, 34, 0],
      fingersL: [0, 0, 6],
      shoulderR: [-42, 0, -14],
      elbowR: [-92, 34, 0],
      fingersR: [0, 0, 6],
    },
  };
  // keep the white shirt crisp under the screentone (lift its shadow band)
  for (const m of b.materials.values()) {
    const tm = m as THREE.MeshToonMaterial;
    if (tm.isMeshToonMaterial && tm.color.getHexString() === 'fbfaf6') tm.emissive.set('#45403c');
    
  }
  return { J, tip, poses, height: 2.04 };
}

const BUILDERS = [buildDragonBoss, buildBlade, buildButterfly, buildRose];

export function buildHero(id: number, mode: BuildMode): HeroModel {
  const def = getCharacter(id);
  const b = new Builder(mode, def.id === 99 ? '#ffcf3a' : def.color, 1.0);
  const c: Ctx = { b, glows: [], props: [], eyes: [], skins: new Set() };
  const build = def.id === 99 ? buildDealer : (BUILDERS[def.id] ?? BUILDERS[0]);
  const r = build(c);
  const root = r.J.root as THREE.Group;
  r.J.hips.userData.baseY = r.J.hips.position.y;
  for (const m of b.materials.values()) {
    const tm = m as THREE.MeshToonMaterial;
    if (!tm.isMeshToonMaterial || !c.skins.has(tm.color.getHexString())) continue;
    // body skin shares the face's clean anime ramp (no screentone)
    tm.gradientMap = softGradient(...skinRamp(!!c.skinFemale));
    const u = tm.userData.toonUniforms as { uSoft: { value: number }; uFlat: { value: number }; uShadowTint: { value: THREE.Color }; uRim: { value: number } } | undefined;
    if (u) {
      u.uSoft.value = 1;
      u.uFlat.value = 1;
      u.uRim.value = 0.22;
      u.uShadowTint.value.set(skinShadow(!!c.skinFemale));
    }
  }
  const materials: THREE.Material[] = [...b.materials.values()];
  if (b.outline) materials.push(b.outline);
  if (b.spirit) materials.push(b.spirit);
  return {
    id: def.id,
    root,
    joints: r.J,
    chains: b.chains,
    followers: b.followers,
    eyes: c.eyes,
    eyeGlows: c.glows,
    propGlows: c.props,
    poses: r.poses,
    height: r.height,
    tip: r.tip,
    tip2: r.tip2 ?? null,
    smoke: r.smoke ?? null,
    spiritMat: b.spirit,
    materials,
  };
}

/** Pose the model: blend `from`→`to` by k (k>1 overshoots), with breathing + cloth/hair motion. */
export function poseHero(m: HeroModel, from: Pose, to: Pose, k: number, t: number, whip: number): void {
  applyPose(m.joints, from, to, k);
  const la = from.lift ?? 0;
  const lb = to.lift ?? 0;
  m.joints.hips.position.y = m.joints.hips.userData.baseY + (la + (lb - la) * k);
  const br = Math.sin(t * 2.4);
  m.joints.chest.rotation.x += br * 0.018;
  m.joints.head.rotation.x -= br * 0.012;
  m.joints.chest.scale.set(1 + br * 0.008, 1 + br * 0.012, 1 + br * 0.01);
  updateChains(m.chains, t, whip);
  updateFollowers(m.followers);
}

/** Close eyes (0 open … 1 shut). Even-indexed eye meshes are the left eye. */
export function setEyes(m: HeroModel, shut: number, which: 'both' | 'left' | 'right' = 'both'): void {
  m.eyes.forEach((e, i) => {
    const isLeft = i % 2 === 0;
    const apply = which === 'both' || (which === 'left' ? isLeft : !isLeft);
    const base = (e.userData.baseScale as [number, number] | undefined) ?? [e.scale.x, 1];
    e.scale.y = base[1] * (apply ? Math.max(0.08, 1 - shut) : 1);
  });
}
