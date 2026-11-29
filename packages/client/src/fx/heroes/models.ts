import * as THREE from 'three';
import { getCharacter } from './characters.js';
import {
  type BuildMode,
  Builder,
  type Chain,
  type Joints,
  type Pose,
  applyPose,
  ellipsoid,
  limb,
  slab,
  spike,
  updateChains,
} from './rig.js';
import { tattooTexture } from './textures.js';
import { glowSprite } from './toon.js';

export type PoseName = 'idle' | 'allin' | 'win' | 'win2';
export type DealerPoseName = 'shuffle' | 'deal' | 'reveal' | 'gasp' | 'announce' | 'celebrate' | 'wink' | 'point';

export interface HeroModel {
  id: number;
  root: THREE.Group;
  joints: Joints;
  chains: Chain[];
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
  b.add(J.neck, new THREE.CylinderGeometry(f ? 0.037 : 0.05, f ? 0.045 : 0.06, 0.12, 12), b.mat(p.skin), [0, 0.02, 0]);
  J.head = b.pivot(J.neck, [0, 0.07, 0]);
  b.add(J.head, ellipsoid(f ? 0.083 : 0.088, f ? 0.1 : 0.108, f ? 0.094 : 0.098), b.mat(p.skin), [0, 0.1, 0.005]);
  if (f) {
    b.add(J.head, ellipsoid(0.06, 0.058, 0.07), b.mat(p.skin), [0, 0.05, 0.022]);
  } else {
    b.add(J.head, ellipsoid(0.074, 0.06, 0.078), b.mat(p.skin), [0, 0.04, 0.02]);
    b.add(J.head, ellipsoid(0.034, 0.03, 0.03), b.mat(p.skin), [0, 0.006, 0.072]);
  }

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
      b.add(sh, limb(0.27, 0.058 * p.lim, 0.046 * p.lim), b.mat(p.upperArm));
    }
    const el = b.pivot(sh, [0, -0.28, 0]);
    J[`elbow${k}`] = el;
    b.add(el, ellipsoid(0.047 * p.lim, 0.047 * p.lim, 0.047 * p.lim, 10, 8), b.mat(p.foreArm), [0, 0, 0], [0, 0, 0], { outline: false });
    if (p.slim) b.add(el, limb(0.24, 0.033, 0.022), b.mat(p.foreArm));
    else b.add(el, limb(0.24, 0.046 * p.lim, 0.036 * p.lim), b.mat(p.foreArm));
    const hand = b.pivot(el, [0, -0.255, 0]);
    J[`hand${k}`] = hand;
    const hs = f ? 0.86 : 1;
    if (p.slim) {
      // long slender hand: narrow palm, separate index, 3-finger block, pinky, thumb
      b.add(hand, ellipsoid(0.03, 0.044, 0.015), b.mat(p.hand), [0, -0.036, 0]);
      const fingers = b.pivot(hand, [0.004 * s, -0.074, -0.003]);
      J[`fingers${k}`] = fingers;
      b.add(fingers, limb(0.062, 0.0105, 0.008, 8), b.mat(p.hand), [-0.004 * s, 0, 0]);
      b.add(fingers, limb(0.056, 0.0098, 0.0075, 8), b.mat(p.hand), [0.012 * s, 0, -0.004]);
      b.add(fingers, limb(0.046, 0.0088, 0.0068, 8), b.mat(p.hand), [0.026 * s, 0.006, -0.007]);
      const index = b.pivot(hand, [-0.014 * s, -0.074, 0.008]);
      J[`index${k}`] = index;
      b.add(index, limb(0.064, 0.0102, 0.0078, 8), b.mat(p.hand));
      const thumb = b.pivot(hand, [-0.022 * s, -0.022, 0.016], [-40, 0, 18 * s]);
      J[`thumb${k}`] = thumb;
      b.add(thumb, limb(0.046, 0.011, 0.0085, 8), b.mat(p.hand));
    } else {
      b.add(hand, ellipsoid(0.04 * hs, 0.05 * hs, 0.022 * hs), b.mat(p.hand), [0, -0.035, 0]);
      const fingers = b.pivot(hand, [0, -0.075 * hs, -0.004]);
      J[`fingers${k}`] = fingers;
      b.add(fingers, ellipsoid(0.036 * hs, 0.044 * hs, 0.018 * hs), b.mat(p.hand), [0, -0.038 * hs, 0]);
      const index = b.pivot(hand, [0, -0.07 * hs, 0.018 * hs]);
      J[`index${k}`] = index;
      b.add(index, limb(0.072 * hs, 0.013 * hs, 0.01 * hs, 8), b.mat(p.hand));
      const thumb = b.pivot(hand, [-0.012 * s, -0.025, 0.028 * hs], [-35, 0, 0]);
      J[`thumb${k}`] = thumb;
      b.add(thumb, limb(0.05 * hs, 0.014 * hs, 0.011 * hs, 8), b.mat(p.hand));
    }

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

