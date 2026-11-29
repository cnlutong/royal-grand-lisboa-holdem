import type { RoomSnapshot, SeatPlayerView } from '@poker/shared';
import { motion } from 'framer-motion';
import { Crown, Plus, WifiOff } from 'lucide-react';
import { useEffect, useState } from 'react';
import { getAvatar } from '../utils/avatars.js';
import { PlayingCard } from './PlayingCard.js';

interface SeatPodProps {
  seatIndex: number;
  player: SeatPlayerView | null;
  snapshot: RoomSnapshot;
  isLocalPlayer: boolean;
  isActing: boolean;
  isWinner: boolean;
  winningCardIds: Set<string>;
  fourColor: boolean;
  compact: boolean;
  horizontalCards?: boolean;
  canSitHere: boolean;
  onSitClick: (seatIndex: number) => void;
  betBadgePosition: 'top' | 'bottom' | 'left' | 'right';
}

function formatActionLabel(player: SeatPlayerView): { text: string; tone: string } | null {
  if (player.status === 'waiting_next_hand') {
    return { text: '等待下局', tone: 'bg-slate-700/90 text-slate-200 border-slate-500/40' };
  }
  if (player.status === 'busted') {
    return { text: '需补码', tone: 'bg-amber-900/90 text-amber-200 border-amber-400/50' };
  }
  if (!player.lastAction) return null;

  switch (player.lastAction.type) {
    case 'fold':
      return { text: '弃牌', tone: 'bg-zinc-800/95 text-zinc-400 border-zinc-600/40' };
    case 'check':
      return { text: '过牌', tone: 'bg-sky-900/90 text-sky-200 border-sky-400/40' };
    case 'call':
      return { text: `跟注 ${player.lastAction.amount ?? ''}`, tone: 'bg-emerald-900/90 text-emerald-200 border-emerald-400/40' };
    case 'raise':
      return { text: `加注 ${player.lastAction.amount ?? ''}`, tone: 'bg-amber-800/95 text-amber-100 border-amber-400/60' };
    case 'allin':
      return { text: 'ALL IN', tone: 'bg-gradient-to-r from-rose-600 to-amber-600 text-white border-amber-300/70 shadow-[0_0_12px_rgba(244,63,94,0.65)]' };
    case 'sb':
      return { text: `小盲 ${player.lastAction.amount ?? ''}`, tone: 'bg-indigo-900/85 text-indigo-200 border-indigo-400/40' };
    case 'bb':
      return { text: `大盲 ${player.lastAction.amount ?? ''}`, tone: 'bg-purple-900/85 text-purple-200 border-purple-400/40' };
    default:
      return null;
  }
}

