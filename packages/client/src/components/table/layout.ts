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
  /** Dealer stage box (stage px): bottom edge tucks behind the top rail */
  dealer: { x: number; y: number; w: number; h: number };
}

const clamp = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));

export function modeFor(w: number, h: number): LayoutMode {
  if (h > w * 0.96) return 'portrait';
  if (h < 520) return 'compact';
  return 'landscape';
}

/**
 * Hero sits at 90° (bottom). The dealer stands at 270° (top centre), so the
 * remaining seats are spread over the two side arcs, leaving gaps at both ends.
 */
function seatAngles(n: number, gapDeg: number, dealerGap: number): number[] {
  const out = [90];
  const others = n - 1;
  if (others <= 0) return out;
  if (others === 1) return [90, 270 - dealerGap - 12];
  if (others === 2) return [90, 270 - dealerGap - 8, 270 + dealerGap + 8];
  const arc = 180 - gapDeg - dealerGap; // usable degrees on each side
  const span = arc * 2;
  const step = Math.min(span / (others - 1), (360 / n) * 1.3);
  const used = step * (others - 1);
  // Walk clockwise from the hero's left; skip over the dealer gap.
  const start = 90 + gapDeg + (span - used) / 2;
  for (let i = 0; i < others; i++) {
    let t = start + i * step;
    if (t > 270 - dealerGap) t += dealerGap * 2;
    out.push(t);
  }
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
    rx = w * 0.37;
    ry = Math.min(h * 0.34, rx * 1.9);
    cy = h * 0.56;
    avatar = clamp(w * 0.135, 40, 66);
    oppCardW = clamp(w * 0.066, 22, 38);
    boardCardW = clamp(Math.min(w * 0.13, rx * 0.36), 40, 76);
    heroCardW = clamp(w * 0.19, 60, 96);
  } else {
    // Flatter, lower table leaves the upper band for the dealer
    ry = h * (mode === 'compact' ? 0.3 : 0.31);
    rx = Math.min(w * 0.41, ry * (mode === 'compact' ? 3.6 : 3.0));
    cy = h * (mode === 'compact' ? 0.58 : 0.585);
    avatar = clamp(u * 1.05, 38, 78);
    oppCardW = clamp(u * 0.56, 22, 46);
    boardCardW = clamp(Math.min(u * 1.15, rx * 0.17), 40, 96);
    heroCardW = clamp(u * 1.32, 50, 112);
  }

  const gap = mode === 'portrait' ? 46 : 36;
  const angles = seatAngles(totalSeats, gap, mode === 'portrait' ? 26 : 16);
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

  const railTop = cy - ry;
  // Dealer box: from above the stage top (HUD overlaps her hair) down past the rail
  const below = ry * 0.3;
  // She may rise into the HUD strip (its centre is empty); landscape gets extra headroom
  const dh = Math.max(130, railTop + below + (mode === 'portrait' ? 60 : 110));
  const dealer = { x: cx, y: railTop + below - dh, w: Math.min(w * 0.8, dh * 1.05), h: dh };

  return { mode, w, h, cx, cy, rx, ry, avatar, oppCardW, boardCardW, heroCardW, seats, dealer };
}