interface FaceOpts {
  female: boolean;
  eye: string;
  skin: string;
  glasses?: boolean;
  lips?: string;
  scar?: boolean;
  brow?: string;
  /** skip the dark eye-socket band (refined, bright face) */
  noShade?: boolean;
  /** eyeliner wings + lashes */
  liner?: boolean;
  /** lopsided smile */
  smirk?: boolean;
}

/** Stylised gambling-manga face: shadowed sockets, sharp brows, glinting eyes, nose, mouth. */
function face(c: Ctx, J: Joints, o: FaceOpts): void {
  const { b } = c;
  const f = o.female;
  const ey = f ? 0.106 : 0.108;
  const ez = f ? 0.093 : 0.097;
  if (b.mode === 'toon' && !o.noShade) {
    const band = new THREE.SphereGeometry(1, 28, 8, Math.PI / 2 - 1.05, 2.1, 1.18, 0.42);
    band.scale(f ? 0.086 : 0.091, f ? 0.103 : 0.111, f ? 0.097 : 0.101);
    b.add(J.head, band, b.basic('#1a0a12', f ? 0.26 : 0.4), [0, 0.1, 0.006], [0, 0, 0], { outline: false });
  }
  c.skins.add(o.skin.replace('#', '').toLowerCase());
  const shadeSkin = '#' + new THREE.Color(o.skin).multiplyScalar(0.72).getHexString();
  b.add(J.head, new THREE.ConeGeometry(f ? 0.011 : 0.015, f ? 0.036 : 0.048, 4), b.mat(o.skin), [0, f ? 0.083 : 0.084, f ? 0.098 : 0.104], [100, 45, 0], {
    outline: !f,
  });
  // nose bridge, brow ridge and cheekbone planes give the face structure at small sizes
  b.add(J.head, new THREE.BoxGeometry(f ? 0.008 : 0.012, f ? 0.034 : 0.044, 0.01), b.mat(o.skin), [0, ey - (f ? 0.017 : 0.02), ez + 0.004], [-14, 0, 0], { outline: false });
  if (!f) b.add(J.head, ellipsoid(0.072, 0.012, 0.022, 14, 6), b.mat(shadeSkin), [0, ey + 0.016, ez - 0.006], [8, 0, 0], { outline: false });
  for (const [s] of SIDES) {
    b.add(J.head, ellipsoid(f ? 0.018 : 0.024, 0.009, 0.012, 8, 6), b.mat(shadeSkin), [0.052 * s, ey - (f ? 0.032 : 0.036), ez - 0.016], [0, 30 * s, -24 * s], { outline: false });
    if (!f) b.add(J.head, slab(0.04, 0.004, 0.003, 0.004), b.mat(shadeSkin), [0.05 * s, ey - 0.045, ez - 0.012], [0, 30 * s, 160 * s], { outline: false });
  }
  for (const [s] of SIDES) {
    b.add(J.head, slab(f ? 0.012 : 0.016, 0.045, f ? 0.02 : 0.03, 0.01), b.mat(o.brow ?? '#120a0c'), [0.036 * s, ey + 0.028, ez + 0.003], [0, 10 * s, (f ? 72 : 76) * s], {
      outline: false,
    });
    if (!o.glasses) {
      const eye = b.add(J.head, ellipsoid(f ? 0.019 : 0.02, f ? 0.009 : 0.0078, 0.005, 10, 6), b.basic('#fbf6ea'), [0.035 * s, ey, ez + 0.002], [0, 18 * s, -10 * s], {
        outline: false,
      });
      b.add(eye, ellipsoid(0.0075, f ? 0.0075 : 0.0062, 0.003, 8, 6), b.basic(o.eye), [0.002 * s, 0, 0.003], [0, 0, 0], { outline: false }).renderOrder = 6;
      eye.renderOrder = 5;
      c.eyes.push(eye);
      if (f) b.add(J.head, slab(0.006, 0.05, 0.03, 0.006), b.mat('#0c0608'), [0.036 * s, ey + 0.012, ez + 0.004], [0, 16 * s, 78 * s], { outline: false });
      const g = glowSprite(f ? o.eye : '#ffffff', f ? 0.05 : 0.06, f ? 0.55 : 0.7);
      g.position.set(0.034 * s, ey + 0.003, ez + 0.012);
      J.head.add(g);
      c.glows.push(g);
    }
  }
  if (o.glasses) {
    for (const [s] of SIDES) {
      const lens = b.add(J.head, ellipsoid(0.032, 0.019, 0.008, 14, 8), b.basic('#06060c'), [0.036 * s, ey - 0.002, ez + 0.012], [0, 14 * s, 0]);
      lens.renderOrder = 6;
      c.eyes.push(lens);
      b.add(J.head, new THREE.BoxGeometry(0.006, 0.006, 0.1), b.mat('#0b0b10'), [0.083 * s, ey + 0.004, ez - 0.04], [0, 0, 0], { outline: false });
      const g = glowSprite('#ffffff', 0.05, 0.85);
      g.position.set(0.045 * s, ey + 0.008, ez + 0.03);
      J.head.add(g);
      c.glows.push(g);
    }
    b.add(J.head, new THREE.BoxGeometry(0.02, 0.005, 0.006), b.mat('#0b0b10'), [0, ey + 0.005, ez + 0.018], [0, 0, 0], { outline: false });
  }
  if (o.liner) {
    for (const [s] of SIDES) {
      // eyeliner wing flicking up at the outer corner + lash line
      b.add(J.head, slab(0.022, 0.0032, 0.0015, 0.004), b.mat('#07040a'), [0.054 * s, ey + 0.006, ez - 0.006], [0, 24 * s, 128 * s], { outline: false });
      b.add(J.head, slab(0.038, 0.0042, 0.003, 0.004), b.mat('#07040a'), [0.017 * s, ey + 0.008, ez + 0.006], [0, 16 * s, 96 * s], { outline: false });
    }
  }
  if (o.lips) {
    b.add(J.head, ellipsoid(0.02, 0.0065, 0.008, 10, 6), b.mat(o.lips), [0.002, 0.05, 0.087], [0, 0, o.smirk ? -9 : -4], { outline: false });
    b.add(J.head, ellipsoid(0.017, 0.0075, 0.008, 10, 6), b.mat(o.lips), [0.002, 0.043, 0.085], [0, 0, o.smirk ? -9 : -4], { outline: false });
    if (o.smirk) b.add(J.head, slab(0.012, 0.003, 0.002, 0.003), b.mat('#6a0816'), [-0.02, 0.049, 0.083], [0, -20, -62], { outline: false });
  } else {
    b.add(J.head, slab(0.004, 0.036, 0.03, 0.004), b.mat('#2a1010'), [0.004, 0.048, 0.094], [0, 0, 95], { outline: false });
  }
  if (o.scar) {
    b.add(J.head, slab(0.085, 0.006, 0.004, 0.004), b.mat('#a8142a'), [0.04, ey + 0.04, ez + 0.012], [0, 14, 22], { outline: false });
  }
}

