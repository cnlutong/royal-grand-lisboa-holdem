import * as THREE from 'three';

/**
 * One WebGL context for every full-screen overlay (fx3d particles and the
 * character cut-ins).
 *
 * The overlays sit at different depths in the DOM (fx3d under the cut-in's
 * background, the cut-in's 3D between its DOM background and DOM titles), so
 * they can't share a <canvas>. Instead the renderer draws into an
 * OffscreenCanvas and each frame is handed to the overlay's own visible
 * canvas with `transferToImageBitmap()` — a zero-copy buffer swap. One
 * context means one set of compiled programs, textures and drawing buffers
 * (a full-screen MSAA buffer is tens of MB on a phone) instead of two.
 *
 * Where OffscreenCanvas WebGL isn't available every view simply gets its own
 * renderer, which is how it worked before.
 */
export interface GLView {
  /** the element to put in the DOM */
  readonly canvas: HTMLCanvasElement;
  /** the (possibly shared) renderer: use for compile / PMREM / info, not for drawing to screen */
  readonly renderer: THREE.WebGLRenderer;
  readonly shared: boolean;
  /** CSS size and pixel ratio this view wants; applied lazily before each draw */
  setSize(w: number, h: number, dpr: number): void;
  /** draw and present */
  render(scene: THREE.Object3D, camera: THREE.Camera): void;
  /** draw without presenting (warm-up: compiles and uploads everything the scene uses) */
  renderHidden(scene: THREE.Object3D, camera: THREE.Camera): void;
  /** present an empty frame */
  clear(): void;
  onContextLost(cb: () => void): () => void;
  isContextLost(): boolean;
  dispose(): void;
}

interface Shared {
  renderer: THREE.WebGLRenderer;
  canvas: OffscreenCanvas;
  refs: number;
}

const pools = new Map<boolean, Shared>();
let offscreenOk: boolean | null = null;

function canShare(): boolean {
  if (offscreenOk !== null) return offscreenOk;
  offscreenOk = false;
  try {
    if (typeof OffscreenCanvas === 'undefined' || !('transferToImageBitmap' in OffscreenCanvas.prototype)) return false;
    if (!document.createElement('canvas').getContext('bitmaprenderer')) return false;
    offscreenOk = true;
  } catch {
    offscreenOk = false;
  }
  return offscreenOk;
}

function acquireShared(antialias: boolean): Shared | null {
  const hit = pools.get(antialias);
  if (hit && !hit.renderer.getContext().isContextLost()) {
    hit.refs++;
    return hit;
  }
  try {
    const canvas = new OffscreenCanvas(1, 1);
    const renderer = new THREE.WebGLRenderer({
      canvas: canvas as unknown as HTMLCanvasElement,
      alpha: true,
      antialias,
      premultipliedAlpha: true,
      powerPreference: 'default',
    });
    renderer.setClearColor(0x000000, 0);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.NoToneMapping;
    const s: Shared = { renderer, canvas, refs: 1 };
    pools.set(antialias, s);
    return s;
  } catch {
    offscreenOk = false;
    return null;
  }
}

function releaseShared(antialias: boolean, s: Shared): void {
  if (--s.refs > 0) return;
  if (pools.get(antialias) === s) pools.delete(antialias);
  s.renderer.dispose();
  s.renderer.forceContextLoss();
}

/** Resize only on change: every resize reallocates the drawing buffer. */
function applySize(r: THREE.WebGLRenderer, w: number, h: number, dpr: number): void {
  const size = r.getSize(tmp);
  if (size.x === w && size.y === h && r.getPixelRatio() === dpr) return;
  r.setPixelRatio(dpr);
  r.setSize(w, h, false);
}
const tmp = new THREE.Vector2();

/** A view onto the shared overlay context (or its own context as a fallback). */
export function createView(antialias: boolean): GLView | null {
  let w = 1;
  let h = 1;
  let dpr = 1;
  const css = (c: HTMLCanvasElement) => {
    c.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;display:block;pointer-events:none';
    c.setAttribute('aria-hidden', 'true');
  };

  const shared = canShare() ? acquireShared(antialias) : null;
  if (shared) {
    const canvas = document.createElement('canvas');
    css(canvas);
    const ctx = canvas.getContext('bitmaprenderer');
    if (ctx) {
      const r = shared.renderer;
      let disposed = false;
      const present = () => {
        const pw = Math.max(1, Math.floor(w * dpr));
        const ph = Math.max(1, Math.floor(h * dpr));
        if (canvas.width !== pw) canvas.width = pw;
        if (canvas.height !== ph) canvas.height = ph;
        ctx.transferFromImageBitmap(shared.canvas.transferToImageBitmap());
      };
      return {
        canvas,
        renderer: r,
        shared: true,
        setSize(nw, nh, nd) {
          w = nw;
          h = nh;
          dpr = nd;
        },
        render(scene, camera) {
          if (disposed) return;
          applySize(r, w, h, dpr);
          r.setRenderTarget(null);
          r.render(scene, camera);
          present();
        },
        renderHidden(scene, camera) {
          if (disposed) return;
          applySize(r, w, h, dpr);
          r.render(scene, camera);
          r.clear();
        },
        clear() {
          if (disposed) return;
          applySize(r, w, h, dpr);
          r.setRenderTarget(null);
          r.clear();
          present();
        },
        onContextLost(cb) {
          const fn = (e: Event) => {
            e.preventDefault();
            cb();
          };
          shared.canvas.addEventListener('webglcontextlost', fn);
          return () => shared.canvas.removeEventListener('webglcontextlost', fn);
        },
        isContextLost: () => r.getContext().isContextLost(),
        dispose() {
          if (disposed) return;
          disposed = true;
          canvas.remove();
          releaseShared(antialias, shared);
        },
      };
    }
    releaseShared(antialias, shared);
  }

  // fallback: a context of its own
  let r: THREE.WebGLRenderer;
  try {
    r = new THREE.WebGLRenderer({ alpha: true, antialias, premultipliedAlpha: true, powerPreference: 'default' });
  } catch {
    return null;
  }
  r.setClearColor(0x000000, 0);
  r.outputColorSpace = THREE.SRGBColorSpace;
  r.toneMapping = THREE.NoToneMapping;
  css(r.domElement);
  return {
    canvas: r.domElement,
    renderer: r,
    shared: false,
    setSize(nw, nh, nd) {
      w = nw;
      h = nh;
      dpr = nd;
    },
    render(scene, camera) {
      applySize(r, w, h, dpr);
      r.render(scene, camera);
    },
    renderHidden(scene, camera) {
      applySize(r, w, h, dpr);
      r.render(scene, camera);
      r.clear();
    },
    clear() {
      r.clear();
    },
    onContextLost(cb) {
      const fn = (e: Event) => {
        e.preventDefault();
        cb();
      };
      r.domElement.addEventListener('webglcontextlost', fn);
      return () => r.domElement.removeEventListener('webglcontextlost', fn);
    },
    isContextLost: () => r.getContext().isContextLost(),
    dispose() {
      r.domElement.remove();
      r.dispose();
      r.forceContextLoss();
    },
  };
}

/** true when overlays will share one context (for diagnostics) */
export function overlaysShareContext(): boolean {
  return canShare();
}