export function SeatPod({
  seatIndex,
  player,
  snapshot,
  isLocalPlayer,
  isActing,
  isWinner,
  winningCardIds,
  fourColor,
  compact,
  horizontalCards = false,
  canSitHere,
  onSitClick,
  betBadgePosition,
}: SeatPodProps) {
  const [remainingRatio, setRemainingRatio] = useState(1);
  const [remainingSecs, setRemainingSecs] = useState<number | null>(null);

  useEffect(() => {
    if (!isActing || !snapshot.turnDeadline || !snapshot.turnDurationMs) {
      setRemainingRatio(1);
      setRemainingSecs(null);
      return;
    }

    const update = () => {
      const left = Math.max(0, snapshot.turnDeadline! - Date.now());
      setRemainingRatio(Math.min(1, left / snapshot.turnDurationMs!));
      setRemainingSecs(Math.ceil(left / 1000));
    };
    update();
    const timer = setInterval(update, 120);
    return () => clearInterval(timer);
  }, [isActing, snapshot.turnDeadline, snapshot.turnDurationMs]);

  if (!player) {
    return (
      <button
        type="button"
        disabled={!canSitHere}
        onClick={() => canSitHere && onSitClick(seatIndex)}
        className={`group flex flex-col items-center justify-center rounded-2xl border border-dashed transition ${
          compact ? 'h-10 w-13' : 'h-14 w-20 sm:h-16 sm:w-24'
        } ${
          canSitHere
            ? 'cursor-pointer border-amber-300/35 bg-black/35 text-amber-200/80 hover:border-amber-300 hover:bg-amber-500/15'
            : 'cursor-default border-white/10 bg-black/20 text-slate-500/60'
        }`}
      >
        <Plus className={`${compact ? 'h-3 w-3' : 'h-4 w-4'} opacity-75`} />
        <span className="mt-0.5 text-[9px] font-medium">
          {canSitHere ? '入座' : `${seatIndex + 1}号空位`}
        </span>
      </button>
    );
  }

  const avatar = getAvatar(player.avatarId);
  const isDealer = snapshot.dealerSeat === seatIndex;
  const isFolded = player.status === 'folded';
  const actionBadge = formatActionLabel(player);
  const showCards = player.hasCards || (player.cards && player.cards.length === 2);
  const cardSize = isLocalPlayer
    ? horizontalCards
      ? 'sm'
      : compact
        ? 'md'
        : 'lg'
    : compact
      ? 'xs'
      : 'sm';

  const betPosClass: Record<typeof betBadgePosition, string> = {
    top: 'bottom-full mb-1.5 left-1/2 -translate-x-1/2',
    bottom: 'top-full mt-1.5 left-1/2 -translate-x-1/2',
    left: 'right-full mr-2 top-1/2 -translate-y-1/2',
    right: 'left-full ml-2 top-1/2 -translate-y-1/2',
  };

  const renderCards = showCards && (
    <div
      className={`relative z-10 flex items-center justify-center ${
        horizontalCards
          ? 'gap-1'
          : isLocalPlayer
            ? '-mb-2 gap-1.5'
            : '-mb-2.5 -space-x-2'
      } ${isFolded ? 'opacity-35 grayscale' : ''}`}
    >
      {player.cards ? (
        player.cards.map((c, idx) => (
          <PlayingCard
            key={c.id}
            card={c}
            size={cardSize}
            fourColor={fourColor}
            highlight={winningCardIds.has(c.id)}
            dimmed={
              winningCardIds.size > 0 &&
              !winningCardIds.has(c.id) &&
              snapshot.street === 'showdown'
            }
            delay={idx * 0.08}
            className={
              horizontalCards
                ? ''
                : isLocalPlayer
                  ? idx === 0
                    ? '-rotate-3'
                    : 'rotate-3'
                  : idx === 0
                    ? '-rotate-6'
                    : 'rotate-6'
            }
          />
        ))
      ) : (
        <>
          <PlayingCard faceDown size={cardSize} delay={0} className="-rotate-6" />
          <PlayingCard faceDown size={cardSize} delay={0.07} className="rotate-6" />
        </>
      )}
    </div>
  );

  return (
    <div className="relative flex flex-col items-center">
      {/* Bet Chip Pill on the felt side */}
      {player.betThisStreet > 0 && (
        <motion.div
          initial={{ scale: 0.7, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          className={`pointer-events-none absolute z-20 flex items-center gap-1 whitespace-nowrap rounded-full border border-amber-300/50 bg-[#0b141e]/95 px-2 py-0.5 shadow-[0_4px_12px_rgba(0,0,0,0.7)] ${betPosClass[betBadgePosition]}`}
        >
          <span className="inline-block h-2 w-2 rounded-full border border-amber-100 bg-gradient-to-br from-amber-300 to-amber-600" />
          <span className="tabular-nums text-[10px] font-bold text-amber-200">
            {player.betThisStreet.toLocaleString()}
          </span>
        </motion.div>
      )}

      <div className={horizontalCards ? 'flex items-center gap-2' : 'flex flex-col items-center'}>
        {!horizontalCards && renderCards}

        {/* Player Plate */}
        <div
          className={`relative z-20 flex items-center gap-1.5 rounded-2xl border px-2 py-1 transition-all ${
            compact ? 'min-w-[98px]' : 'min-w-[132px] sm:min-w-[148px] px-2.5 py-1.5 gap-2'
          } ${
            isWinner
              ? 'border-amber-300 bg-gradient-to-b from-amber-950/90 to-[#0d141d]/95 shadow-[0_0_26px_rgba(245,196,81,0.75)] ring-2 ring-amber-400'
              : isActing
                ? 'border-amber-300 bg-[#0d1623]/95 shadow-[0_0_22px_rgba(245,196,81,0.5)]'
                : isLocalPlayer
                  ? 'border-emerald-400/50 bg-[#0b131e]/95 shadow-lg'
                  : 'border-white/12 bg-[#0b121c]/90 shadow-lg'
          } ${isFolded ? 'opacity-55' : ''}`}
        >
          {/* Active Timer Progress Bar */}
          {isActing && remainingSecs !== null && (
            <div className="absolute right-2 bottom-0.5 left-2 h-1 overflow-hidden rounded-full bg-white/10">
              <div
                className={`h-full transition-all duration-100 ${
                  remainingRatio < 0.28 ? 'bg-rose-500' : 'bg-amber-400'
                }`}
                style={{ width: `${remainingRatio * 100}%` }}
              />
            </div>
          )}

          {/* Avatar Circle */}
          <div
            className={`relative flex shrink-0 items-center justify-center rounded-full bg-gradient-to-br ${avatar.gradient} ring-2 ${avatar.ring} ${
              compact ? 'h-7 w-7 text-xs' : 'h-9 w-9 text-base'
            }`}
          >
            <span>{avatar.symbol}</span>
            {!player.connected && (
              <span
                title="掉线重连中"
                className="absolute -top-1 -right-1 flex h-3.5 w-3.5 items-center justify-center rounded-full bg-rose-600 text-white"
              >
                <WifiOff className="h-2 w-2" />
              </span>
            )}
            {player.isHost && (
              <span
                title="房主"
                className="absolute -bottom-1 -left-1 flex h-3.5 w-3.5 items-center justify-center rounded-full bg-amber-400 text-[#1a1102] shadow"
              >
                <Crown className="h-2 w-2" />
              </span>
            )}
          </div>

          {/* Name & Stack */}
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-1">
              <span className="truncate text-[11px] font-bold text-white sm:text-xs">{player.name}</span>
              {isActing && remainingSecs !== null && (
                <span
                  className={`tabular-nums ml-auto text-[10px] font-black ${
                    remainingSecs <= 5 ? 'text-rose-400 animate-pulse' : 'text-amber-300'
                  }`}
                >
                  {remainingSecs}s
                </span>
              )}
            </div>
            <div className="tabular-nums flex items-center gap-1 text-[11px] font-extrabold text-amber-300 sm:text-xs">
              <span>{player.chips.toLocaleString()}</span>
              {player.pendingRebuy > 0 && (
                <span className="text-[9px] font-semibold text-emerald-300">
                  +{player.pendingRebuy}
                </span>
              )}
            </div>
          </div>

          {/* Dealer Button */}
          {isDealer && (
            <div className="absolute -top-2 -right-2 flex h-4 w-4 items-center justify-center rounded-full border border-amber-100 bg-gradient-to-b from-amber-200 to-amber-500 text-[9px] font-black text-slate-950 shadow-md sm:h-5 sm:w-5 sm:text-[10px]">
              D
            </div>
          )}
        </div>

        {horizontalCards && renderCards}
      </div>

      {/* Status / Last Action Pill */}
      {actionBadge && (
        <div
          className={`mt-0.5 whitespace-nowrap rounded-full border px-2 py-0.5 text-[9px] font-bold tracking-wide shadow sm:mt-1 sm:text-[10px] ${actionBadge.tone}`}
        >
          {actionBadge.text}
        </div>
      )}

      {/* Showdown Hand Label */}
      {snapshot.street === 'showdown' && player.evaluatedHand && !isFolded && (
        <div className="mt-0.5 whitespace-nowrap rounded-md border border-amber-400/40 bg-black/80 px-2 py-0.5 text-[9px] font-bold text-amber-200 shadow sm:mt-1 sm:text-[10px]">
          {player.evaluatedHand.detailName}
        </div>
      )}
    </div>
  );
}
