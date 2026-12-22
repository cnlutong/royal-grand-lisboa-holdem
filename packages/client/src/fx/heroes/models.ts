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
import { type HairMats, type HeadOut, buildHead, skinRamp, skinShadow, clumpGeometry, gathered, hairMaterials, sidePart, slickBack, wolfCut } from './heads.js';
import { cardBackTexture, cardFaceTexture, tattooTexture } from './textures.js';
import { glowSprite, softGradient } from './toon.js';
import { batchRig } from './batch.js';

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
  /** Main prop tip (cigar ember, tanto point, pipe bowl, right muzzle, dealer fingertips / card tip) */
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

function bodiceAt(inset: number): (az: number, y: number) => THREE.Vector3 {
  const CY = 0.13;
  const rx = 0.146 - inset;
  const ry = 0.174 - inset;
  const rz = 0.113 - inset;
  const bust = (x: number, y: number, front: number) => {
    let d = 0;
    for (const bx of [0.054, -0.054]) d += Math.exp(-(((x - bx) / 0.04) ** 2) - (((y - 0.118) / 0.046) ** 2));
    return front * (0.04 - inset * 0.5) * Math.min(1, d);
  };
  return (az, y) => {
    const r = Math.sqrt(Math.max(0, 1 - ((y - CY) / ry) ** 2));
    const x = rx * r * Math.sin(az);
    const front = Math.max(0, Math.cos(az));
    const z = rz * r * Math.cos(az) + bust(x, y, front);
    return new THREE.Vector3(x, y, z);
  };
}

