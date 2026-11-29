/**
 * Registry of DOM anchors (seats, bet spots, pot, board slots) so the effects
 * director can aim 3D/2D effects at live screen positions.
 */
const nodes = new Map<string, HTMLElement>();
const refCache = new Map<string, (el: HTMLElement | null) => void>();

export function anchorRef(key: string): (el: HTMLElement | null) => void {
  let fn = refCache.get(key);
  if (!fn) {
    fn = (el) => {
      if (el) nodes.set(key, el);
      else if (nodes.get(key)) nodes.delete(key);
    };
    refCache.set(key, fn);
  }
  return fn;
}

export interface Pt {
  x: number;
  y: number;
}

export function anchorPoint(key: string): Pt | null {
  const el = nodes.get(key);
  if (!el || !el.isConnected) return null;
  const r = el.getBoundingClientRect();
  if (r.width === 0 && r.height === 0) return null;
  return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
}

export function anchorRect(key: string): DOMRect | null {
  const el = nodes.get(key);
  if (!el || !el.isConnected) return null;
  return el.getBoundingClientRect();
}

export const A = {
  seat: (i: number) => `seat-${i}`,
  bet: (i: number) => `bet-${i}`,
  cards: (i: number) => `cards-${i}`,
  board: (i: number) => `board-${i}`,
  pot: 'pot',
  deck: 'deck',
  stage: 'stage',
} as const;
