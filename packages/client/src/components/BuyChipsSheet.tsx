import { Minus, Plus } from 'lucide-react';
import { useEffect, useState } from 'react';
import { fmt } from '../utils/format.js';
import { Sheet } from './ui/Sheet.js';

interface BuyChipsSheetProps {
  open: boolean;
  title: string;
  initialChips: number;
  bigBlind: number;
  currentChips?: number;
  pendingRebuy?: number;
  confirmLabel: string;
  onClose: () => void;
  onConfirm: (amount: number) => void;
}

export function BuyChipsSheet({
  open,
  title,
  initialChips,
  bigBlind,
  currentChips,
  pendingRebuy = 0,
  confirmLabel,
  onClose,
  onConfirm,
}: BuyChipsSheetProps) {
  const presets = [Math.max(bigBlind * 20, Math.round(initialChips / 2)), initialChips, initialChips * 2, initialChips * 5];
  const [amount, setAmount] = useState(initialChips);
  useEffect(() => {
    if (open) setAmount(initialChips);
  }, [open, initialChips]);

  const stepAmt = Math.max(bigBlind * 10, Math.round(initialChips / 10));

  return (
    <Sheet open={open} onClose={onClose} title={title}>
      {currentChips !== undefined && (
        <div className="mb-4 grid grid-cols-2 gap-2">
          <Stat label="桌上" value={fmt(currentChips)} />
          <Stat label="待到账" value={`+${fmt(pendingRebuy)}`} accent />
        </div>
      )}
      <div className="mb-4 flex items-center gap-3">
        <button type="button" className="btn btn-ghost btn-icon" aria-label="减少" onClick={() => setAmount((v) => Math.max(bigBlind, v - stepAmt))}>
          <Minus className="h-5 w-5" />
        </button>
        <input
          type="number"
          inputMode="numeric"
          min={bigBlind}
          step={bigBlind}
          value={amount}
          onChange={(e) => setAmount(Math.max(0, Number(e.target.value)))}
          className="num h-16 w-full rounded-xl border-2 border-ink bg-black/50 text-center text-4xl text-gold outline-none focus:border-gold"
        />
        <button type="button" className="btn btn-ghost btn-icon" aria-label="增加" onClick={() => setAmount((v) => v + stepAmt)}>
          <Plus className="h-5 w-5" />
        </button>
      </div>
      <div className="seg mb-5">
        {presets.map((v, i) => (
          <button key={`${v}-${i}`} type="button" aria-pressed={amount === v} onClick={() => setAmount(v)}>
            {fmt(v)}
          </button>
        ))}
      </div>
      <button
        type="button"
        disabled={amount < bigBlind}
        onClick={() => {
          onConfirm(amount);
          onClose();
        }}
        className="btn btn-gold btn-skew h-14 w-full text-xl"
      >
        <span>
          {confirmLabel} <span className="num">{fmt(amount)}</span>
        </span>
      </button>
    </Sheet>
  );
}

function Stat({ label, value, accent = false }: { label: string; value: string; accent?: boolean }) {
  return (
    <div className="rounded-xl border-2 border-ink bg-black/40 px-3 py-2">
      <div className="font-cn text-[13px] text-mute">{label}</div>
      <div className={`num text-2xl ${accent ? 'text-jade' : 'text-bone'}`}>{value}</div>
    </div>
  );
}