/** Indexed grid surface: `pt(i, j)` for i ∈ [0, NA] (around), j ∈ [0, NV] (up). Outward = +i × +j. */
function gridSurface(NA: number, NV: number, pt: (i: number, j: number) => THREE.Vector3): THREE.BufferGeometry {
  const pos: number[] = [];
  const idx: number[] = [];
  for (let i = 0; i <= NA; i++) {
    for (let j = 0; j <= NV; j++) {
      const p = pt(i, j);
      pos.push(p.x, p.y, p.z);
    }
  }
  for (let i = 0; i < NA; i++) {
    for (let j = 0; j < NV; j++) {
      const a = i * (NV + 1) + j;
      const c = (i + 1) * (NV + 1) + j;
      idx.push(a, c, a + 1, c, c + 1, a + 1);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

/** Height of a neckline `top(x, z)` measured on the bodice surface at azimuth `az`. */
function necklineAt(at: (az: number, y: number) => THREE.Vector3, top: (x: number, z: number) => number, az: number, cap: number): number {
  let y = cap;
  for (let k = 0; k < 4; k++) {
    const p = at(az, y);
    y = Math.min(cap, top(p.x, p.z));
  }
  return y;
}

/**
 * Fitted bodice around the chest (chest-local): an ellipsoid with two soft bust
 * swells. `top(x, z)` cuts a smooth neckline (its rim is pushed to `rim`);
 * with `top = null` the surface runs up to the base of the neck (skin layer).
 */
function bodice(inset: number, top: ((x: number, z: number) => number) | null, rim: THREE.Vector3[] | null): THREE.BufferGeometry {
  const at = bodiceAt(inset);
  const CY = 0.13;
  const ry = 0.174 - inset;
  const NA = 72;
  const NV = 28;
  const y0 = CY - ry * 0.92;
  const cap = CY + ry * 0.9;
  const tops: number[] = [];
  for (let i = 0; i <= NA; i++) tops.push(top ? necklineAt(at, top, (i / NA) * Math.PI * 2, cap) : cap);
  return gridSurface(NA, NV, (i, j) => {
    const p = at((i / NA) * Math.PI * 2, y0 + (tops[i] - y0) * (j / NV));
    if (rim && j === NV && i < NA) rim.push(p.clone());
    return p;
  });
}

/** Sheer halter yoke: from the neckline up to the neck, narrowing toward the collar. */
function halterYoke(top: (x: number, z: number) => number): THREE.BufferGeometry {
  const at = bodiceAt(-0.0025);
  const cap = 0.13 + 0.1765 * 0.9;
  const NA = 26;
  const NV = 14;
  return gridSurface(NA, NV, (i, j) => {
    const u = (i / NA) * 2 - 1;
    const v = j / NV;
    const az = u * (0.98 * (1 - v) + 0.4 * v);
    const yb = necklineAt(at, top, az, cap) - 0.006;
    return at(az, yb + (cap - yb) * v);
  });
}

/** A seam line on the bodice surface at a fixed x, from y0 up to y1. */
function bodiceSeam(inset: number, x: number, y0: number, y1: number): THREE.CatmullRomCurve3 {
  const at = bodiceAt(inset);
  const pts: THREE.Vector3[] = [];
  for (let k = 0; k <= 8; k++) {
    const y = y0 + ((y1 - y0) * k) / 8;
    let lo = -1.4;
    let hi = 1.4;
    for (let n = 0; n < 24; n++) {
      const mid = (lo + hi) / 2;
      if (at(mid, y).x < x) lo = mid;
      else hi = mid;
    }
    pts.push(at((lo + hi) / 2, y));
  }
  return new THREE.CatmullRomCurve3(pts);
}

/**
 * Long, glossy S-waved hair that drapes over the shoulders. Strands are combed
 * over the scalp, then "fall" step by step and get pushed out of a few body
 * proxy ellipsoids (neck, chest, bust, shoulders), so they rest on the body
 * instead of cutting through it. Static, parented to the head.
 */
function glamWaves(b: Builder, J: Joints, h: HeadOut, m: { strand: THREE.Material }): void {
  const s = h.scalp;
  const inv = 1 / J.head.scale.x;
  const headY = J.neck.position.y + J.head.position.y; // chest-local
  const H = (x: number, y: number, z: number) => new THREE.Vector3(x, y - headY, z).multiplyScalar(inv);
  const R = (x: number, y: number, z: number) => new THREE.Vector3(x, y, z).multiplyScalar(inv);
  const M = 0.012;
  const sx = J.shoulderL.getWorldPosition(new THREE.Vector3()).x; // rig at rest, root at origin
  const proxies: Array<[THREE.Vector3, THREE.Vector3]> = [
    [H(0, 0.13, 0), R(0.15 + M, 0.18 + M, 0.116 + M)],
    [H(0, 0.33, -0.004), R(0.046 + M, 0.12, 0.05 + M)],
    [H(0.052, 0.118, 0.078), R(0.057 + M, 0.055 + M, 0.053 + M)],
    [H(-0.052, 0.118, 0.078), R(0.057 + M, 0.055 + M, 0.053 + M)],
    [H(sx, 0.235, 0), R(0.052 + M, 0.06 + M, 0.05 + M)],
    [H(-sx, 0.235, 0), R(0.052 + M, 0.06 + M, 0.05 + M)],
    [H(0.1, 0.24, -0.01), R(0.07 + M, 0.05 + M, 0.07 + M)],
    [H(-0.1, 0.24, -0.01), R(0.07 + M, 0.05 + M, 0.07 + M)],
  ];
  const push = (p: THREE.Vector3) => {
    for (const [c, r] of proxies) {
      const q = new THREE.Vector3((p.x - c.x) / r.x, (p.y - c.y) / r.y, (p.z - c.z) / r.z);
      const d = q.length();
      if (d < 1 && d > 1e-6) p.set(c.x + (q.x / d) * r.x, c.y + (q.y / d) * r.y, c.z + (q.z / d) * r.z);
    }
  };
  const rnd = (() => {
    let v = 97;
    return () => ((v = (v * 16807) % 2147483647) - 1) / 2147483646;
  })();
  const earY = s.c.y - 0.01;
  const list: THREE.BufferGeometry[] = [];
  const strand = (az: number, el: number, len: number, mode: 'back' | 'side' | 'front', width: number) => {
    const sgn = Math.sign(Math.sin((az * Math.PI) / 180)) || 1;
    const scalpPts = comb(s, scalpPoint(s, az, el), {
      steps: 18,
      step: 0.014,
      flow: (p) =>
        mode === 'front'
          ? new THREE.Vector3(0.9, -0.9, 0.05)
          : new THREE.Vector3((p.x - s.c.x) * 1.2, -1, (p.z - s.c.z) * 0.6),
      lift: (k) => 0.005 + 0.006 * k,
    });
    const pts: THREE.Vector3[] = [];
    for (const p of scalpPts) {
      pts.push(p);
      if (p.y < earY) break;
    }
    let p = pts[pts.length - 1].clone();
    let dir = p.clone().sub(pts[Math.max(0, pts.length - 2)]).normalize();
    const step = 0.014;
    const n = Math.round(len / step);
    const phase = rnd() * Math.PI * 2;
    const free: THREE.Vector3[] = [];
    for (let i = 0; i < n; i++) {
      const y = p.y;
      const want = new THREE.Vector3(0, -1, 0);
      if (mode === 'back') want.z -= 0.25;
      else if (mode === 'side') want.add(new THREE.Vector3(sgn * 0.1, 0, -0.32));
      else if (y > -0.06) want.add(new THREE.Vector3(sgn * 0.05, 0, 0.5));
      else want.z -= 0.04;
      dir.lerp(want.normalize(), 0.3).normalize();
      p = p.clone().addScaledVector(dir, step);
      push(p);
      free.push(p);
    }
    // glam S-waves: sideways offset growing along the free length
    free.forEach((q, i) => {
      const d = i * step;
      const out = new THREE.Vector3(q.x - s.c.x, 0, q.z - s.c.z).normalize();
      const side = new THREE.Vector3(-out.z, 0, out.x);
      const amp = 0.018 * Math.min(1, d / 0.08);
      q.addScaledVector(side, amp * Math.sin(d * 30 + phase)).addScaledVector(out, amp * 0.6 * Math.cos(d * 30 + phase));
      push(q);
    });
    const path = pts.concat(free);
    list.push(
      strandGeometry(path, {
        width,
        flat: 0.38,
        center: s.c,
        seg: Math.min(80, path.length * 2),
        profile: (t) => (t < 0.06 ? 0.7 + t * 5 : Math.max(0.08, 1 - Math.pow((t - 0.06) / 0.94, 2.2) * 0.92)),
      }),
    );
  };
  for (const [el, w] of [
    [46, 0.022],
    [26, 0.024],
    [6, 0.024],
    [-14, 0.022],
  ] as const) {
    for (let az = 62; az <= 180; az += 8.5) {
      for (const sg of [1, -1]) {
        if (sg < 0 && az > 176) continue;
        const a = sg * (az + (el % 20) * 0.3) + (rnd() - 0.5) * 3;
        const mode = Math.abs(a) > 112 ? 'back' : 'side';
        const len = (mode === 'back' ? 0.36 : 0.3) - el * 0.0008 + rnd() * 0.05;
        strand(a, el + (rnd() - 0.5) * 6, len, mode, w + rnd() * 0.004);
      }
    }
  }
  // the signature cascade sweeping off the side part over her left shoulder
  for (let i = 0; i < 12; i++) strand(34 + i * 2.6, 50 - i * 2.4, 0.3 + rnd() * 0.05, 'front', 0.02 + rnd() * 0.004);
  b.add(J.head, mergeStrands(list), m.strand);
}

/** 莉莎. `player` = fighter 4 (off duty at the table: a card between her fingers, gambler poses). */
function buildDealer(c: Ctx, player = false): Built {
  const { b } = c;
  const dress = '#0e080c';
  const red = '#c8102e';
  const gold = '#ffcf3a';
  const skin = '#f6d3bf';
  const J = humanoid(b, {
    female: true,
    slim: true,
    bust: false,
    sh: 0.82,
    lim: 0.78,
    legLen: 1.08,
    waist: 0.8,
    skin,
    chest: skin,
    abdomen: dress,
    pelvis: dress,
    upperArm: skin,
    foreArm: skin,
    hand: skin,
    thigh: skin,
    shin: '#e2b096',
    legR: 0.9,
    shoe: '#0a0508',
    nail: red,
  });
  const h = buildHead(c, J, {
    key: 'dealer',
    spec: { female: true, jaw: 0.05, nose: 0.8, lips: 1.25, width: 0.95 },
    look: { skin, brow: '#1e0e0c', browStyle: 'arched', browThick: 0.72, lips: '#c4002a', shadow: '#7a1838', blush: 0.26, smirk: true, mole: [0.024, -0.046] },
    eye: { female: true, iris: '#5a2414', liner: true, lashes: true, narrow: 0.18, irisSize: 1.14 },
    flare: '#fff1b0',
  });

  // ── glossy black leather corset bustier, sweetheart cups ──
  const leather = b.mat(dress, { rim: 0.5, rimColor: '#d8b0c4', gloss: 1.1, shin: 46, spec: '#fff4f8', shadowTint: '#5a4a66' });
  const seamMat = b.mat('#050205', { gloss: 0.6, shin: 40 });
  const neckline = (x: number, z: number): number => {
    const nx = Math.abs(x);
    const front = 0.15 + 0.014 * ((nx - 0.05) / 0.05) ** 2 - 0.022 * Math.exp(-((nx / 0.017) ** 2));
    const t = Math.max(0, Math.min(1, (z + 0.03) / 0.09));
    return 0.168 * (1 - t) + Math.min(0.184, front) * t;
  };
  const dressTop: THREE.Vector3[] = [];
  b.add(J.chest, bodice(0, neckline, dressTop), leather, [0, 0, 0], [0, 0, 0], { outline: false });
  b.add(J.chest, bodice(0.004, null, null), b.mat(skin), [0, 0, 0], [0, 0, 0], { outline: false });
  // bound edge along the neckline
  b.add(J.chest, new THREE.TubeGeometry(new THREE.CatmullRomCurve3(dressTop, true, 'centripetal'), 140, 0.0034, 6, true), seamMat, [0, 0, 0], [0, 0, 0], { outline: false });
  {
    const dip = dressTop.reduce((m, p) => (p.z > 0 && Math.abs(p.x) < Math.abs(m.x) ? p : m), dressTop[0]);
    // front zip from the sweetheart dip down to the waist
    b.add(J.chest, new THREE.TubeGeometry(bodiceSeam(-0.0012, 0, -0.03, dip.y - 0.002), 16, 0.0022, 5, false), b.mat('#b8b4c0', { gloss: 1.4, shin: 80 }), [0, 0, 0], [0, 0, 0], { outline: false });
    // cup seams + boning channels
    for (const s of [1, -1]) {
      b.add(J.chest, new THREE.TubeGeometry(bodiceSeam(-0.0008, 0.054 * s, 0.07, 0.145), 12, 0.0013, 4, false), seamMat, [0, 0, 0], [0, 0, 0], { outline: false });
      for (const x of [0.03, 0.085, 0.12]) {
        b.add(J.chest, new THREE.TubeGeometry(bodiceSeam(-0.0008, x * s, -0.028, x === 0.03 ? 0.07 : 0.12), 10, 0.0013, 4, false), seamMat, [0, 0, 0], [0, 0, 0], { outline: false });
      }
    }
    // cleavage line just above the dip
    const line = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0, dip.y - 0.004, dip.z + 0.001),
      new THREE.Vector3(0.0015, dip.y + 0.012, dip.z - 0.002),
      new THREE.Vector3(0.004, dip.y + 0.022, dip.z - 0.006),
    ]);
    b.add(J.chest, new THREE.TubeGeometry(line, 8, 0.0011, 4, false), b.basic('#b57a72'), [0, 0, 0], [0, 0, 0], { outline: false });
  }
  // sheer black mesh halter yoke with a high collar
  {
    const sheer = b.mat('#000000', { rim: 0.25, rimColor: '#6a4a5a', gloss: 0.25, shin: 24, spec: '#c8b0c0', shadowTint: '#000000' });
    if ((sheer as THREE.MeshToonMaterial).isMeshToonMaterial) {
      sheer.transparent = true;
      sheer.opacity = 0.62;
      sheer.depthWrite = false;
    }
    const yoke = b.add(J.chest, halterYoke(neckline), sheer, [0, 0, 0], [0, 0, 0], { outline: false });
    yoke.renderOrder = 2;
    const collar = b.add(J.neck, new THREE.CylinderGeometry(0.0425, 0.0445, 0.04, 28, 1, true), sheer, [0, 0.0, -0.002], [0, 0, 0], { outline: false });
    collar.renderOrder = 2;
    b.add(J.neck, new THREE.CylinderGeometry(0.0395, 0.041, 0.022, 28), leather, [0, 0.03, -0.002], [0, 0, 0], { outline: false });
  }
  // leather mini skirt
  const sk = new THREE.LatheGeometry(
    [
      new THREE.Vector2(0.001, -0.285),
      new THREE.Vector2(0.142, -0.28),
      new THREE.Vector2(0.158, -0.2),
      new THREE.Vector2(0.17, -0.1),
      new THREE.Vector2(0.168, -0.02),
      new THREE.Vector2(0.15, 0.06),
      new THREE.Vector2(0.001, 0.07),
    ],
    28,
  );
  sk.scale(1, 1, 0.76);
  b.add(J.hips, sk, b.mat(dress, { rim: 0.5, rimColor: '#d8b0c4', gloss: 0.45, shin: 26, spec: '#d8c8d0', shadowTint: '#5a4a66' }));
  b.add(J.spine, new THREE.TorusGeometry(0.077, 0.0035, 6, 28), seamMat, [0, 0.07, 0], [90, 0, 0], { outline: false, scale: [1, 0.74, 1] });

  // nude lace-top thigh-highs + black stilettos with red soles
  const nude = b.mat('#e2b096', { soft: 0.6, gloss: 0.5, shin: 30, spec: '#fff0e6', rim: 0.3 });
  const lace = b.mat('#d79e80', { soft: 0.6 });
  const thighLen = 0.5 * 1.08;
  for (const [, k] of SIDES) {
    const th = J[`thigh${k}`];
    const at = (t: number) => (0.082 * 0.9) * (1 - t) + (0.05 * 0.9) * t; // thigh radius along its length
    const t0 = 0.6;
    b.add(th, limb(thighLen * (1 - t0) + 0.01, at(t0) + 0.003, at(1) + 0.003, 20), nude, [0, -thighLen * t0, 0], [0, 0, 0], { outline: false });
    b.add(th, new THREE.CylinderGeometry(at(t0 - 0.05) + 0.0045, at(t0 + 0.05) + 0.0045, 0.055, 20), lace, [0, -thighLen * t0, 0], [0, 0, 0], { outline: false });
    b.add(th, new THREE.TorusGeometry(at(t0 - 0.05) + 0.0045, 0.0022, 5, 22), lace, [0, -thighLen * (t0 - 0.05), 0], [90, 0, 0], { outline: false });
    b.add(J[`foot${k}`], new THREE.BoxGeometry(0.05, 0.006, 0.09), b.mat(red), [0, -0.064, 0.05], [-14, 0, 0], { outline: false });
  }

  // jewellery: gold bangle + cocktail ring
  b.add(J.handR, new THREE.TorusGeometry(0.026, 0.0045, 6, 18), b.mat(gold, { gloss: 1, shin: 70 }), [0, 0.01, 0], [90, 0, 0], { outline: false });
  b.add(J.fingersL, new THREE.TorusGeometry(0.0095, 0.003, 8, 16), b.mat(gold, { gloss: 1.2, shin: 70 }), [0, -0.012, -0.0072], [90, 0, 0], { outline: false });
  b.add(J.fingersL, ellipsoid(0.005, 0.005, 0.005, 10, 8), b.mat('#ff2a48', { gloss: 1.4, shin: 90, emissive: '#3a0010' }), [0.008, -0.012, -0.0072], [0, 0, 0], { outline: false });

  // ── chestnut chest-length waves: deep side part, over the shoulders ──
  const hm = hairMaterials(b, '#5a2a1c', '#f0b088');
  sidePart(b, J, h, hm);
  glamWaves(b, J, h, hm);

  // drop earrings with glints
  for (const [s] of SIDES) {
    const lobe = h.lobes[s > 0 ? 0 : 1];
    b.add(J.head, ellipsoid(0.0035, 0.0035, 0.0035, 10, 8), b.mat(gold, { gloss: 1.2, shin: 70 }), [lobe.x, lobe.y, lobe.z], [0, 0, 0], { outline: false });
    b.add(J.head, ellipsoid(0.005, 0.016, 0.005, 12, 10), b.mat(gold, { emissive: '#5a3a00', gloss: 1.2, shin: 70 }), [lobe.x, lobe.y - 0.02, lobe.z], [0, 0, 0], { outline: false });
    if (b.mode === 'toon') {
      const g = glowSprite('#fff1b0', 0.045, 0.75);
      g.position.set(lobe.x, lobe.y - 0.024, lobe.z + 0.008);
      J.head.add(g);
      c.props.push(g);
    }
  }
  // red rose hair pin above the part
  {
    const pin = scalpPoint(h.scalp, 50, 40);
    b.add(J.head, ellipsoid(0.017, 0.014, 0.012, 14, 10), b.mat(red, { gloss: 0.5 }), [pin.x, pin.y, pin.z], [20, 0, 30]);
    b.add(J.head, ellipsoid(0.009, 0.008, 0.007, 10, 8), b.mat('#8a0018'), [pin.x + 0.003, pin.y + 0.002, pin.z + 0.008], [20, 0, 30], { outline: false });
  }
  const tip = b.pivot(J.handR, [0, -0.1, 0]);
  if (player) {
    // ace of spades pinched between index and middle finger, sticking out past the tips
    const card = b.pivot(J.handR, [0.002, -0.13, 0.016], [0, 0, 0]);
    card.name = 'card';
    // turned so it reads upright when the fingers point up (card +y runs back to the wrist)
    const geo = new THREE.PlaneGeometry(0.072, 0.1).rotateZ(Math.PI);
    const face = b.mat('#ffffff', { map: cardFaceTexture('A', '♠'), rim: 0, soft: 1, hatch: false, shadowTint: '#e8dcc8' });
    const back = b.mat('#ffffff', { map: cardBackTexture(), rim: 0, soft: 1, hatch: false, shadowTint: '#c8a0a8' });
    b.add(card, geo, face, [0.0012, 0, 0], [0, 90, 0], { outline: false });
    b.add(card, geo, back, [-0.0012, 0, 0], [0, -90, 0], { outline: false });
    b.add(card, new THREE.BoxGeometry(0.0016, 0.1, 0.072), b.mat('#1a0a10'));
    tip.position.set(0.002, -0.18, 0.016);
  }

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
  // hand flies to the collar, head tipped back — the face stays clear
  const gasp: Pose = {
    spine: [-6, 0, 0],
    head: [-12, 6, -4],
    shoulderR: [-18, 0, -30],
    elbowR: [-122, 0, 0],
    handR: [0, 0, -16],
    fingersR: [0, 0, 8],
    indexR: [0, 0, 4],
    shoulderL: [-30, 0, 10],
    elbowL: [-50, 0, 0],
    fingersL: [0, 0, 10],
  };
  // hip pop, head tilt, an open hand framing her cheek
  const wink: Pose = {
    hips: [0, 0, -8],
    chest: [0, 6, 3],
    head: [0, -10, 14],
    shoulderR: [-56, 0, -6],
    elbowR: [-136, 0, 0],
    handR: [0, 0, -22],
    fingersR: [0, 0, 4],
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
  if (player) {
    return {
      J,
      tip,
      height: 2.04,
      poses: {
        // hip cocked, fingers lost in her hair, the ace held up by her cheek
        idle: {
          hips: [0, 0, -10],
          spine: [-4, 0, 0],
          chest: [-4, 8, 4],
          head: [-6, -10, 10],
          shoulderL: [-120, 0, -25],
          elbowL: [-135, 0, 0],
          handL: [0, 0, 10],
          fingersL: [0, 0, -20],
          shoulderR: [-30, 0, -14],
          elbowR: [-128, 0, 0],
          handR: [-30, -90, -12],
          fingersR: [0, 0, -6],
          indexR: [0, 0, -4],
          thighR: [-10, 0, -8],
          kneeR: [16, 0, 0],
          thighL: [0, 0, 4],
        },
        // the throw: card flicked out, hips swung the other way, one knee crossed
        allin: {
          hips: [0, -14, -10],
          spine: [4, 0, 0],
          chest: [0, -22, 4],
          head: [-2, 18, 6],
          shoulderR: [-92, -34, 0],
          elbowR: [-14, 0, 0],
          handR: [60, 60, -18],
          fingersR: [0, 0, -4],
          indexR: [0, 0, 0],
          shoulderL: [6, 0, 30],
          elbowL: [-100, -40, 0],
          fingersL: [0, 0, 10],
          thighL: [-18, 0, 10],
          kneeL: [16, 0, 0],
          thighR: [-8, 0, -10],
          kneeR: [14, 0, 0],
        },
        // arched back, chin up, one hand in her hair, the ace raised high
        win: {
          hips: [0, 10, -12],
          spine: [-10, 0, 0],
          chest: [-8, 8, 4],
          head: [-16, -12, 10],
          shoulderR: [-168, 0, 8],
          elbowR: [-18, 0, 0],
          handR: [0, -115, 0],
          fingersR: [0, 0, -4],
          shoulderL: [-120, 0, -25],
          elbowL: [-135, 0, 0],
          handL: [0, 0, 10],
          fingersL: [0, 0, -20],
          thighL: [-22, 0, 10],
          kneeL: [26, 0, 0],
          footL: [-16, 0, 0],
        },
        // leans in and kisses the ace, hand on her hip
        win2: {
          hips: [0, 6, 8],
          spine: [4, 0, 0],
          chest: [6, -8, -2],
          head: [-4, 14, -8],
          shoulderR: [-30, 0, -14],
          elbowR: [-128, 0, 0],
          handR: [-30, -90, -12],
          fingersR: [0, 0, -6],
          indexR: [0, 0, -4],
          shoulderL: [6, 0, 30],
          elbowL: [-100, -40, 0],
          thighL: [-10, 0, -8],
          kneeL: [16, 0, 0],
        },
      },
    };
  }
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
  return { J, tip, poses, height: 2.04 };
}

/* ───────────────────────── 5 白石 · seiso OL gambler ───────────────────────── */

function straightLongHair(b: Builder, J: Joints, h: HeadOut, m: HairMats, seed = 53): void {
  const s = h.scalp;
  let st = seed;
  const rnd = () => ((st = (st * 16807) % 2147483647) - 1) / 2147483646;
  const list: THREE.BufferGeometry[] = [];
  const headR = s.r.x;
  // wispy vertical air bangs across the forehead
  for (let i = -3; i <= 3; i++) {
    const az = i * 9 + (rnd() - 0.5) * 3;
    const start = scalpPoint(s, az, 40 + Math.abs(i) * 2);
    const pts = comb(s, start, {
      steps: 7,
      step: 0.015,
      flow: (p) => new THREE.Vector3((p.x - s.c.x) * 0.25, -1, 0.2),
      lift: (k) => 0.005 + 0.006 * Math.sin(Math.PI * k),
    });
    list.push(strandGeometry(pts, { width: 0.0105 + rnd() * 0.003, flat: 0.34, center: s.c }));
  }
  // sleek long straight curtain down the back & sides
  for (const [el, w] of [
    [42, 0.023],
    [22, 0.024],
    [2, 0.022],
  ] as const) {
    for (let az = 56; az <= 180; az += 10) {
      for (const sg of [1, -1]) {
        if (sg < 0 && az > 175) continue;
        const a = sg * (az + (rnd() - 0.5) * 3);
        const start = scalpPoint(s, a, el + (rnd() - 0.5) * 4);
        const back = Math.abs(a) > 105;
        const len = (back ? 0.52 : 0.36) + rnd() * 0.06;
        const pts = comb(s, start, {
          steps: 10,
          step: 0.015,
          flow: (p) => new THREE.Vector3((p.x - s.c.x) * 0.22, -1, back ? -0.45 : -0.15),
          lift: () => 0.006,
          freeBelow: s.c.y - s.r.y * 0.25,
          fall: () => new THREE.Vector3(sg * (back ? 0.04 : 0.14), -1, back ? -0.16 : -0.04),
        });
        const tail = pts[pts.length - 1];
        const steps = 10;
        for (let k = 1; k <= steps; k++) {
          const u = k / steps;
          pts.push(new THREE.Vector3(tail.x + sg * u * (back ? 0.02 : 0.015), tail.y - u * len, tail.z - u * (back ? 0.06 : 0.02)));
        }
        list.push(
          strandGeometry(pts, {
            width: w + rnd() * 0.004,
            flat: 0.36,
            center: s.c,
            seg: Math.min(60, pts.length * 2),
            profile: (t) => (t < 0.08 ? 0.72 + t * 3.5 : Math.max(0.18, 1 - Math.pow((t - 0.08) / 0.92, 2.2) * 0.82)),
          }),
        );
      }
    }
  }
  void headR;
  b.add(J.head, mergeStrands(list), m.strand);
}

function buildShiraishi(c: Ctx): Built {
  const { b } = c;
  const navy = '#24385a';
  const navyDeep = '#182742';
  const white = '#f7f9fc';
  const pink = '#ff4d7d';
  const skin = '#f9dfd4';
  const sheerBlack = '#a69294';
  const J = humanoid(b, {
    female: true,
    slim: true,
    bust: false,
    sh: 0.82,
    lim: 0.78,
    legLen: 1.04,
    waist: 0.82,
    skin,
    chest: navy,
    abdomen: navy,
    pelvis: navy,
    upperArm: navy,
    foreArm: navy,
    hand: skin,
    thigh: sheerBlack,
    shin: sheerBlack,
    legR: 0.88,
    shoe: '#141418',
    nail: '#e88da4',
  });
  const h = buildHead(c, J, {
    key: 'shiraishi',
    spec: { female: true, jaw: 0.02, nose: 0.78, lips: 1.05, width: 0.94 },
    look: { skin, brow: '#1a151c', browStyle: 'straight', browThick: 0.65, lips: '#c86a7c', shadow: '#b0788c', blush: 0.24 },
    eye: { female: true, iris: '#382522', liner: true, lashes: true, narrow: 0.14, irisSize: 1.1 },
    flare: '#ff5c8a',
  });

  // tailored navy OL blazer lapels + crisp white open-collar V-neck blouse
  b.add(J.chest, ellipsoid(0.056, 0.125, 0.028), b.mat(white, { soft: 0.7 }), [0, 0.19, 0.095], [0, 0, 0], { outline: false });
  b.add(J.chest, ellipsoid(0.032, 0.075, 0.024), b.mat(skin), [0, 0.245, 0.098], [0, 0, 0], { outline: false });
  for (const [s] of SIDES) {
    b.add(J.chest, slab(0.19, 0.044, 0.022, 0.012), b.mat(navyDeep), [0.048 * s, 0.24, 0.106], [-6, 0, 17 * s]);
    b.add(J.neck, slab(0.055, 0.024, 0.018, 0.008), b.mat(white), [0.028 * s, 0.015, 0.032], [12, 16 * s, -22 * s], { outline: false });
  }
  // single blazer button at the waist
  b.add(J.spine, ellipsoid(0.009, 0.009, 0.006, 10, 8), b.mat('#0e1628', { gloss: 0.9, shin: 60 }), [0, 0.075, 0.088], [0, 0, 0], { outline: false });

  // tailored navy pencil mini-skirt
  const sk = new THREE.LatheGeometry(
    [
      new THREE.Vector2(0.001, -0.34),
      new THREE.Vector2(0.136, -0.335),
      new THREE.Vector2(0.152, -0.22),
      new THREE.Vector2(0.165, -0.1),
      new THREE.Vector2(0.164, -0.02),
      new THREE.Vector2(0.146, 0.06),
      new THREE.Vector2(0.001, 0.07),
    ],
    26,
  );
  sk.scale(1, 1, 0.75);
  b.add(J.hips, sk, b.mat(navy, { rim: 0.35, rimColor: '#7ea4ff' }));

  // sleek ultra-long jet-black straight hair
  const hm = hairMaterials(b, '#12131c', '#7f98d8');
  sidePart(b, J, h, hm);
  straightLongHair(b, J, h, hm, 53);

  // blush-pink office planner in left hand + black-gold chip stack in right hand
  const planner = b.pivot(J.handL, [0, -0.07, 0.025], [14, 10, 0]);
  b.add(planner, new THREE.BoxGeometry(0.09, 0.13, 0.016), b.mat('#e7b6c4'));
  b.add(planner, new THREE.BoxGeometry(0.008, 0.132, 0.018), b.mat(pink), [-0.042, 0, 0], [0, 0, 0], { outline: false });

  const tip = b.pivot(J.handR, [0, -0.12, 0.02]);
  for (let k = 0; k < 3; k++) {
    b.add(tip, new THREE.CylinderGeometry(0.026, 0.026, 0.008, 16), b.mat(k === 1 ? '#ffcf3a' : '#18141c', { gloss: 0.9, shin: 50 }), [0, k * 0.009, 0], [90, 0, 0], { outline: false });
  }

  const poses: HeroModel['poses'] = {
    idle: {
      hips: [0, -6, 3],
      spine: [2, 3, -1],
      chest: [2, 4, -1],
      head: [2, -4, 5],
      shoulderR: [-22, 10, -6],
      elbowR: [-62, 0, 0],
      handR: [0, 20, -10],
      fingersR: [0, 0, -24],
      shoulderL: [-20, -8, 8],
      elbowL: [-66, 0, 0],
      handL: [0, -20, 8],
      fingersL: [0, 0, -24],
      thighR: [-4, 0, 0],
      kneeR: [6, 0, 0],
    },
    allin: {
      hips: [2, -12, 5],
      spine: [6, 6, -2],
      chest: [4, 10, -2],
      head: [-2, -8, 6],
      shoulderR: [-84, -18, 4],
      elbowR: [-14, 0, 0],
      handR: [20, 30, -10],
      fingersR: [0, 0, -8],
      shoulderL: [-24, -10, 14],
      elbowL: [-76, 0, 0],
      thighL: [-12, 0, 6],
      kneeL: [14, 0, 0],
      thighR: [-4, 0, -4],
    },
    win: {
      hips: [0, 10, -6],
      spine: [-6, -4, 2],
      chest: [-6, -6, 2],
      head: [-8, 6, 8],
      shoulderR: [-142, 8, -8],
      elbowR: [-24, 0, 0],
      handR: [0, -60, -8],
      shoulderL: [-34, -12, 14],
      elbowL: [-82, 0, 0],
      thighL: [-14, 0, 6],
      kneeL: [18, 0, 0],
    },
    win2: {
      hips: [0, -10, 6],
      spine: [-4, 6, -2],
      chest: [-4, 8, -2],
      head: [-4, -8, 10],
      shoulderR: [-110, 14, -6],
      elbowR: [-42, 0, 0],
      shoulderL: [-64, -14, 10],
      elbowL: [-54, 0, 0],
      thighR: [-12, 0, -6],
      kneeR: [16, 0, 0],
    },
  };
  return { J, tip, poses, height: 2.0 };
}

/* ───────────────────────── 6 浅田美 · interview queen ───────────────────────── */

function chinBobHair(b: Builder, J: Joints, h: HeadOut, m: HairMats, seed = 67): void {
  const s = h.scalp;
  let st = seed;
  const rnd = () => ((st = (st * 16807) % 2147483647) - 1) / 2147483646;
  const list: THREE.BufferGeometry[] = [];
  // light see-through bangs
  for (let i = -3; i <= 3; i++) {
    const az = i * 9.5 + (rnd() - 0.5) * 3;
    const start = scalpPoint(s, az, 40 + Math.abs(i) * 1.8);
    const pts = comb(s, start, {
      steps: 7,
      step: 0.0145,
      flow: (p) => new THREE.Vector3((p.x - s.c.x) * 0.18, -1, 0.22),
      lift: (k) => 0.005 + 0.006 * Math.sin(Math.PI * k),
    });
    list.push(strandGeometry(pts, { width: 0.011 + rnd() * 0.003, flat: 0.36, center: s.c }));
  }
  // sleek chin-length inward-curled bob around sides & back
  for (const [el, w] of [
    [40, 0.022],
    [20, 0.023],
    [0, 0.022],
  ] as const) {
    for (let az = 54; az <= 180; az += 10.5) {
      for (const sg of [1, -1]) {
        if (sg < 0 && az > 175) continue;
        const a = sg * (az + (rnd() - 0.5) * 3);
        const start = scalpPoint(s, a, el + (rnd() - 0.5) * 4);
        const pts = comb(s, start, {
          steps: 9,
          step: 0.0145,
          flow: (p) => new THREE.Vector3((p.x - s.c.x) * 0.28, -1, -0.25),
          lift: (k) => 0.006 + 0.005 * Math.sin(Math.PI * k),
          freeBelow: s.c.y - s.r.y * 0.2,
          fall: (p, k) => new THREE.Vector3(-Math.sign(p.x - s.c.x) * (k * 0.45), -1, 0.15 * k),
        });
        // gentle inward chin tuck at tips
        const last = pts[pts.length - 1];
        pts.push(new THREE.Vector3(last.x * 0.88, last.y - 0.036, last.z + (Math.abs(a) < 110 ? 0.016 : -0.01)));
        pts.push(new THREE.Vector3(last.x * 0.78, last.y - 0.062, last.z + (Math.abs(a) < 110 ? 0.028 : -0.016)));
        list.push(
          strandGeometry(pts, {
            width: w + rnd() * 0.003,
            flat: 0.38,
            center: s.c,
            seg: Math.min(48, pts.length * 2),
            profile: (t) => (t < 0.1 ? 0.7 + t * 3 : Math.max(0.14, 1 - Math.pow((t - 0.1) / 0.9, 1.9) * 0.86)),
          }),
        );
      }
    }
  }
  b.add(J.head, mergeStrands(list), m.strand);
}

function buildAsadaMi(c: Ctx): Built {
  const { b } = c;
  const burgundy = '#7e1428';
  const burgundyHi = '#a81c38';
  const white = '#f8f8fa';
  const hotPink = '#e61e6e';
  const amber = '#ff9e3d';
  const skin = '#fae0d6';
  const J = humanoid(b, {
    female: true,
    slim: true,
    bust: true,
    sh: 0.82,
    lim: 0.78,
    legLen: 1.05,
    waist: 0.76,
    skin,
    chest: skin,
    abdomen: burgundy,
    pelvis: burgundy,
    upperArm: burgundy,
    foreArm: burgundy,
    hand: skin,
    thigh: skin,
    shin: skin,
    legR: 0.9,
    shoe: white,
    nail: hotPink,
  });
  const h = buildHead(c, J, {
    key: 'asada',
    spec: { female: true, jaw: 0.04, nose: 0.8, lips: 1.22, width: 0.95 },
    look: { skin, brow: '#261414', browStyle: 'arched', browThick: 0.74, lips: '#df5c74', shadow: '#9c284a', blush: 0.3, smirk: true },
    eye: { female: true, iris: '#4e271a', liner: true, lashes: true, narrow: 0.24, irisSize: 1.12 },
    flare: '#ff3b8d',
  });

  // burgundy deep-V off-shoulder ribbed knit mini-dress + white lace bustier peek
  const knitMat = b.mat(burgundy, { rim: 0.42, rimColor: '#ff70a8', shadowTint: '#3a0a18' });
  const laceMat = b.mat(white, { soft: 0.75, rim: 0.2 });
  const neckV = (x: number, z: number): number => {
    const nx = Math.abs(x);
    const vDip = 0.095 + Math.min(0.085, nx * 0.95);
    const t = Math.max(0, Math.min(1, (z + 0.03) / 0.09));
    return 0.155 * (1 - t) + vDip * t;
  };
  b.add(J.chest, bodice(0, neckV, null), knitMat, [0, 0, 0], [0, 0, 0], { outline: false });
  // white lace trim peeking at the deep V
  b.add(J.chest, ellipsoid(0.042, 0.048, 0.022), laceMat, [0, 0.135, 0.098], [0, 0, 0], { outline: false });
  // off-shoulder knit band + front mini-buttons
  b.add(J.chest, new THREE.TorusGeometry(0.145, 0.014, 8, 28), knitMat, [0, 0.165, 0.005], [90, 0, 0], { outline: false, scale: [1.02, 0.74, 1] });
  for (let i = 0; i < 3; i++) {
    b.add(J.spine, ellipsoid(0.007, 0.007, 0.005, 8, 6), b.mat(burgundyHi), [0, 0.12 - i * 0.055, 0.092], [0, 0, 0], { outline: false });
  }
  // ultra-short burgundy knit skirt + white lace hem accent
  const sk = new THREE.LatheGeometry(
    [
      new THREE.Vector2(0.001, -0.24),
      new THREE.Vector2(0.142, -0.235),
      new THREE.Vector2(0.162, -0.15),
      new THREE.Vector2(0.172, -0.07),
      new THREE.Vector2(0.166, -0.01),
      new THREE.Vector2(0.146, 0.06),
      new THREE.Vector2(0.001, 0.07),
    ],
    26,
  );
  sk.scale(1, 1, 0.78);
  b.add(J.hips, sk, knitMat);
  b.add(J.hips, new THREE.TorusGeometry(0.136, 0.006, 6, 26), laceMat, [0, -0.235, 0], [90, 0, 0], { outline: false, scale: [1, 0.78, 1] });

  // white ankle socks accent above sneakers
  for (const [, k] of SIDES) {
    b.add(J[`knee${k}`], new THREE.CylinderGeometry(0.034, 0.031, 0.065, 16), laceMat, [0, -0.44, 0], [0, 0, 0], { outline: false });
  }

  // signature narrow rectangular black-framed glasses (clear lenses)
  const frameMat = b.mat('#16141c', { gloss: 0.9, shin: 70 });
  const lensGlass = new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, opacity: 0.18, depthWrite: false });
  for (const [s] of SIDES) {
    const pr = h.probe((h.L.eyeX + 0.001) * s, h.L.eyeY + 0.001);
    const frame = b.pivot(J.head, [pr.p.x, pr.p.y, pr.p.z + 0.012], [0, s * 10, 0]);
    b.add(frame, new THREE.BoxGeometry(0.033, 0.003, 0.003), frameMat, [0, 0.0085, 0], [0, 0, 0], { outline: false });
    b.add(frame, new THREE.BoxGeometry(0.033, 0.0024, 0.003), frameMat, [0, -0.0085, 0], [0, 0, 0], { outline: false });
    b.add(frame, new THREE.BoxGeometry(0.0026, 0.019, 0.003), frameMat, [0.016, 0, 0], [0, 0, 0], { outline: false });
    b.add(frame, new THREE.BoxGeometry(0.0026, 0.019, 0.003), frameMat, [-0.016, 0, 0], [0, 0, 0], { outline: false });
    const gl = b.add(frame, new THREE.PlaneGeometry(0.03, 0.015), lensGlass, [0, 0, 0.0005], [0, 0, 0], { outline: false });
    gl.renderOrder = 6;
    // temple arm back to ear
    const a = new THREE.Vector3(pr.p.x + s * 0.017, pr.p.y + 0.003, pr.p.z + 0.009);
    const e = new THREE.Vector3(s * (h.L.rx + 0.003), h.L.c.y + h.L.eyeY + 0.005, h.L.c.z - 0.026);
    const arm = b.add(J.head, new THREE.BoxGeometry(0.0024, 0.0028, a.distanceTo(e)), frameMat, [(a.x + e.x) / 2, (a.y + e.y) / 2, (a.z + e.z) / 2], [0, 0, 0], { outline: false });
    arm.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), e.clone().sub(a).normalize());
  }
  const br = h.probe(0, h.L.eyeY + 0.004);
  b.add(J.head, new THREE.BoxGeometry(0.014, 0.0028, 0.003), frameMat, [0, br.p.y, br.p.z + 0.011], [0, 0, 0], { outline: false });

  // sleek chestnut-black chin-length bob
  const hm = hairMaterials(b, '#231618', '#b8786a');
  sidePart(b, J, h, hm);
  chinBobHair(b, J, h, hm, 67);

  // left hand resume clipboard folder + right hand crimson-gold scoring fountain pen
  const folder = b.pivot(J.handL, [0, -0.085, 0.025], [10, 12, 0]);
  b.add(folder, new THREE.BoxGeometry(0.11, 0.155, 0.012), b.mat('#18141c'));
  b.add(folder, new THREE.BoxGeometry(0.096, 0.138, 0.004), b.mat(white), [0, 0, 0.007], [0, 0, 0], { outline: false });
  b.add(folder, new THREE.BoxGeometry(0.044, 0.012, 0.016), b.mat(amber), [0, 0.072, 0.002], [0, 0, 0], { outline: false });

  const pen = b.pivot(J.handR, [0, -0.105, 0.016], [78, 0, -10]);
  b.add(pen, new THREE.CylinderGeometry(0.006, 0.007, 0.15, 10), b.mat(hotPink, { gloss: 1.0, shin: 65 }));
  b.add(pen, new THREE.ConeGeometry(0.006, 0.025, 10), b.mat(amber, { gloss: 1.2, shin: 80 }), [0, 0.085, 0], [0, 0, 0], { outline: false });
  const tip = b.pivot(pen, [0, 0.1, 0]);

  const poses: HeroModel['poses'] = {
    idle: {
      hips: [0, 10, -8],
      spine: [4, -5, 3],
      chest: [4, -7, 3],
      head: [-4, 8, -8],
      shoulderR: [-42, 16, -8],
      elbowR: [-96, 0, 0],
      handR: [10, -30, -12],
      fingersR: [0, 0, -64],
      indexR: [0, 0, -16],
      shoulderL: [6, 0, 24],
      elbowL: [-82, -26, 0],
      thighR: [-10, 0, -6],
      kneeR: [14, 0, 0],
      thighL: [0, 0, 4],
    },
    allin: {
      hips: [3, 14, -8],
      spine: [8, -10, 3],
      chest: [6, -14, 3],
      head: [-6, 12, -8],
      shoulderR: [-92, 12, -4],
      elbowR: [-10, 0, 0],
      handR: [0, 24, -10],
      fingersR: [0, 0, -85],
      indexR: [0, 0, 0],
      shoulderL: [-20, -12, 18],
      elbowL: [-76, -18, 0],
      thighL: [-16, 0, 8],
      kneeL: [16, 0, 0],
      thighR: [-6, 0, -6],
    },
    win: {
      hips: [0, -14, 8],
      spine: [-6, 8, -3],
      chest: [-8, 12, -3],
      head: [-10, -10, 10],
      shoulderR: [-152, -10, 8],
      elbowR: [-18, 0, 0],
      handR: [0, -40, 0],
      shoulderL: [-110, -16, 12],
      elbowL: [-34, 0, 0],
      thighL: [-18, 0, 10],
      kneeL: [22, 0, 0],
    },
    win2: {
      hips: [0, 12, -8],
      spine: [4, -6, 3],
      chest: [4, -10, 3],
      head: [-4, 14, -10],
      shoulderR: [-52, 18, -14],
      elbowR: [-122, 0, 0],
      handR: [-16, -60, -10],
      shoulderL: [8, 0, 28],
      elbowL: [-92, -34, 0],
      thighR: [-12, 0, -8],
      kneeR: [18, 0, 0],
    },
  };
  return { J, tip, poses, height: 1.99 };
}

