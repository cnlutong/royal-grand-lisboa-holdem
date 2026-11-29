import { type Card, rankToLabel, suitToSymbol } from '@poker/shared';
import { motion } from 'framer-motion';

interface PlayingCardProps {
  card?: Card | null;
  faceDown?: boolean;
  size?: 'xs' | 'sm' | 'md' | 'lg' | 'xl';
  fourColor?: boolean;
  highlight?: boolean;
  dimmed?: boolean;
  delay?: number;
  className?: string;
}

const SIZE_CLASSES: Record<NonNullable<PlayingCardProps['size']>, string> = {
  xs: 'w-7 h-10 text-[10px] rounded-[5px]',
  sm: 'w-8 h-[46px] text-[11px] rounded-md sm:w-9 sm:h-[52px] sm:text-xs',
  md: 'w-11 h-[62px] text-xs rounded-lg sm:w-12 sm:h-[68px] sm:text-sm',
  lg: 'w-[54px] h-[76px] text-sm rounded-[10px] sm:w-[58px] sm:h-[82px] sm:text-base',
  xl: 'w-[68px] h-[96px] text-lg rounded-xl',
};

function getSuitColorClass(suit: Card['suit'], fourColor: boolean): string {
  if (fourColor) {
    switch (suit) {
      case 'spades':
        return 'text-slate-900';
      case 'hearts':
        return 'text-rose-600';
      case 'diamonds':
        return 'text-blue-600';
      case 'clubs':
        return 'text-emerald-700';
    }
  }
  return suit === 'hearts' || suit === 'diamonds' ? 'text-rose-600' : 'text-slate-900';
}

export function PlayingCard({
  card,
  faceDown = false,
  size = 'md',
  fourColor = false,
  highlight = false,
  dimmed = false,
  delay = 0,
  className = '',
}: PlayingCardProps) {
  const showBack = faceDown || !card;
  const sizeCls = SIZE_CLASSES[size];

  const rankStr = card ? rankToLabel(card.rank) : '';
  const suitSym = card ? suitToSymbol(card.suit) : '';
  const suitColor = card ? getSuitColorClass(card.suit, fourColor) : 'text-slate-900';
  const isCourt = card ? card.rank >= 11 : false;

  return (
    <motion.div
      initial={{ opacity: 0, y: -14, scale: 0.88 }}
      animate={{
        opacity: dimmed ? 0.45 : 1,
        y: highlight ? -6 : 0,
        scale: highlight ? 1.04 : 1,
      }}
      transition={{ duration: 0.28, delay, ease: [0.22, 1, 0.36, 1] }}
      className={`card-perspective relative shrink-0 select-none ${sizeCls} ${className}`}
    >
      <div className={`card-inner-3d relative h-full w-full ${showBack ? 'is-flipped' : ''}`}>
        {/* Front Face */}
        <div
          className={`card-face absolute inset-0 flex flex-col justify-between overflow-hidden rounded-[inherit] border bg-gradient-to-br from-[#fffdf8] via-[#faf5ea] to-[#ede3cf] p-1 shadow-[0_6px_16px_rgba(0,0,0,0.48)] ${
            highlight
              ? 'border-amber-400 ring-2 ring-amber-400/90 shadow-[0_0_22px_rgba(245,196,81,0.75)]'
              : 'border-amber-900/20'
          }`}
        >
          {card && (
            <>
              {/* Top-left corner rank & suit */}
              <div className={`flex flex-col items-center self-start leading-none font-extrabold tracking-tight ${suitColor}`}>
                <span className={size === 'xs' ? 'text-[10px]' : size === 'sm' ? 'text-[11px]' : size === 'md' ? 'text-xs' : 'text-sm'}>
                  {rankStr}
                </span>
                <span className={size === 'xs' ? 'text-[9px]' : size === 'sm' ? 'text-[10px]' : 'text-xs'}>
                  {suitSym}
                </span>
              </div>

              {/* Center emblem */}
              <div className={`pointer-events-none flex items-center justify-center ${suitColor}`}>
                {isCourt ? (
                  <div className="relative flex items-center justify-center">
                    <span
                      className={`font-serif font-black drop-shadow-xs ${
                        size === 'xs'
                          ? 'text-sm'
                          : size === 'sm'
                            ? 'text-base'
                            : size === 'md'
                              ? 'text-xl'
                              : size === 'lg'
                                ? 'text-2xl'
                                : 'text-3xl'
                      }`}
                    >
                      {card.rank === 14 ? suitSym : rankStr}
                    </span>
                    {card.rank !== 14 && (
                      <span className="ml-0.5 text-[0.58em] opacity-75">{suitSym}</span>
                    )}
                  </div>
                ) : (
                  <span
                    className={`${
                      size === 'xs'
                        ? 'text-base'
                        : size === 'sm'
                          ? 'text-lg'
                          : size === 'md'
                            ? 'text-2xl'
                            : size === 'lg'
                              ? 'text-3xl'
                              : 'text-4xl'
                    }`}
                  >
                    {suitSym}
                  </span>
                )}
              </div>

              {/* Bottom-right subtle corner */}
              {size !== 'xs' && (
                <div className={`flex rotate-180 flex-col items-center self-end leading-none font-extrabold opacity-80 ${suitColor}`}>
                  <span className={size === 'sm' ? 'text-[9px]' : 'text-[10px]'}>{rankStr}</span>
                </div>
              )}
            </>
          )}
        </div>

        {/* Card Back Face */}
        <div className="card-face card-face-back card-back-pattern absolute inset-0 flex items-center justify-center overflow-hidden rounded-[inherit] border border-amber-300/45 p-1 shadow-[0_6px_16px_rgba(0,0,0,0.55)]">
          <div className="flex h-full w-full items-center justify-center rounded-[4px] border border-amber-400/35">
            <span className="text-amber-300/65 text-xs">♠</span>
          </div>
        </div>
      </div>
    </motion.div>
  );
}