/* ───────────────────────── 0 龙哥 · Macau triad boss ───────────────────────── */

function buildDragonBoss(c: Ctx): Built {
  const { b } = c;
  const white = '#f1ece1';
  const shade = '#d9d1c0';
  const gold = '#ffcf3a';
  const red = '#c8102e';
  const skin = '#e0a985';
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
  face(c, J, { female: false, eye: '#c8102e', skin, scar: true });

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
  for (const [, k] of SIDES) b.add(J[`fingers${k}`], new THREE.TorusGeometry(0.02, 0.006, 6, 12), b.mat(gold), [0, -0.012, 0], [90, 0, 0], { outline: false });
  b.add(J.elbowL, new THREE.CylinderGeometry(0.044, 0.044, 0.03, 12), b.mat(gold), [0, -0.21, 0]);
  const hair = '#100a0c';
  b.add(J.head, ellipsoid(0.093, 0.082, 0.104), b.mat(hair), [0, 0.15, -0.03]);
  for (let i = 0; i < 5; i++) {
    const x = -0.06 + i * 0.03;
    b.add(J.head, ellipsoid(0.02, 0.016, 0.085), b.mat(i === 4 ? '#5a5560' : hair), [x, 0.21 - Math.abs(x) * 0.25, -0.02], [-12, 0, 0], { outline: false });
  }
  const cigar = b.pivot(J.head, [0.028, 0.045, 0.09], [0, 25, 0]);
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
      neck: [-4, 0, 0],
      head: [-14, 10, 8],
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
  const skin = '#e6b493';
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
  face(c, J, { female: false, eye: '#e0162f', skin, glasses: true });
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
  const hair = '#0a0a0e';
  b.add(J.head, ellipsoid(0.093, 0.09, 0.104), b.mat(hair), [0, 0.135, -0.012]);
  for (let i = 0; i < 9; i++) {
    const a = (i / 9) * Math.PI * 2;
    b.add(J.head, spike(0.026, 0.07, 5), b.mat(hair), [Math.sin(a) * 0.05, 0.2, Math.cos(a) * 0.05 - 0.01], [Math.cos(a) * -35, 0, Math.sin(a) * 35]);
  }
  b.add(J.head, new THREE.CylinderGeometry(0.0025, 0.0025, 0.07, 5), b.mat('#e7d3a0'), [-0.02, 0.046, 0.11], [80, -30, 0], { outline: false });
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
      neck: [-6, 18, 0],
      head: [-14, 24, 8],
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
  face(c, J, { female: true, eye: '#c8102e', skin, lips: '#b80c26', brow: '#0a0608', liner: true, noShade: true, smirk: true });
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
  const hair = '#0b0709';
  b.add(J.head, ellipsoid(0.092, 0.098, 0.104), b.mat(hair), [0, 0.125, -0.012]);
  b.add(J.head, ellipsoid(0.07, 0.06, 0.06), b.mat(hair), [0, 0.22, -0.06]);
  b.add(J.head, ellipsoid(0.05, 0.04, 0.05), b.mat(hair), [0, 0.27, -0.07]);
  for (const [s] of SIDES) {
    b.add(J.head, new THREE.CylinderGeometry(0.004, 0.004, 0.2, 6), b.mat(gold), [0.0, 0.23, -0.06], [0, 0, 60 * s], { outline: false });
    b.add(J.head, slab(0.12, 0.026, 0.016, 0.014), b.mat(hair), [0.075 * s, 0.13, 0.04], [0, 0, 8 * s]);
  }
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2;
    b.add(J.head, ellipsoid(0.016, 0.016, 0.01, 8, 6), b.mat(red), [0.07 + Math.cos(a) * 0.016, 0.25 + Math.sin(a) * 0.016, -0.03], [0, 0, 0], { outline: false });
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
      neck: [-6, -8, 0],
      head: [-20, -14, 4],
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
      neck: [-10, 10, 0],
      head: [-26, 20, 10],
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
  face(c, J, { female: true, eye: '#ffd34d', skin, lips: '#d1001f', brow: '#2a0a0c', liner: true, noShade: true });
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
  const hair = '#3a0810';
  b.add(J.head, ellipsoid(0.093, 0.1, 0.106), b.mat(hair), [0, 0.123, -0.012]);
  b.add(J.head, ellipsoid(0.06, 0.03, 0.05), b.mat(hair), [0.035, 0.19, 0.06], [0, 0, -24]);
  b.add(J.head, slab(0.13, 0.05, 0.02, 0.018), b.mat(hair), [0.06, 0.18, 0.075], [-10, 0, 22]);
  for (let i = 0; i < 8; i++) {
    const t = i / 7 - 0.5;
    b.chain(
      J.head,
      [t * 0.18, 0.15 - Math.abs(t) * 0.05, -0.07 + Math.abs(t) * 0.04],
      [12, 0, t * 34],
      6,
      0.1,
      (k, jt) => b.add(jt, slab(0.105, 0.055, 0.05, 0.02), b.mat(hair), [Math.sin(k * 1.4) * 0.012, 0, 0], [0, 0, Math.sin(k * 1.6 + i) * 14]),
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
      neck: [-6, 10, 0],
      head: [-14, 18, 10],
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
  const skin = '#f2c3a2';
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
  face(c, J, { female: true, eye: '#4a2010', skin, lips: '#c40a28', brow: '#1a0e0a', noShade: true, liner: true, smirk: true });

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
  // glossy hair: sleek cap, swept fringe, high ponytail, gold hairpin
  const hair = '#140b10';
  const sheen = '#4a3040';
  b.add(J.head, ellipsoid(0.091, 0.1, 0.103), b.mat(hair), [0, 0.124, -0.012]);
  b.add(J.head, ellipsoid(0.055, 0.024, 0.05), b.mat(hair), [-0.028, 0.196, 0.058], [0, 0, 20]);
  b.add(J.head, slab(0.07, 0.012, 0.004, 0.004), b.mat(sheen), [-0.02, 0.21, 0.07], [-20, 0, 70], { outline: false });
  for (const [s] of SIDES) b.add(J.head, slab(0.1, 0.02, 0.012, 0.012), b.mat(hair), [0.079 * s, 0.13, 0.05], [0, 0, 6 * s]);
  b.add(J.head, ellipsoid(0.04, 0.034, 0.036), b.mat(hair), [0, 0.215, -0.075]);
  b.add(J.head, new THREE.CylinderGeometry(0.0045, 0.0045, 0.13, 6), b.mat(gold, { emissive: '#5a3a00' }), [0.0, 0.225, -0.075], [0, 0, 70], { outline: false });
  b.add(J.head, ellipsoid(0.012, 0.012, 0.012, 8, 6), b.mat(red), [0.06, 0.247, -0.075], [0, 0, 0], { outline: false });
  b.chain(
    J.head,
    [0, 0.232, -0.09],
    [146, 0, 0],
    8,
    0.078,
    (k, jt) => {
      const r = 0.04 - k * 0.0035;
      b.add(jt, ellipsoid(r, 0.06, r * 0.8, 12, 8), b.mat(hair), [0, -0.035, 0]);
      if (k % 2 === 0) b.add(jt, slab(0.05, 0.006, 0.002, 0.002), b.mat(sheen), [0.01, -0.012, r * 0.75], [0, 0, 6], { outline: false });
    },
    { amp: 0.12, freq: 2.2, phase: 0.3, axis: 'xz', whip: 1.8, bend: -20 },
  );
  // drop earrings with glints
  for (const [s] of SIDES) {
    b.add(J.head, ellipsoid(0.006, 0.016, 0.006, 8, 6), b.mat(gold, { emissive: '#5a3a00' }), [0.084 * s, 0.035, 0.0], [0, 0, 0], { outline: false });
    if (b.mode === 'toon') {
      const g = glowSprite('#fff1b0', 0.045, 0.75);
      g.position.set(0.086 * s, 0.03, 0.01);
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
    if (tm.isMeshToonMaterial && tm.color.getHexString() === 'f2c3a2') tm.emissive.set('#2a1410');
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
    if (tm.isMeshToonMaterial && c.skins.has(tm.color.getHexString()) && tm.emissive.getHex() === 0) tm.emissive.set('#2e1812');
  }
  const materials: THREE.Material[] = [...b.materials.values()];
  if (b.outline) materials.push(b.outline);
  if (b.spirit) materials.push(b.spirit);
  return {
    id: def.id,
    root,
    joints: r.J,
    chains: b.chains,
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
}

/** Close eyes (0 open … 1 shut). Even-indexed eye meshes are the left eye. */
export function setEyes(m: HeroModel, shut: number, which: 'both' | 'left' | 'right' = 'both'): void {
  m.eyes.forEach((e, i) => {
    const isLeft = i % 2 === 0;
    const apply = which === 'both' || (which === 'left' ? isLeft : !isLeft);
    e.scale.y = apply ? Math.max(0.08, 1 - shut) : 1;
  });
}
