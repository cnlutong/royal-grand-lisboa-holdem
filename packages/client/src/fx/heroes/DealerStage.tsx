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

const DURATION: Record<DealerAction, number> = {
  shuffle: 1.0,
  deal: 1.2,
  reveal: 0.9,
  gasp: 1.2,
  announce: 1.4,
  celebrate: 1.4,
  wink: 0.9,
};

const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const smooth = (x: number) => x * x * (3 - 2 * x);

/** Frame rates: the idle sway is slow, so it doesn't need many frames. */
const FPS = {
  high: { idle: 20, action: 30 },
  low: { idle: 12, action: 24 },
} as const;
/** while a full-screen cut-in covers the table */
const FPS_COVERED = 8;

/**
 * The house dealer standing behind the table (mid-thigh up). Transparent,
 * 12–30fps by tier and activity, DPR ≤ 1.5 (1 on low), paused while the tab
 * is hidden or the stage is off-screen. Driven via `dealer.act()`.
 *
 * This loop never stops while seated, so it is the steady-state heat source:
 * keep it cheap.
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
      // The table rail covers the bottom ~25% of the box, so the top 75% must hold
      // crown → corset. Frame y ..2.12 (model is ~2.0 tall; a little headroom),
      // widening the view on narrow boxes so the shoulders never crop.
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

    let action: { a: DealerAction; t0: number } | null = null;
    let nextBlink = 2 + Math.random() * 3;
    const poses = model.poses as unknown as Record<string, Pose>;
    const idle = poses.idle;
    const t0 = performance.now();
    const now = () => (performance.now() - t0) / 1000;

    const unregister = registerDealer({
      act(a) {
        action = { a, t0: now() };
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

      let target: Pose = idle;
      let k = 0;
      let local = 0;
      if (action) {
        local = t - action.t0;
        const d = DURATION[action.a];
        if (local > d) action = null;
        else {
          target = poses[action.a] ?? idle;
          k = smooth(clamp01(local / 0.22)) * (1 - smooth(clamp01((local - (d - 0.3)) / 0.3)));
        }
      }
      poseHero(model, idle, target, k, t, 0.35 + k * 0.6);
      const J = model.joints;
      // idle weight shift
      J.hips.rotation.z += Math.sin(t * 0.7) * 0.035;
      J.hips.position.x = Math.sin(t * 0.7) * 0.012;
      J.head.rotation.z += Math.sin(t * 0.5 + 1) * 0.03;
      // action-specific rhythm on top of the held pose
      if (action) {
        const w = k;
        switch (action.a) {
          case 'shuffle':
            J.elbowL.rotation.x += Math.sin(local * 26) * 0.18 * w;
            J.elbowR.rotation.x -= Math.sin(local * 26) * 0.18 * w;
            J.fingersL.rotation.z += Math.sin(local * 40) * 0.3 * w;
            J.fingersR.rotation.z += Math.sin(local * 40 + 1) * 0.3 * w;
            break;
          case 'deal': {
            const flick = Math.max(0, Math.sin(local * 22));
            J.shoulderR.rotation.y += -flick * 0.5 * w;
            J.handR.rotation.x += -flick * 0.6 * w;
            J.chest.rotation.y += Math.sin(local * 5) * 0.1 * w;
            break;
          }
          case 'reveal':
            J.shoulderR.rotation.y += (smooth(clamp01(local / 0.6)) - 0.5) * 0.9 * w;
            break;
          case 'celebrate': {
            const clap = Math.abs(Math.sin(local * 16));
            J.shoulderL.rotation.y += clap * 0.35 * w;
            J.shoulderR.rotation.y -= clap * 0.35 * w;
            break;
          }
          case 'announce':
            J.head.rotation.x -= 0.08 * w;
            break;
          default:
            break;
        }
      }
      // blinks & winks
      let shut = 0;
      if (t > nextBlink) {
        const bl = t - nextBlink;
        shut = 1 - Math.abs(bl - 0.07) / 0.07;
        if (bl > 0.14) nextBlink = t + 2.5 + Math.random() * 3.5;
      }
      setEyes(model, Math.max(0, shut));
      if (action?.a === 'wink') setEyes(model, clamp01(1 - Math.abs(local - 0.45) / 0.3), 'right');
      if (action?.a === 'gasp') {
        for (const e of model.eyes) {
          const base = (e.userData.baseScale as [number, number] | undefined) ?? [1, 1];
          e.scale.set(base[0] * 1.12, base[1] * 1.22, 1);
        }
      }
      for (const g of model.eyeGlows) g.material.opacity = 0.15 + Math.max(0, Math.sin(t * 1.7)) * 0.2;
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
