export type LayoutMode = 'portrait' | 'landscape' | 'compact';

export interface SeatGeo {
  /** Seat center (px, stage space) */
  x: number;
  y: number;
  /** Bet chip spot */
  bx: number;
  by: number;
  /** Angle in degrees (screen space, 90 = bottom) */
  a: number;
}

export interface TableGeo {
  mode: LayoutMode;
  w: number;
  h: number;
  cx: number;
  cy: number;
  rx: number;
  ry: number;
  avatar: number;
  oppCardW: number;
  boardCardW: number;
  heroCardW: number;
  seats: SeatGeo[]; // by visual index (0 = hero / bottom)
}

const clamp = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));

export function modeFor(w: number, h: number): LayoutMode {
  if (h > w * 0.96) return 'portrait';
  if (h < 520) return 'compact';
  return 'landscape';
}

function seatAngles(n: number, gapDeg: number): number[] {
  const out = [90];
  const others = n - 1;
  if (others <= 0) return out;
  if (others === 1) return [90, 270];
  const maxStep = (360 - 2 * gapDeg) / (others - 1);
  const step = Math.min(maxStep, (360 / n) * 1.25);
  const span = step * (others - 1);
  const start = 270 - span / 2;
  for (let i = 0; i < others; i++) out.push(start + i * step);
  return out;
}

export function computeGeo(w: number, h: number, mode: LayoutMode, totalSeats: number): TableGeo {
  const u = Math.min(w / 16, h / 9);
  let cx = w / 2;
  let cy: number;
  let rx: number;
  let ry: number;
  let avatar: number;
  let oppCardW: number;
  let boardCardW: number;
  let heroCardW: number;

  if (mode === 'portrait') {
    rx = w * 0.36;
    ry = Math.min(h * 0.37, rx * 1.9);
    cy = h * 0.45;
    avatar = clamp(w * 0.12, 36, 60);
    oppCardW = clamp(w * 0.06, 20, 34);
    boardCardW = clamp(w * 0.125, 38, 66);
    heroCardW = clamp(w * 0.17, 54, 86);
  } else {
    ry = h * (mode === 'compact' ? 0.34 : 0.35);
    rx = Math.min(w * 0.39, ry * (mode === 'compact' ? 3.3 : 2.6));
    cy = h * (mode === 'compact' ? 0.44 : 0.45);
    avatar = clamp(u * 0.95, 34, 64);
    oppCardW = clamp(u * 0.52, 20, 40);
    boardCardW = clamp(Math.min(u * 1.05, rx * 0.16), 36, 80);
    heroCardW = clamp(u * 1.2, 44, 96);
  }

  const gap = mode === 'portrait' ? 50 : 40;
  const angles = seatAngles(totalSeats, gap);
  const seats: SeatGeo[] = angles.map((a, i) => {
    const rad = (a * Math.PI) / 180;
    const c = Math.cos(rad);
    const s = Math.sin(rad);
    if (i === 0) {
      const y = cy + ry * (mode === 'portrait' ? 0.97 : mode === 'compact' ? 1.06 : 0.98);
      return { x: cx, y, bx: cx, by: cy + ry * 0.52, a };
    }
    const k = mode === 'portrait' ? 1.08 : 1.06;
    return {
      x: cx + rx * k * c,
      y: cy + ry * k * s,
      bx: cx + rx * 0.66 * c,
      by: cy + ry * 0.6 * s,
      a,
    };
  });

  return { mode, w, h, cx, cy, rx, ry, avatar, oppCardW, boardCardW, heroCardW, seats };
}
