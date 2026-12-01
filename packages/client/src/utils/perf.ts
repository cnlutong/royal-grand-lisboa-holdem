/**
 * Render-quality tier shared by every animated layer (WebGL effects, cut-ins,
 * the dealer, CSS ambience).
 *
 * - `auto` (default) starts from a device guess and demotes itself to `low`
 *   when frames keep running long; the demotion is remembered across visits.
 * - Every render loop is capped at 60fps so 120Hz phones don't do double the
 *   GPU work (the main cause of phones heating up).
 */

import { useSyncExternalStore } from 'react';

export type FxPref = 'auto' | 'high' | 'low';
export type FxTier = 'high' | 'low';

const DEMOTE_KEY = 'royal_fx_demoted_v1';

function guessTier(): FxTier {
  if (typeof navigator === 'undefined') return 'high';
  try {
    if (localStorage.getItem(DEMOTE_KEY) === '1') return 'low';
  } catch {
    // storage unavailable
  }
  const nav = navigator as Navigator & { deviceMemory?: number; connection?: { saveData?: boolean } };
  const mem = nav.deviceMemory;
  const cores = nav.hardwareConcurrency || 4;
  if (nav.connection?.saveData) return 'low';
  if (mem !== undefined && mem <= 2) return 'low';
  if (mem !== undefined && mem <= 4 && cores <= 4) return 'low';
  if (cores <= 2) return 'low';
  return 'high';
}

let pref: FxPref = 'auto';
let autoTier: FxTier = guessTier();
const listeners = new Set<(t: FxTier) => void>();

export function getFxTier(): FxTier {
  return pref === 'auto' ? autoTier : pref;
}

function emit(): void {
  const t = getFxTier();
  if (typeof document !== 'undefined') document.documentElement.dataset.fx = t;
  for (const l of listeners) l(t);
}

export function setFxPref(p: FxPref): void {
  const before = getFxTier();
  pref = p;
  resetGovernor();
  if (getFxTier() !== before) emit();
}

export function onFxTier(cb: (t: FxTier) => void): () => void {
  listeners.add(cb);
  return () => listeners.delete(cb);
}

export function useFxTier(): FxTier {
  return useSyncExternalStore(onFxTier, getFxTier);
}

/* ───────────── frame governor (auto mode only) ───────────── */

let ema = 16.7;
let samples = 0;
let slowSince = 0;

function resetGovernor(): void {
  ema = 16.7;
  samples = 0;
  slowSince = 0;
}

/**
 * Feed raw requestAnimationFrame intervals (ms) from an active render loop.
 * If the loop stays below ~36fps for 2.5s straight, auto mode drops to low.
 */
export function reportFrame(intervalMs: number, now: number): void {
  if (pref !== 'auto' || autoTier === 'low') return;
  if (intervalMs <= 0 || intervalMs > 250 || document.hidden) return;
  ema += (intervalMs - ema) * 0.08;
  if (++samples < 45) return;
  if (ema > 28) {
    if (!slowSince) slowSince = now;
    else if (now - slowSince > 2500) {
      autoTier = 'low';
      try {
        localStorage.setItem(DEMOTE_KEY, '1');
      } catch {
        // ignore
      }
      emit();
    }
  } else slowSince = 0;
}

/** Forget a previous automatic demotion (used when the player picks "auto" again). */
export function clearDemotion(): void {
  try {
    localStorage.removeItem(DEMOTE_KEY);
  } catch {
    // ignore
  }
  const before = getFxTier();
  autoTier = guessTier();
  resetGovernor();
  if (getFxTier() !== before) emit();
}

/* ───────────── shared render-loop helpers ───────────── */

/** Device pixel ratio cap for a canvas, by tier. */
export function capDpr(high: number, low = 1): number {
  const dpr = typeof window === 'undefined' ? 1 : window.devicePixelRatio || 1;
  return Math.min(dpr, getFxTier() === 'low' ? low : high);
}

/**
 * Frame limiter for rAF loops: `gate(now)` is true when enough time has
 * passed for the next frame at `fps` (10% slack for vsync jitter, so a 60fps
 * gate on a 60Hz screen never halves to 30, while on 120Hz it skips every
 * other frame). `fps` can be changed on the fly.
 */
export function frameGate(fps: number): { (now: number): boolean; fps: number } {
  let last = -1e9;
  const gate = ((now: number) => {
    const step = 1000 / gate.fps;
    if (now - last < step * 0.9) return false;
    last = now;
    return true;
  }) as { (now: number): boolean; fps: number };
  gate.fps = fps;
  return gate;
}

if (typeof document !== 'undefined') document.documentElement.dataset.fx = getFxTier();
