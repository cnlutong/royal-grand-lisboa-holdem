/**
 * Module-level controller for the on-table dealer. A mounted <DealerStage/>
 * registers itself here; calls are no-ops when nothing is mounted.
 */
export type DealerAction =
  | 'shuffle'
  | 'deal'
  | 'reveal'
  | 'gasp'
  | 'announce'
  | 'celebrate'
  | 'wink'
  | 'kiss'
  | 'beckon'
  | 'nod'
  | 'excited'
  | 'pity'
  | 'hurry';

interface DealerTarget {
  act(a: DealerAction): void;
  lookAt(normX: number, normY?: number): void;
  handPoint(): { x: number; y: number } | null;
}

let target: DealerTarget | null = null;

export function registerDealer(t: DealerTarget): () => void {
  target = t;
  return () => {
    if (target === t) target = null;
  };
}

export const dealer = {
  act(a: DealerAction): void {
    target?.act(a);
  },
  lookAt(normX: number, normY = 0): void {
    target?.lookAt(normX, normY);
  },
  handPoint(): { x: number; y: number } | null {
    return target?.handPoint() ?? null;
  },
};
