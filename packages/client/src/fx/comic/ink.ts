/**
 * American-comic inking helpers: tapered brush strokes (thick-thin line
 * weight), feathering hatches along shadow edges, and small SVG string
 * builders. Everything returns SVG markup strings so a figure can be built
 * once with innerHTML and only its moving parts touched afterwards.
 */

export const INK = '#0b0710';

export type P = [number, number];

export const f1 = (n: number): string => (Math.round(n * 10) / 10).toString();

/** Deterministic PRNG so the same character is always inked the same way. */
export function rng(seed: number): () => number {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13;
    s ^= s >>> 17;
    s ^= s << 5;
    return ((s >>> 0) % 10000) / 10000;
  };
}

/**
 * Brush stroke along the quadratic bezier a→c (control b): pointed at both
 * ends, `w` wide in the middle. `blunt` keeps a minimum width at the start /
 * end (0..1 of w) for strokes that grow out of a shape.
 */
export function taperD(a: P, b: P, c: P, w: number, blunt: [number, number] = [0, 0]): string {
  const N = 12;
  const L: string[] = [];
  const R: string[] = [];
  for (let i = 0; i <= N; i++) {
    const t = i / N;
    const mt = 1 - t;
    const x = mt * mt * a[0] + 2 * mt * t * b[0] + t * t * c[0];
    const y = mt * mt * a[1] + 2 * mt * t * b[1] + t * t * c[1];
    const dx = 2 * mt * (b[0] - a[0]) + 2 * t * (c[0] - b[0]);
    const dy = 2 * mt * (b[1] - a[1]) + 2 * t * (c[1] - b[1]);
    const l = Math.hypot(dx, dy) || 1;
    const nx = -dy / l;
    const ny = dx / l;
    const prof = Math.max(Math.sin(Math.PI * t), t < 0.5 ? blunt[0] : blunt[1]);
    const ww = w * 0.5 * prof;
    L.push(`${f1(x + nx * ww)},${f1(y + ny * ww)}`);
    R.unshift(`${f1(x - nx * ww)},${f1(y - ny * ww)}`);
  }
  return `M${L.join('L')}L${R.join('L')}Z`;
}

export function taper(a: P, b: P, c: P, w: number, fill: string = INK, extra = ''): string {
  return `<path d="${taperD(a, b, c, w)}" fill="${fill}"${extra ? ' ' + extra : ''}/>`;
}

/** Mirror a stroke across the figure's centre line (x = 200). */
export const mx = (p: P): P => [400 - p[0], p[1]];

export function taperM(a: P, b: P, c: P, w: number, fill: string = INK, extra = ''): string {
  return taper(a, b, c, w, fill, extra) + taper(mx(a), mx(b), mx(c), w, fill, extra);
}

/**
 * Feathering: short tapered hatch lines from points along a→b, each heading
 * `angle` degrees for ~len px. The classic American-comic way of easing a
 * hard black shadow into the lit area.
 */
export function feather(a: P, b: P, n: number, len: number, angle: number, w = 2.4, fill: string = INK, seed = 1): string {
  const r = rng(seed);
  const ca = Math.cos((angle * Math.PI) / 180);
  const sa = Math.sin((angle * Math.PI) / 180);
  let d = '';
  for (let i = 0; i < n; i++) {
    const k = n === 1 ? 0.5 : i / (n - 1);
    const x = a[0] + (b[0] - a[0]) * k;
    const y = a[1] + (b[1] - a[1]) * k;
    const l = len * (0.6 + r() * 0.7);
    const bend = (r() - 0.5) * l * 0.3;
    const ex = x + ca * l;
    const ey = y + sa * l;
    d += taperD([x, y], [(x + ex) / 2 - sa * bend, (y + ey) / 2 + ca * bend], [ex, ey], w * (0.7 + r() * 0.6), [0.8, 0]);
  }
  return `<path d="${d}" fill="${fill}"/>`;
}

/** Filled path with the standard ink outline. */
export function shape(d: string, fill: string, stroke = 5, extra = ''): string {
  const s = stroke > 0 ? ` stroke="${INK}" stroke-width="${stroke}" stroke-linejoin="round"` : '';
  return `<path d="${d}" fill="${fill}"${s}${extra ? ' ' + extra : ''}/>`;
}

