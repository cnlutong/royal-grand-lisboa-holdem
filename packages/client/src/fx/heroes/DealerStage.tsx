import { useEffect, useRef } from 'react';
import * as THREE from 'three';
import { type DealerAction, registerDealer } from './dealer.js';
import { addHeroLights } from './lights.js';
import { type HeroModel, buildHero, poseHero, setEyes } from './models.js';
import type { Pose } from './rig.js';
import { disposeTree } from './toon.js';
import { cutIn } from '../bridge.js';
import { capDpr, frameGate, reportFrame, useFxTier } from '../../utils/perf.js';

interface DealerStageProps {
  width: number;
  height: number;
  className?: string;
}

type FidgetName = 'fidget_look' | 'fidget_hair' | 'fidget_sway' | 'fidget_shuffle' | 'fidget_wink';
type LiveMove = DealerAction | FidgetName;

const DURATION: Record<LiveMove, number> = {
  shuffle: 1.5,
  deal: 1.35,
  reveal: 1.05,
  gasp: 1.35,
  announce: 1.55,
  celebrate: 1.55,
  wink: 1.25,
  kiss: 1.5,
  beckon: 1.35,
  nod: 0.95,
  excited: 1.3,
  pity: 1.2,
  hurry: 1.35,
  fidget_look: 2.3,
  fidget_hair: 2.1,
  fidget_sway: 2.2,
  fidget_shuffle: 1.9,
  fidget_wink: 1.6,
};

const EXTRA_POSES: Record<Exclude<LiveMove, 'shuffle' | 'deal' | 'reveal' | 'gasp' | 'announce' | 'celebrate' | 'wink'>, Pose> = {
  kiss: {
    hips: [0, -8, -8],
    spine: [4, 0, 0],
    chest: [4, 8, 3],
    head: [2, -10, 14],
    shoulderR: [-66, -12, -18],
    elbowR: [-122, 0, 0],
    handR: [-14, 0, -18],
    fingersR: [0, 0, 6],
    shoulderL: [-18, 0, 12],
    elbowL: [-54, 0, 0],
  },
  beckon: {
    spine: [7, 0, 0],
    chest: [4, -6, 2],
    head: [-6, 6, 8],
    shoulderR: [-64, 10, 8],
    elbowR: [-68, 0, 0],
    handR: [-26, 0, -12],
    fingersR: [0, 0, -18],
    shoulderL: [-20, 0, 10],
    elbowL: [-56, 0, 0],
  },
  nod: {
    spine: [4, 0, 0],
    chest: [3, 0, 2],
    head: [12, -4, 6],
    shoulderR: [-24, 0, 8],
    elbowR: [-62, 0, 0],
    shoulderL: [-18, 0, 10],
    elbowL: [-52, 0, 0],
  },
  excited: {
    spine: [8, 0, 0],
    chest: [6, 0, 0],
    head: [-8, 0, 8],
    shoulderL: [-46, 0, -12],
    elbowL: [-96, 26, 0],
    fingersL: [0, 0, 8],
    shoulderR: [-46, 0, -12],
    elbowR: [-96, 26, 0],
    fingersR: [0, 0, 8],
  },
  pity: {
    hips: [0, 0, 6],
    spine: [4, 0, 0],
    chest: [2, 6, -3],
    head: [8, -8, -14],
    shoulderR: [-24, 0, 4],
    elbowR: [-68, 0, 0],
    shoulderL: [-12, 0, 12],
    elbowL: [-42, 0, 0],
  },
  hurry: {
    spine: [6, 0, 0],
    chest: [4, -8, 3],
    head: [2, 8, 13],
    shoulderR: [-52, 6, -6],
    elbowR: [-96, 0, 0],
    handR: [12, 0, -12],
    shoulderL: [-22, 0, 10],
    elbowL: [-58, 0, 0],
  },
  fidget_look: {
    hips: [0, 6, -6],
    chest: [0, -12, 2],
    head: [2, -16, 6],
    shoulderR: [-22, 0, 10],
    elbowR: [-58, 0, 0],
    shoulderL: [-18, 0, 12],
    elbowL: [-50, 0, 0],
  },
  fidget_hair: {
    hips: [0, 0, -9],
    chest: [-2, 8, 4],
    head: [-2, -10, 13],
    shoulderR: [-68, 0, -14],
    elbowR: [-128, 0, 0],
    handR: [0, 0, -16],
    fingersR: [0, 0, 4],
    shoulderL: [-16, 0, 12],
    elbowL: [-48, 0, 0],
  },
  fidget_sway: {
    hips: [0, -8, 7],
    spine: [-4, 0, 0],
    chest: [-4, 10, -4],
    head: [-4, -8, -10],
    shoulderL: [-26, 0, 8],
    elbowL: [-62, 0, 0],
    shoulderR: [-18, 0, 12],
    elbowR: [-52, 0, 0],
  },
  fidget_shuffle: {
    spine: [5, 0, 0],
    head: [8, -4, 4],
    shoulderL: [-34, 0, -12],
    elbowL: [-76, 18, 0],
    fingersL: [0, 0, -34],
    shoulderR: [-34, 0, -12],
    elbowR: [-76, 18, 0],
    fingersR: [0, 0, -34],
  },
  fidget_wink: {
    hips: [0, 0, -8],
    chest: [2, 6, 3],
    head: [-2, -10, 14],
    shoulderR: [-52, 0, -8],
    elbowR: [-126, 0, 0],
    handR: [0, 0, -20],
    fingersR: [0, 0, 4],
    shoulderL: [-20, 0, 8],
    elbowL: [-56, 0, 0],
  },
};

