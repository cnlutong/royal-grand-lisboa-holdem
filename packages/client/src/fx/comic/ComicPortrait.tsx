import { useEffect, useRef } from 'react';
import { ComicFigure, type PoseName, mixPose, poseFor } from './figure.js';

interface ComicPortraitProps {
  id: number;
  height: number;
  className?: string;
}

const CYCLE: PoseName[] = ['idle', 'win', 'allin', 'win2'];
const HOLD = 2.6;
const BLEND = 0.32;

const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const easeOutBack = (x: number) => 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);

/**
 * Fighter showcase: the 2D comic figure cycling through its signature poses.
 * Only animates while a pose is changing (≈0.3s every 2.6s); between those
 * the only motion is a CSS breathing loop, so it costs next to nothing.
 */
export function ComicPortrait({ id, height, className = '' }: ComicPortraitProps) {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const width = Math.round(height * 0.72);

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;
    const fig = new ComicFigure(id);
    fig.el.setAttribute('width', '100%');
    fig.el.setAttribute('height', '100%');
    fig.el.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;overflow:visible';
    const wrap = document.createElement('div');
    wrap.className = 'comic-breathe';
    wrap.style.cssText = 'position:absolute;inset:0;transform-origin:50% 100%';
    wrap.appendChild(fig.el);
    host.appendChild(wrap);
    const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;

    // entrance: slam in from the side
    wrap.animate(
      [
        { transform: 'translateX(-30%) scale(1.15)', opacity: 0, filter: 'brightness(3)' },
        { transform: 'translateX(0) scale(1)', opacity: 1, filter: 'brightness(1)' },
      ],
      { duration: reduced ? 1 : 260, easing: 'cubic-bezier(.2,1.3,.4,1)' },
    );

    let slot = 0;
    fig.setPose(poseFor(id, CYCLE[0]));
    let raf = 0;
    let timer = 0;
    let blinkTimer = 0;
    const blink = () => {
      fig.setBlink(true);
      window.setTimeout(() => fig.setBlink(false), 120);
      blinkTimer = window.setTimeout(blink, 2200 + Math.random() * 2800);
    };
    blinkTimer = window.setTimeout(blink, 1800);

    const step = () => {
      const from = poseFor(id, CYCLE[slot]);
      slot = (slot + 1) % CYCLE.length;
      const to = poseFor(id, CYCLE[slot]);
      const t0 = performance.now();
      const tick = (now: number) => {
        const k = clamp01((now - t0) / 1000 / BLEND);
        fig.setPose(mixPose(from, to, reduced ? 1 : easeOutBack(k)));
        if (k < 1) raf = requestAnimationFrame(tick);
      };
      raf = requestAnimationFrame(tick);
      timer = window.setTimeout(step, HOLD * 1000);
    };
    timer = window.setTimeout(step, HOLD * 1000);

    return () => {
      cancelAnimationFrame(raf);
      window.clearTimeout(timer);
      window.clearTimeout(blinkTimer);
      fig.dispose();
      wrap.remove();
    };
  }, [id]);

  return <div ref={hostRef} className={`relative ${className}`} style={{ width, height }} />;
}
