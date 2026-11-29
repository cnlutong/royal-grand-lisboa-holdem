export function fmt(n: number): string {
  return n.toLocaleString('en-US');
}

/** Compact chip notation: 1.2K, 34K, 1.5M */
export function fmtShort(n: number): string {
  const abs = Math.abs(n);
  if (abs >= 1_000_000) return `${trim(n / 1_000_000)}M`;
  if (abs >= 10_000) return `${trim(n / 1000)}K`;
  return fmt(n);
}

function trim(v: number): string {
  return (Math.round(v * 10) / 10).toString();
}
