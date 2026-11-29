const CHIP_COLORS = ['#ff3b4e', '#29e6ff', '#19c39a', '#8a3cff', '#f6c544', '#ff2fd0'];

/** Tiny CSS chip stack whose height scales with the amount (log). */
export function ChipStack({ amount, unit, size = 18 }: { amount: number; unit: number; size?: number }) {
  const count = Math.max(1, Math.min(6, Math.round(Math.log2(Math.max(1, amount / Math.max(1, unit))) + 1)));
  return (
    <div className="relative shrink-0" style={{ width: size, height: size * 0.5 + count * size * 0.16 }}>
      {Array.from({ length: count }).map((_, i) => {
        const c = CHIP_COLORS[(i + Math.floor(amount / Math.max(1, unit))) % CHIP_COLORS.length];
        return (
          <div
            key={i}
            className="absolute left-0 rounded-[50%]"
            style={{
              width: size,
              height: size * 0.5,
              bottom: i * size * 0.16,
              background: `repeating-conic-gradient(${c} 0 30deg, #fff 30deg 45deg)`,
              boxShadow: `inset 0 0 0 ${size * 0.12}px ${c}, 0 ${size * 0.08}px 0 #000, 0 0 0 1px #000`,
            }}
          />
        );
      })}
    </div>
  );
}
