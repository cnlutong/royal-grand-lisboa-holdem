import { type Card, rankToLabel, suitToSymbol } from '@poker/shared';
import { motion } from 'motion/react';
import { useEffect, useRef, useState } from 'react';

interface PlayingCardProps {
  card?: Card | null;
  faceDown?: boolean;
  /** Card width in px; height is 1.4x */
  w: number;
  fourColor?: boolean;
  highlight?: boolean;
  dimmed?: boolean;
  /** Entry animation */
  enter?: 'deal' | 'drop' | 'none';
  delay?: number;
  /** Mount face-down then flip open after this many ms */
  revealAfter?: number;
  onRevealed?: () => void;
  tilt?: number;
  /** Tremble while waiting to be revealed */
  suspense?: boolean;
  className?: string;
}

const SUIT_COLORS: Record<Card['suit'], { two: string; four: string }> = {
  spades: { two: '#141019', four: '#141019' },
  hearts: { two: '#e0162f', four: '#e0162f' },
  diamonds: { two: '#e0162f', four: '#1d5fe0' },
  clubs: { two: '#141019', four: '#0f8a4e' },
};

export function PlayingCard({
  card,
  faceDown = false,
  w,
  fourColor = false,
  highlight = false,
  dimmed = false,
  enter = 'drop',
  delay = 0,
  revealAfter,
  onRevealed,
  tilt = 0,
  suspense = false,
  className = '',
}: PlayingCardProps) {
  const [pending, setPending] = useState(revealAfter !== undefined && revealAfter > 0);

  useEffect(() => {
    if (revealAfter === undefined || revealAfter <= 0) {
      setPending(false);
      return;
    }
    setPending(true);
    const t = setTimeout(() => {
      setPending(false);
      onRevealed?.();
    }, revealAfter);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [revealAfter, card?.id]);

  const down = faceDown || !card || pending;
  // Only animate face changes after the first paint (mount uses the entry animation)
  const flipped = useRef(false);
  useEffect(() => {
    const t = setTimeout(() => {
      flipped.current = true;
    }, 0);
    return () => clearTimeout(t);
  }, []);
  const h = Math.round(w * 1.4);
  const color = card ? (fourColor ? SUIT_COLORS[card.suit].four : SUIT_COLORS[card.suit].two) : '#000';
  const rank = card ? rankToLabel(card.rank) : '';
  const suit = card ? suitToSymbol(card.suit) : '';
  const isCourt = card ? card.rank >= 11 && card.rank <= 13 : false;

  const initial =
    enter === 'none'
      ? false
      : enter === 'deal'
        ? { opacity: 0, y: -40, scale: 0.6, rotate: tilt - 25 }
        : { opacity: 0, y: -12, scale: 1.15 };

  return (
    <motion.div
      initial={initial}
      animate={{
        opacity: dimmed ? 0.62 : 1,
        y: highlight ? -Math.round(w * 0.14) : 0,
        scale: 1,
        rotate: tilt,
        filter: dimmed ? 'grayscale(0.7) brightness(0.7)' : 'grayscale(0) brightness(1)',
      }}
      transition={{ type: 'spring', stiffness: 520, damping: 30, delay }}
      className={`relative shrink-0 select-none ${className}`}
      style={{ width: w, height: h, fontSize: w }}
    >
      <div className={`absolute inset-0 ${pending && suspense ? 'jitter' : ''}`}>
        <motion.div
          key={down ? 'back' : 'front'}
          className="absolute inset-0"
          // 2D flip only: persistent 3D transforms make Chromium paint cards above overlays
          initial={flipped.current ? { scaleX: 0.04, skewY: down ? -6 : 6, scale: 1.08 } : false}
          animate={{ scaleX: 1, skewY: 0, scale: 1 }}
          transition={{ type: 'spring', stiffness: 760, damping: 30 }}
        >
          {down ? (
            <div className="card-face card-back">
              <div className="absolute inset-0 flex items-center justify-center">
                <span
                  className="manga-text-thin"
                  style={{ fontFamily: 'var(--font-display)', fontSize: '0.34em', color: '#f6c544' }}
                >
                  皇
                </span>
              </div>
            </div>
          ) : (
            <div className={`card-face card-front ${highlight ? 'card-glow' : ''}`}>
              {card && (
                <>
                  <div className="absolute flex flex-col items-center leading-none" style={{ left: '7%', top: '5%', color }}>
                    <span className="num" style={{ fontSize: '0.44em', letterSpacing: rank === '10' ? '-0.06em' : 0 }}>
                      {rank}
                    </span>
                    <span style={{ fontSize: '0.3em', marginTop: '0.04em' }}>{suit}</span>
                  </div>
                  {isCourt ? (
                    <span
                      className="absolute leading-none"
                      style={{
                        right: '6%',
                        bottom: '4%',
                        color,
                        fontFamily: 'var(--font-display)',
                        fontSize: '0.62em',
                        WebkitTextStroke: '0.02em #000',
                      }}
                    >
                      {rank}
                    </span>
                  ) : (
                    <span className="absolute leading-none" style={{ right: '7%', bottom: '3%', fontSize: '0.66em', color }}>
                      {suit}
                    </span>
                  )}
                </>
              )}
            </div>
          )}
        </motion.div>
      </div>
    </motion.div>
  );
}
