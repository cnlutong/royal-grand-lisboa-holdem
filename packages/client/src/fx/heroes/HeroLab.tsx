import { useEffect, useRef } from 'react';
import * as THREE from 'three';
import { getCharacter } from './characters.js';
import { addHeroLights } from './lights.js';
import { type HeroModel, buildHero, poseHero } from './models.js';
import type { Pose } from './rig.js';

/**
 * Dev-only inspection page (open `/#lab`). Renders every character full-body
 * and as a head close-up with one renderer + scissor viewports.
 * Query: #lab?pose=idle&rot=0.3&t=0  (poses=a,b,c sets one pose per column)
 */
export function HeroLab() {
  const hostRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const host = hostRef.current!;
    const params = new URLSearchParams(location.hash.split('?')[1] ?? '');
    const poseName = params.get('pose') ?? 'idle';
    const poseList = params.get('poses')?.split(',') ?? [];
    const rot = Number(params.get('rot') ?? '0.35');
    const view = params.get('view') ?? 'both';
    const zoom = Number(params.get('zoom') ?? '1');
    const ids = (params.get('ids') ?? '0,1,2,3,4,5,6,7,99').split(',').map(Number);
    const W = window.innerWidth;
    const H = window.innerHeight;
    const renderer = new THREE.WebGLRenderer({ antialias: true });
    renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    renderer.setSize(W, H);
    renderer.setScissorTest(true);
    host.appendChild(renderer.domElement);

    const cols = ids.length;
    const cw = W / cols;
    const items = ids.map((id, col) => {
      const scene = new THREE.Scene();
      scene.background = new THREE.Color('#2a1a22');
      addHeroLights(scene, getCharacter(id).color);
      const m: HeroModel = buildHero(id, 'toon');
      m.root.scale.setScalar(2 / m.height);
      scene.add(m.root);
      const pose = ((m.poses as unknown as Record<string, Pose>)[poseList[col] ?? poseName] ?? m.poses.idle) as Pose;
      return { id, scene, m, pose };
    });
    const camFull = new THREE.PerspectiveCamera(26, cw / (H * 0.5), 0.05, 50);
    const camHead = new THREE.PerspectiveCamera(22, cw / (H * 0.5), 0.05, 50);
    const head = new THREE.Vector3();

    let raf = 0;
    const t0 = performance.now();
    const tick = (now: number) => {
      raf = requestAnimationFrame(tick);
      const t = params.has('t') ? Number(params.get('t')) : (now - t0) / 1000;
      items.forEach((it, i) => {
        poseHero(it.m, it.m.poses.idle, it.pose, 1, t, 0.2);
        it.m.root.rotation.y = rot;
        it.m.root.updateMatrixWorld(true);
        const x = Math.round(i * cw);
        // full body (top half)
        camFull.position.set(0, 1.05, 5.2);
        camFull.lookAt(0, 1.0, 0);
        const fullH = view === 'both' ? H * 0.5 : view === 'full' ? H : 0;
        const headH = view === 'both' ? H * 0.5 : view === 'head' ? H : 0;
        camFull.aspect = cw / Math.max(1, fullH);
        camFull.updateProjectionMatrix();
        camHead.aspect = cw / Math.max(1, headH);
        camHead.updateProjectionMatrix();
        if (fullH) {
          renderer.setViewport(x, H - fullH, cw, fullH);
          renderer.setScissor(x, H - fullH, cw, fullH);
          renderer.render(it.scene, camFull);
        }
        // head close-up (bottom half)
        it.m.joints.head.getWorldPosition(head);
        head.y += 0.11 * (2 / it.m.height);
        if (!headH) return;
        camHead.position.set(head.x, head.y + 0.02, head.z + 1.1 / zoom);
        camHead.lookAt(head.x, head.y - 0.02, head.z);
        renderer.setViewport(x, 0, cw, headH);
        renderer.setScissor(x, 0, cw, headH);
        renderer.render(it.scene, camHead);
      });
    };
    raf = requestAnimationFrame(tick);
    return () => {
      cancelAnimationFrame(raf);
      renderer.dispose();
      renderer.domElement.remove();
    };
  }, []);

  return <div ref={hostRef} style={{ position: 'fixed', inset: 0, background: '#000' }} />;
}
