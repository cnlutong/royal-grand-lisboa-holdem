import { useEffect, useRef } from 'react';
import { type DealerAction, registerDealer } from './dealer.js';
import { ComicFigure, type Pose, mixPose, poseFor } from './figure.js';

interface DealerStageProps {
  width: number;
  height: number;
  /** box-local y of the table rail's top edge (her waist hides behind it) */
  railY?: number;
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

/**
 * The house dealer (莉莎 on duty) standing behind the top rail, drawn as a 2D
 * comic figure. The idle sway is a CSS animation; a requestAnimationFrame
 * loop only runs for the second or so of each dealer action. Driven via
 * `dealer.act()`.
 */
export function DealerStage({ width, height, railY, className = '' }: DealerStageProps) {
  const hostRef = useRef<HTMLDivElement | null>(null);
  const figRef = useRef<{ fig: ComicFigure; wrap: HTMLDivElement } | null>(null);

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;
    const fig = new ComicFigure(99);
    fig.el.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;overflow:visible';
    const wrap = document.createElement('div');
    wrap.className = 'comic-sway';
    wrap.style.cssText = 'position:absolute;transform-origin:50% 100%';
    wrap.appendChild(fig.el);
    host.appendChild(wrap);
    figRef.current = { fig, wrap };
    const idle = poseFor(99, 'idle');
    fig.setPose(idle);

    let raf = 0;
    let action: { a: DealerAction; t0: number } | null = null;
    const tick = (now: number) => {
      if (!action) return;
      const local = (now - action.t0) / 1000;
      const d = DURATION[action.a];
      if (local > d) {
        action = null;
        fig.setPose(idle);
        return;
      }
      raf = requestAnimationFrame(tick);
      const k = smooth(clamp01(local / 0.2)) * (1 - smooth(clamp01((local - (d - 0.3)) / 0.3)));
      const target: Pose = poseFor(99, action.a);
      const p = mixPose(idle, target, k);
      // rhythm on top of the held pose
      switch (action.a) {
        case 'shuffle': {
          const s = Math.sin(local * 26) * 8 * k;
          p.a = [p.a[0], p.a[1] + s];
          p.b = [p.b[0], p.b[1] - s];
          break;
        }
        case 'deal': {
          const flick = Math.max(0, Math.sin(local * 18)) * k;
          p.b = [p.b[0] - flick * 18, p.b[1] - flick * 22];
          p.handB = flick > 0.4 ? 'open' : 'prop';
          break;
        }
        case 'celebrate': {
          const clap = Math.abs(Math.sin(local * 14)) * k;
          p.a = [p.a[0] + clap * 14, p.a[1]];
          p.b = [p.b[0] + clap * 14, p.b[1]];
          break;
        }
        case 'reveal':
          p.b = [p.b[0] + (smooth(clamp01(local / 0.6)) - 0.5) * 30 * k, p.b[1]];
          break;
        default:
          break;
      }
      fig.setPose(p);
    };

    let blinkTimer = 0;
    const blink = () => {
      if (!action) {
        fig.setBlink(true);
        window.setTimeout(() => fig.setBlink(false), 120);
      }
      blinkTimer = window.setTimeout(blink, 2500 + Math.random() * 3500);
    };
    blinkTimer = window.setTimeout(blink, 2000);

    const unregister = registerDealer({
      act(a) {
        cancelAnimationFrame(raf);
        action = { a, t0: performance.now() };
        raf = requestAnimationFrame(tick);
      },
      handPoint() {
        const r = fig.el.getBoundingClientRect();
        if (r.width === 0) return null;
        return fig.toClient(fig.handPoint('b', 40));
      },
    });

    return () => {
      cancelAnimationFrame(raf);
      window.clearTimeout(blinkTimer);
      unregister();
      fig.dispose();
      wrap.remove();
      figRef.current = null;
    };
  }, []);

  useEffect(() => {
    const r = figRef.current;
    const host = hostRef.current;
    if (!r || !host) return;
    // The box may start above the viewport: put her crown just inside the
    // visible part and her waist at the rail, never wider than the box allows.
    const visTop = Math.max(0, -host.getBoundingClientRect().top) + 4;
    const rail = railY ?? height * 0.75;
    const CROWN = 44;
    const WAIST = 410;
    const s = Math.max(0.05, Math.min((rail - visTop) / (WAIST - CROWN), width / 520));
    const w = 400 * s;
    const h = 600 * s;
    Object.assign(r.wrap.style, {
      width: `${w}px`,
      height: `${h}px`,
      left: `${(width - w) / 2}px`,
      top: `${rail - WAIST * s}px`,
    });
  }, [width, height, railY]);

  return <div ref={hostRef} className={className} style={{ width, height, pointerEvents: 'none', overflow: 'hidden' }} />;
}
