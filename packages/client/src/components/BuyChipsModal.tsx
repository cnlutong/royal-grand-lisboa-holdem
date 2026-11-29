import { Coins, PlusCircle, X } from 'lucide-react';
import { useState } from 'react';

interface BuyChipsModalProps {
  open: boolean;
  title?: string;
  subtitle?: string;
  initialChips: number;
  bigBlind: number;
  currentChips: number;
  pendingRebuy: number;
  onClose: () => void;
  onConfirm: (amount: number) => void;
}

export function BuyChipsModal({
  open,
  title = '购买筹码 / 补充记分牌',
  subtitle,
  initialChips,
  bigBlind,
  currentChips,
  pendingRebuy,
  onClose,
  onConfirm,
}: BuyChipsModalProps) {
  const presets = [
    Math.max(bigBlind * 20, Math.round(initialChips * 0.5)),
    initialChips,
    initialChips * 2,
    initialChips * 5,
  ];
  const [amount, setAmount] = useState<number>(initialChips);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
      onClick={onClose}
    >
      <div
        className="glass-panel w-full max-w-md rounded-2xl border border-amber-400/25 p-5 shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="mb-4 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-amber-500/15 text-amber-300 ring-1 ring-amber-400/30">
              <Coins className="h-5 w-5" />
            </div>
            <div>
              <h3 className="text-base font-bold text-amber-100">{title}</h3>
              {subtitle && <p className="text-xs text-slate-400">{subtitle}</p>}
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="flex h-9 w-9 items-center justify-center rounded-full bg-white/5 text-slate-400 hover:bg-white/10 hover:text-white"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mb-4 grid grid-cols-2 gap-2 rounded-xl bg-black/35 p-3 text-xs">
          <div>
            <div className="text-slate-400">当前桌面筹码</div>
            <div className="tabular-nums mt-0.5 text-base font-bold text-white">
              {currentChips.toLocaleString()}
            </div>
          </div>
          <div>
            <div className="text-slate-400">待下局到账</div>
            <div className="tabular-nums mt-0.5 text-base font-bold text-amber-300">
              +{pendingRebuy.toLocaleString()}
            </div>
          </div>
        </div>

        <div className="mb-3 grid grid-cols-4 gap-2">
          {presets.map((val, idx) => (
            <button
              key={`${val}-${idx}`}
              type="button"
              onClick={() => setAmount(val)}
              className={`tabular-nums min-h-[42px] rounded-xl border text-xs font-semibold transition ${
                amount === val
                  ? 'border-amber-400 bg-amber-500/20 text-amber-200'
                  : 'border-white/10 bg-white/5 text-slate-300 hover:bg-white/10'
              }`}
            >
              +{val.toLocaleString()}
            </button>
          ))}
        </div>

        <label className="mb-4 block">
          <span className="mb-1.5 block text-xs text-slate-400">自定义购买数量（最低 {bigBlind}）</span>
          <input
            type="number"
            min={bigBlind}
            step={bigBlind}
            value={amount}
            onChange={(e) => setAmount(Math.max(0, Number(e.target.value)))}
            className="tabular-nums w-full rounded-xl border border-white/15 bg-black/45 px-3.5 py-2.5 text-base font-bold text-amber-200 outline-none focus:border-amber-400"
          />
        </label>

        <div className="flex gap-2.5">
          <button
            type="button"
            onClick={onClose}
            className="min-h-[44px] flex-1 rounded-xl border border-white/10 bg-white/5 text-sm font-medium text-slate-300 hover:bg-white/10"
          >
            取消
          </button>
          <button
            type="button"
            disabled={amount < bigBlind}
            onClick={() => {
              onConfirm(amount);
              onClose();
            }}
            className="gold-btn flex min-h-[44px] flex-1 items-center justify-center gap-1.5 rounded-xl text-sm font-bold disabled:opacity-40"
          >
            <PlusCircle className="h-4 w-4" />
            确认购买 {amount.toLocaleString()}
          </button>
        </div>
      </div>
    </div>
  );
}