/* ───────────────────────── 7 银成文 · quiet Korean student ───────────────────────── */

function buildEunSeongmun(c: Ctx): Built {
  const { b } = c;
  const charcoal = '#1c1e24';
  const obsidian = '#111318';
  const slate = '#2a2e38';
  const silver = '#c8d0dc';
  const iceCyan = '#5fa8c4';
  const skin = '#efd4c4';
  const J = humanoid(b, {
    female: false,
    sh: 1.04,
    lim: 0.96,
    legLen: 1.08,
    waist: 0.88,
    skin,
    chest: charcoal,
    abdomen: obsidian,
    pelvis: charcoal,
    upperArm: charcoal,
    foreArm: charcoal,
    hand: skin,
    thigh: charcoal,
    shin: charcoal,
    shoe: '#101116',
  });
  const h = buildHead(c, J, {
    key: 'seongmun',
    spec: { female: false, jaw: 0.72, age: 0.12, nose: 1.05, brow: 1.15, width: 0.97 },
    look: { skin, brow: '#141318', browStyle: 'straight', browThick: 1.25, stubble: 0.28, age: 0.12 },
    eye: { female: false, iris: '#2a1d18', narrow: 0.34 },
    flare: iceCyan,
  });

  // obsidian V-neck waistcoat & dark shirt collar layered under matte charcoal blazer
  const blazerMat = b.mat(charcoal, { rim: 0.32, rimColor: '#8eb8ca', shadowTint: '#090c12' });
  const vestMat = b.mat(obsidian, { rim: 0.24, rimColor: '#6d8a9c' });
  b.add(J.chest, ellipsoid(0.068, 0.155, 0.032), vestMat, [0, 0.17, 0.102], [0, 0, 0], { outline: false });
  b.add(J.chest, new THREE.CylinderGeometry(0.056, 0.064, 0.065, 16), b.mat(slate), [0, 0.32, 0.005], [0, 0, 0], { outline: false });
  for (const [s] of SIDES) {
    b.add(J.chest, slab(0.24, 0.062, 0.028, 0.014), blazerMat, [0.062 * s, 0.3, 0.11], [-8, 0, 16 * s]);
  }
  for (let i = 0; i < 4; i++) {
    b.add(J.spine, ellipsoid(0.006, 0.006, 0.004, 8, 6), b.mat('#2e323c'), [0, 0.15 - i * 0.05, 0.095], [0, 0, 0], { outline: false });
  }
  // minimalist silver-case wristwatch on left wrist
  b.add(J.elbowL, new THREE.CylinderGeometry(0.036, 0.036, 0.018, 14), b.mat('#14161c'), [0, -0.22, 0], [0, 0, 0], { outline: false });
  b.add(J.elbowL, new THREE.CylinderGeometry(0.016, 0.016, 0.008, 14), b.mat(silver, { gloss: 1.2, shin: 85 }), [0, -0.22, 0.035], [90, 0, 0], { outline: false });

  // matte textured swept-back dark hair
  slickBack(b, J, h, hairMaterials(b, '#121318', '#7d92a8', '#8ea0b2'));

  // left hand folded matte black umbrella; right hand iced americano cup
  const umb = b.pivot(J.handL, [0, -0.1, 0.02], [12, 0, 6]);
  b.add(umb, new THREE.CylinderGeometry(0.016, 0.01, 0.56, 10), b.mat('#12151c'), [0, -0.22, 0]);
  b.add(umb, new THREE.CylinderGeometry(0.006, 0.006, 0.1, 8), b.mat(silver, { gloss: 1.0, shin: 70 }), [0, 0.09, 0], [0, 0, 0], { outline: false });

  const cup = b.pivot(J.handR, [0, -0.09, 0.025], [8, 0, 0]);
  b.add(cup, new THREE.CylinderGeometry(0.036, 0.026, 0.11, 14), b.mat('#2a1a12', { gloss: 0.65, shin: 45 }));
  b.add(cup, new THREE.CylinderGeometry(0.038, 0.038, 0.014, 14), b.mat('#dce7f2'), [0, 0.058, 0], [0, 0, 0], { outline: false });
  b.add(cup, new THREE.CylinderGeometry(0.004, 0.004, 0.07, 8), b.mat('#16181e'), [0.008, 0.095, 0], [0, 0, -10], { outline: false });
  const tip = b.pivot(cup, [0, 0.11, 0]);

  const poses: HeroModel['poses'] = {
    idle: {
      hips: [0, -6, 0],
      spine: [2, 2, 0],
      chest: [1, 3, 0],
      head: [4, -4, 2],
      shoulderL: [4, 0, 6],
      elbowL: [-12, 0, 0],
      shoulderR: [-8, 4, 8],
      elbowR: [-22, 0, 0],
      fingersR: [0, 0, -78],
      thighL: [0, 0, 4],
      thighR: [0, 0, 4],
    },
    allin: {
      hips: [0, 8, 0],
      spine: [5, -4, 0],
      chest: [4, -6, 0],
      head: [2, 6, -2],
      shoulderR: [-66, 8, -4],
      elbowR: [-18, 0, 0],
      handR: [0, -12, 0],
      fingersR: [0, 0, -56],
      shoulderL: [6, -4, 10],
      elbowL: [-18, 0, 0],
      thighL: [-8, 0, 6],
      kneeL: [10, 0, 0],
      thighR: [2, 0, 4],
    },
    win: {
      hips: [0, -10, 0],
      spine: [-2, 4, 0],
      chest: [-2, 5, 0],
      head: [4, -6, 4],
      shoulderR: [-38, 12, -8],
      elbowR: [-68, 0, 0],
      handR: [6, -18, 0],
      shoulderL: [6, -4, 8],
      elbowL: [-16, 0, 0],
      thighL: [-6, 0, 6],
      thighR: [0, 0, 6],
    },
    win2: {
      hips: [0, 10, 0],
      spine: [2, -4, 0],
      chest: [2, -5, 0],
      head: [6, 8, -3],
      shoulderL: [-28, -8, 10],
      elbowL: [-54, 0, 0],
      shoulderR: [4, 4, -8],
      elbowR: [-14, 0, 0],
      thighL: [-4, 0, 6],
      thighR: [-4, 0, 6],
    },
  };
  return { J, tip, poses, height: 1.98 };
}

const BUILDERS = [buildDragonBoss, buildBlade, buildButterfly, buildRose, (c: Ctx) => buildDealer(c, true), buildShiraishi, buildAsadaMi, buildEunSeongmun];

export function buildHero(id: number, mode: BuildMode): HeroModel {
  const def = getCharacter(id);
  const b = new Builder(mode, def.id === 99 || def.id === 4 ? '#ffcf3a' : def.color, 1.0);
  const c: Ctx = { b, glows: [], props: [], eyes: [], skins: new Set() };
  const r = def.id === 99 ? buildDealer(c) : (BUILDERS[def.id] ?? BUILDERS[0])(c);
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
  // bake rigid parts per joint & material: ~170 → far fewer draw calls per hero
  const keep = new Set<THREE.Object3D>([...c.eyes, r.tip, ...(r.tip2 ? [r.tip2] : []), ...(r.smoke ? [r.smoke] : [])]);
  // dev-only escape hatch for A/B checks: globalThis.__heroNoBatch = true
  if (!(import.meta.env.DEV && (globalThis as { __heroNoBatch?: boolean }).__heroNoBatch)) batchRig(root, keep);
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
