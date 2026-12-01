import { useEffect, useRef } from 'react';
import * as THREE from 'three';
import { capDpr, frameGate, useFxTier } from '../../utils/perf.js';
import { getCharacter } from './characters.js';
import { addHeroLights } from './lights.js';
import { type HeroModel, type PoseName, buildHero, poseHero } from './models.js';
import { disposeTree } from './toon.js';

interface CharacterPreviewProps {
  id: number;
  height: number;
  className?: string;
}

const CYCLE: PoseName[] = ['idle', 'win', 'allin', 'win2'];

/**
 * Small turntable view of a character. Owns one WebGL context; disposed on unmount.
 */
export function CharacterPreview({ id, height, className = '' }: CharacterPreviewProps) {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const idRef = useRef(id);
  const swapRef = useRef<((next: number) => void) | null>(null);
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
    const w = Math.round(height * 0.62);
    renderer.setPixelRatio(capDpr(1.75));
    renderer.setSize(w, height);
    renderer.setClearColor(0x000000, 0);
    renderer.domElement.style.display = 'block';
    host.appendChild(renderer.domElement);

    const scene = new THREE.Scene();
    const camera = new THREE.PerspectiveCamera(26, w / height, 0.1, 50);
    camera.position.set(0, 1.05, 5.0);
    camera.lookAt(0, 1.02, 0);
    let lights = addHeroLights(scene, getCharacter(idRef.current).color);

    let model: HeroModel | null = null;
    let spin = 0;
    const load = (cid: number) => {
      if (model) {
        scene.remove(model.root);
        disposeTree(model.root);
      }
      model = buildHero(cid, 'toon');
      const s = 2.0 / model.height;
      model.root.scale.setScalar(s);
      scene.add(model.root);
      lights.rim.color.set(getCharacter(cid).color);
      spin = 1;
    };
    load(idRef.current);
    swapRef.current = (next) => {
      idRef.current = next;
      load(next);
    };

    let raf = 0;
    const start = performance.now();
    let last = start;
    const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
    const gate = frameGate(tier === 'high' ? 40 : 24);
    const tick = (now: number) => {
      raf = requestAnimationFrame(tick);
      if (document.hidden || !gate(now)) return;
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      const t = (now - start) / 1000;
      if (!model) return;
      const slot = Math.floor(t / 3.2) % CYCLE.length;
      const local = (t % 3.2) / 0.55;
      const from = model.poses[CYCLE[(slot + CYCLE.length - 1) % CYCLE.length]] ?? model.poses.idle;
      const to = model.poses[CYCLE[slot]] ?? model.poses.idle;
      const k = local >= 1 ? 1 : 1 + 2.4 * Math.pow(local - 1, 3) + 1.4 * Math.pow(local - 1, 2);
      poseHero(model, from, to, k, t, local < 1.6 ? Math.max(0, 1.6 - local) : 0.2);
      spin = Math.max(0, spin - dt * 2.2);
      model.root.rotation.y = (reduced ? 0 : Math.sin(t * 0.6) * 0.42) + spin * spin * Math.PI * 2;
      for (const g of model.eyeGlows) g.material.opacity = 0.65 + Math.sin(t * 5) * 0.25;
      renderer.render(scene, camera);
    };
    raf = requestAnimationFrame(tick);

    return () => {
      cancelAnimationFrame(raf);
      swapRef.current = null;
      if (model) disposeTree(model.root);
      scene.clear();
      void lights;
      lights = null as unknown as typeof lights;
      renderer.dispose();
      renderer.forceContextLoss();
      renderer.domElement.remove();
    };
  }, [height, tier]);

  useEffect(() => {
    if (idRef.current !== id) swapRef.current?.(id);
    idRef.current = id;
  }, [id]);

  return <div ref={hostRef} className={className} style={{ width: Math.round(height * 0.62), height }} />;
}