const FIDGET_POOL: FidgetName[] = ['fidget_look', 'fidget_hair', 'fidget_sway', 'fidget_shuffle', 'fidget_wink'];

const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const smooth = (x: number) => x * x * (3 - 2 * x);

/** Frame rates: smooth enough for lively gestures while staying light on steady-state power. */
const FPS = {
  high: { idle: 24, action: 30 },
  low: { idle: 14, action: 24 },
} as const;
/** while a full-screen cut-in covers the table */
const FPS_COVERED = 8;

/**
 * The house dealer standing behind the table (mid-thigh up). Transparent,
 * 14–30fps by tier and activity, DPR ≤ 1.5 (1 on low), paused while the tab
 * is hidden or the stage is off-screen. Driven via `dealer.act()` & `dealer.lookAt()`,
 * plus autonomous living idle micro-actions, double blinks, and gaze tracking.
 */
export function DealerStage({ width, height, className = '' }: DealerStageProps) {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const sizeRef = useRef<((w: number, h: number) => void) | null>(null);
  const sizeNow = useRef({ width, height });
  sizeNow.current = { width, height };
  const tier = useFxTier();

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;
    let renderer: THREE.WebGLRenderer;
    try {
      renderer = new THREE.WebGLRenderer({ alpha: true, antialias: tier === 'high', powerPreference: 'low-power' });
    } catch {
      return;
    }
    renderer.setClearColor(0x000000, 0);
    renderer.setPixelRatio(capDpr(1.5));
    renderer.domElement.style.cssText = 'display:block;width:100%;height:100%';
    host.appendChild(renderer.domElement);

    const scene = new THREE.Scene();
    const lights = addHeroLights(scene, '#ff3a4c');
    lights.key.intensity = 2.2;
    const cam = new THREE.PerspectiveCamera(24, 1, 0.1, 30);
    const model: HeroModel = buildHero(99, 'toon');
    model.root.scale.setScalar(2 / model.height);
    scene.add(model.root);

    const resize = (w: number, h: number) => {
      renderer.setSize(Math.max(1, w), Math.max(1, h), false);
      cam.aspect = w / Math.max(1, h);
      const aspect = w / Math.max(1, h);
      const visH = Math.max(1.08, 0.78 / Math.max(0.4, aspect));
      const top = 2.12;
      const half = Math.tan((cam.fov / 2) * (Math.PI / 180));
      const cy = top - visH / 2;
      cam.position.set(0, cy + 0.04, visH / (2 * half));
      cam.lookAt(0, cy, 0);
      cam.updateProjectionMatrix();
    };
    sizeRef.current = resize;
    resize(sizeNow.current.width, sizeNow.current.height);

    let visible = true;
    const io =
      typeof IntersectionObserver !== 'undefined'
        ? new IntersectionObserver((es) => {
            visible = es.some((e) => e.isIntersecting);
          })
        : null;
    io?.observe(host);

    let action: { a: LiveMove; t0: number } | null = null;
    let nextBlink = 1.6 + Math.random() * 2.2;
    let doubleBlink = false;
    let nextFidget = 3.2 + Math.random() * 2.2;
    let fidgetBag: FidgetName[] = [];
    let gazeTargetX = 0;
    let gazeTargetY = 0;
    let gazeX = 0;
    let gazeY = 0;

    const poses: Record<string, Pose> = {
      ...(model.poses as unknown as Record<string, Pose>),
      ...EXTRA_POSES,
    };
    const idle = poses.idle;
    const t0 = performance.now();
    const now = () => (performance.now() - t0) / 1000;
    let prevT = 0;

    const pickFidget = (): FidgetName => {
      if (!fidgetBag.length) {
        fidgetBag = [...FIDGET_POOL].sort(() => Math.random() - 0.5);
      }
      return fidgetBag.pop()!;
    };

    const unregister = registerDealer({
      act(a) {
        action = { a, t0: now() };
        nextFidget = now() + DURATION[a] + 3.0 + Math.random() * 2.6;
      },
      lookAt(normX, normY = 0) {
        gazeTargetX = Math.max(-1, Math.min(1, normX));
        gazeTargetY = Math.max(-1, Math.min(1, normY));
      },
      handPoint() {
        const p = model.joints.handR.getWorldPosition(new THREE.Vector3()).project(cam);
        const r = renderer.domElement.getBoundingClientRect();
        if (r.width === 0) return null;
        return { x: r.left + ((p.x + 1) / 2) * r.width, y: r.top + ((1 - p.y) / 2) * r.height };
      },
    });

    let raf = 0;
    let lastRaf = 0;
    const fps = FPS[tier];
    const gate = frameGate(fps.idle);
    const tick = (ms: number) => {
      raf = requestAnimationFrame(tick);
      if (lastRaf) reportFrame(ms - lastRaf, ms);
      lastRaf = ms;
      if (document.hidden || !visible) return;
      gate.fps = cutIn.isBusy() ? FPS_COVERED : action ? fps.action : fps.idle;
      if (!gate(ms)) return;
      const t = now();
      const dt = Math.min(0.1, Math.max(0.001, t - prevT));
      prevT = t;

      // Smooth damped gaze tracking
      const gk = Math.min(1, dt * 4.5);
      gazeX += (gazeTargetX - gazeX) * gk;
      gazeY += (gazeTargetY - gazeY) * gk;

      // Autonomous living micro-actions so the dealer always feels expressive & alive
      if (!action && t > nextFidget) {
        action = { a: pickFidget(), t0: t };
        nextFidget = t + DURATION[action.a] + 3.4 + Math.random() * 2.8;
      }

      let target: Pose = idle;
      let k = 0;
      let local = 0;
      if (action) {
        local = t - action.t0;
        const d = DURATION[action.a];
        if (local > d) {
          action = null;
        } else {
          target = poses[action.a] ?? idle;
          const enter = smooth(clamp01(local / 0.24));
          const exit = 1 - smooth(clamp01((local - (d - 0.34)) / 0.34));
          k = enter * exit;
        }
      }
      poseHero(model, idle, target, k, t, 0.42 + k * 0.65);
      const J = model.joints;

      // Richer continuous living idle sway, weight shift, shoulder/wrist cadence & glances
      const live = 1 - k * 0.55;
      const sway = (Math.sin(t * 0.85) + 0.32 * Math.sin(t * 1.52 + 0.7)) * live;
      const breathArm = Math.sin(t * 2.4 - 0.8) * 0.045 * live;
      J.hips.rotation.z += sway * 0.052;
      J.hips.position.x = sway * 0.018;
      J.chest.rotation.y += (Math.sin(t * 0.55 + 0.4) * 0.055 * live) + gazeX * 0.09 * live;
      J.head.rotation.y += (Math.sin(t * 0.48) + 0.35 * Math.sin(t * 1.05 + 1.2)) * 0.095 * live + gazeX * 0.22 * (0.45 + 0.55 * live);
      J.head.rotation.z += (Math.sin(t * 0.68 + 1.0) + 0.25 * Math.sin(t * 1.3)) * 0.055 * live;
      J.head.rotation.x += gazeY * 0.08 * (0.45 + 0.55 * live);
      J.shoulderL.rotation.z += breathArm;
      J.shoulderR.rotation.z -= breathArm;
      J.elbowL.rotation.x -= breathArm * 1.3;
      J.elbowR.rotation.x -= breathArm * 1.3;
      J.handL.rotation.x += Math.sin(t * 2.4 - 1.5) * 0.05 * live;
      J.handR.rotation.x += Math.sin(t * 2.4 - 1.5) * 0.05 * live;

      // Action-specific rhythm & expressiveness on top of the held pose
      if (action) {
        const w = k;
        switch (action.a) {
          case 'shuffle':
          case 'fidget_shuffle':
            J.elbowL.rotation.x += Math.sin(local * 22) * 0.16 * w;
            J.elbowR.rotation.x -= Math.sin(local * 22) * 0.16 * w;
            J.fingersL.rotation.z += Math.sin(local * 36) * 0.28 * w;
            J.fingersR.rotation.z += Math.sin(local * 36 + 1) * 0.28 * w;
            break;
          case 'deal': {
            const flick = Math.max(0, Math.sin(local * 22));
            J.shoulderR.rotation.y += -flick * 0.48 * w;
            J.handR.rotation.x += -flick * 0.58 * w;
            J.chest.rotation.y += Math.sin(local * 5.2) * 0.14 * w;
            J.head.rotation.y += Math.sin(local * 5.2) * 0.12 * w;
            break;
          }
          case 'reveal':
            J.shoulderR.rotation.y += (smooth(clamp01(local / 0.6)) - 0.5) * 0.9 * w;
            break;
          case 'celebrate': {
            const clap = Math.abs(Math.sin(local * 15));
            J.shoulderL.rotation.y += clap * 0.34 * w;
            J.shoulderR.rotation.y -= clap * 0.34 * w;
            J.head.rotation.z += Math.sin(local * 7.5) * 0.08 * w;
            break;
          }
          case 'beckon':
            J.handR.rotation.x += Math.sin(local * 12) * 0.28 * w;
            J.fingersR.rotation.z += Math.sin(local * 12) * 0.22 * w;
            break;
          case 'hurry':
            J.handR.rotation.x += Math.sin(local * 15) * 0.22 * w;
            J.head.rotation.z += Math.sin(local * 5.5) * 0.06 * w;
            break;
          case 'kiss': {
            const send = smooth(clamp01((local - 0.52) / 0.35));
            J.shoulderR.rotation.x -= send * 0.22 * w;
            J.elbowR.rotation.x += send * 0.55 * w;
            J.handR.rotation.x -= send * 0.35 * w;
            break;
          }
          case 'fidget_look': {
            // Smooth sweep left -> right across the table
            const sweep = Math.sin((local / DURATION.fidget_look) * Math.PI * 2);
            J.head.rotation.y += sweep * 0.26 * w;
            J.chest.rotation.y += sweep * 0.1 * w;
            break;
          }
          case 'announce':
            J.head.rotation.x -= 0.08 * w;
            break;
          default:
            break;
        }
      }

      // Expressive eyes: natural blinks + occasional double blinks, wink, happy squint, wide gasp
      let shut = 0;
      if (t > nextBlink) {
        const bl = t - nextBlink;
        shut = 1 - Math.abs(bl - 0.075) / 0.075;
        if (bl > 0.15) {
          if (doubleBlink) {
            doubleBlink = false;
            nextBlink = t + 0.12;
          } else {
            doubleBlink = Math.random() < 0.22;
            nextBlink = t + 2.2 + Math.random() * 3.0;
          }
        }
      }
      setEyes(model, Math.max(0, shut));
      if (action?.a === 'wink' || action?.a === 'fidget_wink' || action?.a === 'kiss') {
        const peak = action.a === 'kiss' ? 0.55 : 0.45;
        setEyes(model, clamp01(1 - Math.abs(local / DURATION[action.a] - peak) / 0.32), 'right');
      } else if (action?.a === 'celebrate' || action?.a === 'excited') {
        // Warm cheerful eye squint at peak
        setEyes(model, k * 0.28, 'both');
      } else if (action?.a === 'gasp') {
        for (const e of model.eyes) {
          const base = (e.userData.baseScale as [number, number] | undefined) ?? [1, 1];
          e.scale.set(base[0] * (1 + 0.14 * k), base[1] * (1 + 0.24 * k), 1);
        }
      }
      const glowBoost = action && (action.a === 'wink' || action.a === 'celebrate' || action.a === 'excited' || action.a === 'kiss') ? 0.22 * k : 0;
      for (const g of model.eyeGlows) g.material.opacity = 0.18 + Math.max(0, Math.sin(t * 2.1)) * 0.22 + glowBoost;
      renderer.render(scene, cam);
    };
    raf = requestAnimationFrame(tick);

    return () => {
      cancelAnimationFrame(raf);
      io?.disconnect();
      unregister();
      sizeRef.current = null;
      disposeTree(model.root);
      scene.clear();
      renderer.dispose();
      renderer.forceContextLoss();
      renderer.domElement.remove();
    };
  }, [tier]);

  useEffect(() => {
    sizeRef.current?.(width, height);
  }, [width, height]);

  return <div ref={hostRef} className={className} style={{ width, height, pointerEvents: 'none' }} />;
}