export function shapeM(d: string, fill: string, stroke = 5, extra = ''): string {
  return shape(d, fill, stroke, extra) + shape(mirrorD(d), fill, stroke, extra);
}

/** Mirror an absolute-coordinate path (M/L/C/Q/Z with x,y pairs) across x = 200. */
export function mirrorD(d: string): string {
  return d.replace(/(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)/g, (_m, x: string, y: string) => `${f1(400 - Number(x))},${y}`);
}

export function circle(cx: number, cy: number, r: number, fill: string, stroke = 0, extra = ''): string {
  const s = stroke > 0 ? ` stroke="${INK}" stroke-width="${stroke}"` : '';
  return `<circle cx="${f1(cx)}" cy="${f1(cy)}" r="${f1(r)}" fill="${fill}"${s}${extra ? ' ' + extra : ''}/>`;
}

/** Small butterfly motif centred at (x, y). */
export function butterfly(x: number, y: number, s: number, fill: string, rot = 0, stroke = 1.5): string {
  const w = `M0,0 C-6,-14 -22,-18 -24,-8 C-25,0 -14,4 0,0Z M0,0 C-4,8 -16,16 -18,10 C-19,4 -10,1 0,0Z`;
  return (
    `<g transform="translate(${f1(x)},${f1(y)}) rotate(${rot}) scale(${s})">` +
    shape(w, fill, stroke) +
    `<g transform="scale(-1,1)">${shape(w, fill, stroke)}</g>` +
    `<path d="M0,-6 L0,8" stroke="${INK}" stroke-width="3" stroke-linecap="round"/>` +
    `</g>`
  );
}

/** Jagged comic "explosion" burst outline, centred at (cx, cy). */
export function burstD(cx: number, cy: number, r0: number, r1: number, spikes: number, seed = 3): string {
  const r = rng(seed);
  let d = '';
  for (let i = 0; i < spikes * 2; i++) {
    const a = (i / (spikes * 2)) * Math.PI * 2;
    const rad = i % 2 ? r0 * (0.85 + r() * 0.3) : r1 * (0.8 + r() * 0.4);
    d += `${i ? 'L' : 'M'}${f1(cx + Math.cos(a) * rad)},${f1(cy + Math.sin(a) * rad)}`;
  }
  return d + 'Z';
}

/** Halftone (Ben-Day) dot pattern + diagonal mesh, scoped by `uid`. */
export function patterns(uid: string, dot = '#0b0710'): string {
  return (
    `<pattern id="${uid}-dots" width="7" height="7" patternUnits="userSpaceOnUse" patternTransform="rotate(30)">` +
    `<circle cx="3.5" cy="3.5" r="1.7" fill="${dot}"/></pattern>` +
    `<pattern id="${uid}-dotsL" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(30)">` +
    `<circle cx="5" cy="5" r="2.6" fill="${dot}"/></pattern>` +
    `<pattern id="${uid}-mesh" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">` +
    `<path d="M0,0 L0,8 M0,0 L8,0" stroke="${dot}" stroke-width="1.2"/></pattern>` +
    // pen hatching for the half-tones between light and black shadow
    `<pattern id="${uid}-hatch" width="4" height="4" patternUnits="userSpaceOnUse" patternTransform="rotate(-38)">` +
    `<path d="M0,2 L4,2" stroke="${dot}" stroke-width="1.05"/></pattern>` +
    `<pattern id="${uid}-xhatch" width="4" height="4" patternUnits="userSpaceOnUse" patternTransform="rotate(-38)">` +
    `<path d="M0,2 L4,2 M2,0 L2,4" stroke="${dot}" stroke-width=".9"/></pattern>` +
    `<pattern id="${uid}-hatchF" width="4" height="4" patternUnits="userSpaceOnUse" patternTransform="rotate(-38)">` +
    `<path d="M0,2 L4,2" stroke="${dot}" stroke-width=".8"/></pattern>`
  );
}
