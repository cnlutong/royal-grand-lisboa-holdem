/**
 * Module-level controller for the on-table dealer. A mounted <DealerStage/>
 * registers itself here; calls are no-ops when nothing is mounted.
 */
export type DealerAction = 'shuffle' | 'deal' | 'reveal' | 'gasp' | 'announce' | 'celebrate' | 'wink';

interface DealerTarget {
  act(a: DealerAction): void;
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
  handPoint(): { x: number; y: number } | null {
    return target?.handPoint() ?? null;
  },
};
