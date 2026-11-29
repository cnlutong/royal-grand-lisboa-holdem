import type { PlayerActionPayload, RoomSnapshot, ServerInfoResponse } from '@poker/shared';
import { motion } from 'framer-motion';
import {
  Coins,
  LogOut,
  Palette,
  Play,
  QrCode,
  ScrollText,
  Users,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { useViewportLayout } from '../utils/useViewportLayout.js';
import { ActionDock } from './ActionDock.js';
import { BuyChipsModal } from './BuyChipsModal.js';
import { PlayingCard } from './PlayingCard.js';
import { RoomShareModal } from './RoomShareModal.js';
import { SeatPod } from './SeatPod.js';
import { WinCelebrationCanvas } from './WinCelebrationCanvas.js';

interface PokerTableViewProps {
  snapshot: RoomSnapshot;
  serverInfo: ServerInfoResponse | null;
  onStartGame: () => void;
  onAction: (payload: PlayerActionPayload) => void;
  onSitDown: (seatIndex: number, buyInAmount?: number) => void;
  onStandUp: () => void;
  onBuyChips: (amount: number) => void;
  onShowCards: () => void;
  onLeaveRoom: () => void;
}

interface SeatCoord {
  x: number;
  y: number;
  betPos: 'top' | 'bottom' | 'left' | 'right';
}

const LANDSCAPE_COORDS: Record<number, SeatCoord[]> = {
  2: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 50, y: 15, betPos: 'bottom' },
  ],
  3: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 16, y: 31, betPos: 'right' },
    { x: 84, y: 31, betPos: 'left' },
  ],
  4: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 13, y: 49, betPos: 'right' },
    { x: 50, y: 14, betPos: 'bottom' },
    { x: 87, y: 49, betPos: 'left' },
  ],
  5: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 13, y: 57, betPos: 'right' },
    { x: 26, y: 16, betPos: 'bottom' },
    { x: 74, y: 16, betPos: 'bottom' },
    { x: 87, y: 57, betPos: 'left' },
  ],
  6: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 13, y: 60, betPos: 'right' },
    { x: 18, y: 20, betPos: 'bottom' },
    { x: 50, y: 13, betPos: 'bottom' },
    { x: 82, y: 20, betPos: 'bottom' },
    { x: 87, y: 60, betPos: 'left' },
  ],
  7: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 13, y: 64, betPos: 'right' },
    { x: 15, y: 28, betPos: 'right' },
    { x: 36, y: 13, betPos: 'bottom' },
    { x: 64, y: 13, betPos: 'bottom' },
    { x: 85, y: 28, betPos: 'left' },
    { x: 87, y: 64, betPos: 'left' },
  ],
  8: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 15, y: 70, betPos: 'right' },
    { x: 12, y: 40, betPos: 'right' },
    { x: 26, y: 15, betPos: 'bottom' },
    { x: 50, y: 12, betPos: 'bottom' },
    { x: 74, y: 15, betPos: 'bottom' },
    { x: 88, y: 40, betPos: 'left' },
    { x: 85, y: 70, betPos: 'left' },
  ],
  9: [
    { x: 50, y: 84, betPos: 'top' },
    { x: 17, y: 74, betPos: 'right' },
    { x: 11, y: 46, betPos: 'right' },
    { x: 20, y: 18, betPos: 'bottom' },
    { x: 40, y: 12, betPos: 'bottom' },
    { x: 60, y: 12, betPos: 'bottom' },
    { x: 80, y: 18, betPos: 'bottom' },
    { x: 89, y: 46, betPos: 'left' },
    { x: 83, y: 74, betPos: 'left' },
  ],
};

const PORTRAIT_COORDS: Record<number, SeatCoord[]> = {
  2: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 50, y: 12, betPos: 'bottom' },
  ],
  3: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 20, y: 22, betPos: 'bottom' },
    { x: 80, y: 22, betPos: 'bottom' },
  ],
  4: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 14, y: 34, betPos: 'right' },
    { x: 50, y: 11, betPos: 'bottom' },
    { x: 86, y: 34, betPos: 'left' },
  ],
  5: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 15, y: 63, betPos: 'right' },
    { x: 20, y: 19, betPos: 'bottom' },
    { x: 80, y: 19, betPos: 'bottom' },
    { x: 85, y: 63, betPos: 'left' },
  ],
  6: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 15, y: 64, betPos: 'right' },
    { x: 15, y: 27, betPos: 'right' },
    { x: 50, y: 11, betPos: 'bottom' },
    { x: 85, y: 27, betPos: 'left' },
    { x: 85, y: 64, betPos: 'left' },
  ],
  7: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 15, y: 66, betPos: 'right' },
    { x: 14, y: 32, betPos: 'right' },
    { x: 30, y: 12, betPos: 'bottom' },
    { x: 70, y: 12, betPos: 'bottom' },
    { x: 86, y: 32, betPos: 'left' },
    { x: 85, y: 66, betPos: 'left' },
  ],
  8: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 15, y: 67, betPos: 'right' },
    { x: 13, y: 35, betPos: 'right' },
    { x: 22, y: 17, betPos: 'bottom' },
    { x: 50, y: 10, betPos: 'bottom' },
    { x: 78, y: 17, betPos: 'bottom' },
    { x: 87, y: 35, betPos: 'left' },
    { x: 85, y: 67, betPos: 'left' },
  ],
  9: [
    { x: 50, y: 86, betPos: 'top' },
    { x: 15, y: 68, betPos: 'right' },
    { x: 12, y: 36, betPos: 'right' },
    { x: 18, y: 20, betPos: 'right' },
    { x: 36, y: 10, betPos: 'bottom' },
    { x: 64, y: 10, betPos: 'bottom' },
    { x: 82, y: 20, betPos: 'left' },
    { x: 88, y: 36, betPos: 'left' },
    { x: 85, y: 68, betPos: 'left' },
  ],
};

const STREET_LABELS: Record<RoomSnapshot['street'], string> = {
  waiting: '等待开局',
  preflop: '翻牌前',
  flop: '翻牌圈',
  turn: '转牌圈',
  river: '河牌圈',
  showdown: '摊牌结算',
};

export function PokerTableView({
  snapshot,
  serverInfo,
  onStartGame,
  onAction,
  onSitDown,
  onStandUp,
  onBuyChips,
  onShowCards,
  onLeaveRoom,
}: PokerTableViewProps) {
  const { isPortrait, isCompactHeight } = useViewportLayout();
  const [muted, setMuted] = useState(soundEngine.isMuted());
  const [fourColor, setFourColor] = useState(false);
  const [showShareModal, setShowShareModal] = useState(false);
  const [showBuyModal, setShowBuyModal] = useState(false);
  const [sitTargetSeat, setSitTargetSeat] = useState<number | null>(null);
  const [showLogDrawer, setShowLogDrawer] = useState(false);
  const [nextHandCountdown, setNextHandCountdown] = useState<number | null>(null);

  const prevTurnRef = useRef<boolean>(false);
  const prevBoardCountRef = useRef<number>(0);
  const prevHandRef = useRef<number>(0);
  const prevShowdownKeyRef = useRef<string | null>(null);

  const mySeat =
    snapshot.mySeatIndex !== null ? snapshot.seats[snapshot.mySeatIndex] : null;
  const isMyTurn =
    snapshot.mySeatIndex !== null && snapshot.actingSeat === snapshot.mySeatIndex;
  const isHost = snapshot.myPlayerId === snapshot.hostId;

  // Audio reactive cues
  useEffect(() => {
    if (snapshot.handNumber !== prevHandRef.current && snapshot.handNumber > 0) {
      prevHandRef.current = snapshot.handNumber;
      soundEngine.playCardDeal();
    }
  }, [snapshot.handNumber]);

  useEffect(() => {
    if (snapshot.communityCards.length > prevBoardCountRef.current) {
      soundEngine.playCardFlip();
    }
    prevBoardCountRef.current = snapshot.communityCards.length;
  }, [snapshot.communityCards.length]);

  useEffect(() => {
    if (isMyTurn && !prevTurnRef.current) {
      soundEngine.playTurnAlert();
    }
    prevTurnRef.current = isMyTurn;
  }, [isMyTurn]);

  // Countdown tick in last 5s when it's your turn
  useEffect(() => {
    if (!isMyTurn || !snapshot.turnDeadline) return;
    let lastTickSec = -1;
    const interval = setInterval(() => {
      const secs = Math.ceil((snapshot.turnDeadline! - Date.now()) / 1000);
      if (secs > 0 && secs <= 5 && secs !== lastTickSec) {
        lastTickSec = secs;
        soundEngine.playTick();
      }
    }, 250);
    return () => clearInterval(interval);
  }, [isMyTurn, snapshot.turnDeadline]);

  // Showdown celebration sound & particles
  const celebrationKey = useMemo(() => {
    if (snapshot.street !== 'showdown' || !snapshot.showdownResults?.length) return null;
    return `win-${snapshot.handNumber}-${snapshot.showdownResults.map((r) => r.potAmount).join('-')}`;
  }, [snapshot.street, snapshot.showdownResults, snapshot.handNumber]);

  useEffect(() => {
    if (celebrationKey && celebrationKey !== prevShowdownKeyRef.current) {
      prevShowdownKeyRef.current = celebrationKey;
      const iWon = snapshot.showdownResults?.some((r) =>
        r.winners.some((w) => w.playerId === snapshot.myPlayerId),
      );
      if (iWon) {
        soundEngine.playWin(snapshot.totalPot >= snapshot.config.bigBlind * 20);
      }
    }
  }, [celebrationKey, snapshot.showdownResults, snapshot.myPlayerId, snapshot.totalPot, snapshot.config.bigBlind]);

  // Next hand countdown display
  useEffect(() => {
    if (!snapshot.nextHandAt || snapshot.street !== 'showdown') {
      setNextHandCountdown(null);
      return;
    }
    const update = () => {
      const secs = Math.max(0, Math.ceil((snapshot.nextHandAt! - Date.now()) / 1000));
      setNextHandCountdown(secs);
    };
    update();
    const t = setInterval(update, 250);
    return () => clearInterval(t);
  }, [snapshot.nextHandAt, snapshot.street]);

  const winnerIds = useMemo(() => {
    const ids = new Set<string>();
    for (const pot of snapshot.showdownResults ?? []) {
      for (const w of pot.winners) ids.add(w.playerId);
    }
    return ids;
  }, [snapshot.showdownResults]);

  const winningCardIds = useMemo(() => {
    const ids = new Set<string>();
    if (snapshot.street === 'showdown' && snapshot.showdownResults) {
      for (const pot of snapshot.showdownResults) {
        for (const w of pot.winners) {
          for (const cardId of w.hand?.bestFiveIds ?? []) {
            ids.add(cardId);
          }
        }
      }
    } else if (snapshot.myEvaluatedHand && snapshot.communityCards.length >= 3) {
      for (const cardId of snapshot.myEvaluatedHand.bestFiveIds) {
        ids.add(cardId);
      }
    }
    return ids;
  }, [snapshot.street, snapshot.showdownResults, snapshot.myEvaluatedHand, snapshot.communityCards.length]);

  const totalSeats = snapshot.config.maxPlayers;
  const anchorSeat = snapshot.mySeatIndex ?? 0;
  const coordsList = (isPortrait ? PORTRAIT_COORDS : LANDSCAPE_COORDS)[totalSeats] ?? LANDSCAPE_COORDS[9];

  const eligibleSeatedCount = snapshot.seats.filter((s) => s && s.chips > 0).length;
  const compactSeats = isCompactHeight || isPortrait || totalSeats >= 7;

  return (
    <div
      className="casino-ambient relative flex h-[100dvh] w-full flex-col overflow-hidden"
      style={{
        paddingTop: 'var(--safe-top)',
        paddingBottom: 'var(--safe-bottom)',
        paddingLeft: 'var(--safe-left)',
        paddingRight: 'var(--safe-right)',
      }}
      onClick={() => soundEngine.unlock()}
    >
      <WinCelebrationCanvas triggerKey={celebrationKey} />

      {/* Top HUD Bar */}
      <header className={`relative z-30 flex shrink-0 items-center justify-between gap-1.5 px-2.5 sm:gap-2 sm:px-5 ${isCompactHeight ? 'py-1' : 'py-1.5 sm:py-2'}`}>
        <div className="flex items-center gap-1.5 sm:gap-2">
          <button
            type="button"
            onClick={onLeaveRoom}
            className="flex min-h-[34px] shrink-0 items-center gap-1 whitespace-nowrap rounded-xl border border-white/10 bg-black/45 px-2 text-xs font-semibold text-slate-300 hover:bg-white/10 sm:min-h-[38px] sm:px-2.5"
          >
            <LogOut className="h-3.5 w-3.5" />
            <span className="hidden sm:inline">退出</span>
          </button>

          <button
            type="button"
            onClick={() => setShowShareModal(true)}
            className="flex min-h-[34px] shrink-0 items-center gap-1 whitespace-nowrap rounded-xl border border-amber-400/35 bg-amber-500/15 px-2.5 text-[11px] font-bold text-amber-200 hover:bg-amber-500/25 sm:min-h-[38px] sm:gap-1.5 sm:px-3 sm:text-xs"
          >
            <QrCode className="h-3.5 w-3.5 shrink-0" />
            <span className="tabular-nums tracking-wider">房号 {snapshot.roomCode}</span>
          </button>

          <div className="hidden items-center gap-2 whitespace-nowrap rounded-xl border border-white/10 bg-black/40 px-3 py-1.5 text-[11px] text-slate-300 md:flex">
            <span>盲注 {snapshot.config.smallBlind}/{snapshot.config.bigBlind}</span>
            {snapshot.config.ante > 0 && <span>· 前注 {snapshot.config.ante}</span>}
            <span>· 第 {snapshot.handNumber} 手</span>
          </div>
        </div>

        <div className="flex items-center gap-1 sm:gap-1.5">
          {mySeat && (
            <button
              type="button"
              onClick={() => setShowBuyModal(true)}
              className="flex min-h-[34px] shrink-0 items-center gap-1 whitespace-nowrap rounded-xl border border-emerald-400/40 bg-emerald-500/15 px-2 text-[11px] font-bold text-emerald-200 hover:bg-emerald-500/25 sm:min-h-[38px] sm:px-2.5 sm:text-xs"
            >
              <Coins className="h-3.5 w-3.5 shrink-0" />
              <span>购买筹码</span>
            </button>
          )}

          {mySeat && (
            <button
              type="button"
              onClick={onStandUp}
              className="hidden min-h-[34px] shrink-0 items-center gap-1 whitespace-nowrap rounded-xl border border-white/10 bg-black/45 px-2.5 text-xs text-slate-300 hover:bg-white/10 sm:flex sm:min-h-[38px]"
            >
              <Users className="h-3.5 w-3.5" /> 站起观战
            </button>
          )}

          <button
            type="button"
            title="切换四色/双色牌面"
            onClick={() => setFourColor((v) => !v)}
            className={`flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-xl border transition sm:h-[38px] sm:w-[38px] ${
              fourColor
                ? 'border-sky-400/50 bg-sky-500/20 text-sky-200'
                : 'border-white/10 bg-black/45 text-slate-300'
            }`}
          >
            <Palette className="h-4 w-4" />
          </button>

          <button
            type="button"
            title="音效开关"
            onClick={() => {
              const next = !muted;
              soundEngine.setMuted(next);
              setMuted(next);
            }}
            className="flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-xl border border-white/10 bg-black/45 text-slate-300 sm:h-[38px] sm:w-[38px]"
          >
            {muted ? <VolumeX className="h-4 w-4 text-rose-400" /> : <Volume2 className="h-4 w-4 text-amber-300" />}
          </button>

          <button
            type="button"
            title="牌局记录"
            onClick={() => setShowLogDrawer((v) => !v)}
            className="flex h-[34px] w-[34px] shrink-0 items-center justify-center rounded-xl border border-white/10 bg-black/45 text-slate-300 sm:h-[38px] sm:w-[38px]"
          >
            <ScrollText className="h-4 w-4" />
          </button>
        </div>
      </header>

      {/* Main Casino Table Stage */}
      <main className="relative flex-1 overflow-hidden">
        {/* Oval Table Felt + Rail */}
        <div
          className={`absolute left-1/2 -translate-x-1/2 -translate-y-1/2 ${
            isPortrait
              ? 'top-[49%] h-[78%] w-[86%] max-w-[440px] rounded-[999px] p-2'
              : isCompactHeight
                ? 'top-[46%] h-[68%] w-[82%] max-w-[880px] rounded-[999px] p-2'
                : 'top-1/2 h-[74%] w-[82%] max-w-[960px] rounded-[999px] p-2.5 sm:p-4'
          } table-rail-outer`}
        >
          <div className="table-rail-gold-trim relative h-full w-full rounded-[inherit] p-1">
            <div className="table-felt relative flex h-full w-full flex-col items-center justify-center rounded-[inherit]">
              {/* Subtle Felt Watermark */}
              {!isCompactHeight && (
                <div className="pointer-events-none absolute top-[12%] text-center opacity-25">
                  <div className="text-[10px] font-black tracking-[0.35em] text-amber-200 uppercase">
                    ROYAL HOLD&apos;EM
                  </div>
                  <div className="text-[9px] tracking-[0.2em] text-emerald-100">
                    盲注 {snapshot.config.smallBlind}/{snapshot.config.bigBlind}
                  </div>
                </div>
              )}

              {/* Pot Badges */}
              {snapshot.totalPot > 0 && (
                <div className={`z-10 flex flex-wrap items-center justify-center gap-1.5 px-4 ${isCompactHeight ? 'mb-1' : 'mb-2'}`}>
                  <div className="flex items-center gap-1.5 rounded-full border border-amber-300/45 bg-black/60 px-3 py-0.5 shadow-lg sm:py-1">
                    <span className="h-2 w-2 rounded-full bg-gradient-to-br from-amber-300 to-amber-600 sm:h-2.5 sm:w-2.5" />
                    <span className="text-[10px] text-amber-100/80 sm:text-[11px]">总底池</span>
                    <span className="tabular-nums text-xs font-black text-amber-300 sm:text-sm">
                      {snapshot.totalPot.toLocaleString()}
                    </span>
                  </div>
                  {snapshot.pots.length > 1 &&
                    snapshot.pots.map((pot) => (
                      <div
                        key={pot.label}
                        className="tabular-nums rounded-full border border-white/15 bg-black/50 px-2 py-0.5 text-[10px] font-semibold text-slate-200"
                      >
                        {pot.label} {pot.amount.toLocaleString()}
                      </div>
                    ))}
                </div>
              )}

              {/* Community Cards (5 Slots) */}
              <div className="z-10 flex items-center justify-center gap-1 sm:gap-2">
                {Array.from({ length: 5 }).map((_, idx) => {
                  const card = snapshot.communityCards[idx];
                  if (!card) {
                    return (
                      <div
                        key={`empty-${idx}`}
                        className={`rounded-md border border-emerald-200/15 bg-black/20 ${
                          isPortrait || isCompactHeight ? 'h-[46px] w-8 sm:h-[52px] sm:w-9' : 'h-[68px] w-12 sm:h-[82px] sm:w-[58px]'
                        }`}
                      />
                    );
                  }
                  return (
                    <PlayingCard
                      key={card.id}
                      card={card}
                      size={isPortrait || isCompactHeight ? 'sm' : 'lg'}
                      fourColor={fourColor}
                      highlight={winningCardIds.has(card.id)}
                      dimmed={
                        snapshot.street === 'showdown' &&
                        winningCardIds.size > 0 &&
                        !winningCardIds.has(card.id)
                      }
                      delay={idx < 3 ? idx * 0.08 : 0.05}
                    />
                  );
                })}
              </div>

              {/* Street Status / Waiting Start CTA / Showdown Banner */}
              <div className="z-10 mt-2.5 flex flex-col items-center px-3 text-center">
                {snapshot.street === 'waiting' ? (
                  <div className="flex flex-col items-center gap-2">
                    <div className="rounded-full bg-black/45 px-3 py-1 text-xs text-emerald-100/90">
                      {eligibleSeatedCount < 2
                        ? `当前 ${eligibleSeatedCount} 人有筹码，需至少 2 人入座后开局`
                        : `已就绪 ${eligibleSeatedCount} 名玩家，准备开局`}
                    </div>
                    {isHost ? (
                      <button
                        type="button"
                        disabled={eligibleSeatedCount < 2}
                        onClick={() => {
                          soundEngine.unlock();
                          onStartGame();
                        }}
                        className="gold-btn flex min-h-[44px] items-center gap-2 rounded-full px-6 text-sm font-black shadow-xl disabled:opacity-40"
                      >
                        <Play className="h-4 w-4 fill-current" />
                        开始发牌
                      </button>
                    ) : (
                      <span className="text-[11px] text-amber-200/80">等待房主点击开始...</span>
                    )}
                  </div>
                ) : snapshot.street === 'showdown' && snapshot.showdownResults ? (
                  <motion.div
                    initial={{ opacity: 0, y: 8 }}
                    animate={{ opacity: 1, y: 0 }}
                    className="rounded-xl border border-amber-400/45 bg-black/75 px-3.5 py-1.5 shadow-xl"
                  >
                    {snapshot.showdownResults.map((res) => (
                      <div key={res.potLabel} className="text-xs font-bold text-amber-200">
                        <span className="text-amber-400">{res.potLabel}：</span>
                        {res.winners
                          .map(
                            (w) =>
                              `${w.playerName}${w.hand ? `(${w.hand.detailName})` : ''} +${w.amount.toLocaleString()}`,
                          )
                          .join(' / ')}
                      </div>
                    ))}
                    {nextHandCountdown !== null && (
                      <div className="mt-1 flex items-center justify-center gap-2 text-[10px] text-slate-300">
                        <span>{nextHandCountdown} 秒后自动开始下一手...</span>
                        {isHost && eligibleSeatedCount >= 2 && (
                          <button
                            type="button"
                            onClick={onStartGame}
                            className="rounded-full border border-amber-400/50 bg-amber-500/20 px-2 py-0.5 font-bold text-amber-200 hover:bg-amber-500/35"
                          >
                            立即下一手
                          </button>
                        )}
                      </div>
                    )}
                  </motion.div>
                ) : (
                  <div className="rounded-full bg-black/35 px-3 py-0.5 text-[11px] font-semibold tracking-wider text-emerald-100/75">
                    {STREET_LABELS[snapshot.street]} · 第 {snapshot.handNumber} 手
                  </div>
                )}
              </div>
            </div>
          </div>
        </div>

        {/* Positioned Seats Around the Oval */}
        {snapshot.seats.map((seatPlayer, realSeatIndex) => {
          const visualIndex =
            (((realSeatIndex - anchorSeat) % totalSeats) + totalSeats) % totalSeats;
          const coord = coordsList[visualIndex] ?? { x: 50, y: 50, betPos: 'top' as const };
          const isLocal = realSeatIndex === snapshot.mySeatIndex;
          const isActing = snapshot.actingSeat === realSeatIndex;
          const isWinner = Boolean(seatPlayer && winnerIds.has(seatPlayer.id));

          // In compact landscape phone view, pull bottom local seat slightly higher and side-by-side cards
          const adjustedY =
            isCompactHeight && visualIndex === 0
              ? 84
              : isCompactHeight && coord.y <= 16
                ? 13
                : coord.y;

          return (
            <div
              key={realSeatIndex}
              className="absolute z-20 -translate-x-1/2 -translate-y-1/2"
              style={{ left: `${coord.x}%`, top: `${adjustedY}%` }}
            >
              <SeatPod
                seatIndex={realSeatIndex}
                player={seatPlayer}
                snapshot={snapshot}
                isLocalPlayer={isLocal}
                isActing={isActing}
                isWinner={isWinner}
                winningCardIds={winningCardIds}
                fourColor={fourColor}
                compact={compactSeats}
                horizontalCards={isCompactHeight && isLocal}
                canSitHere={snapshot.mySeatIndex === null && seatPlayer === null}
                onSitClick={(idx) => setSitTargetSeat(idx)}
                betBadgePosition={coord.betPos}
              />
            </div>
          );
        })}

        {/* Collapsible Action Log Drawer */}
        {showLogDrawer && (
          <div className="glass-panel absolute top-2 right-3 z-40 max-h-[60dvh] w-72 overflow-y-auto rounded-2xl border border-amber-400/25 p-3 shadow-2xl">
            <div className="mb-2 flex items-center justify-between text-xs font-bold text-amber-200">
              <span>实时牌局记录</span>
              <button
                type="button"
                onClick={() => setShowLogDrawer(false)}
                className="text-slate-400 hover:text-white"
              >
                关闭
              </button>
            </div>
            <div className="space-y-1.5 text-[11px]">
              {snapshot.actionLog.map((entry) => (
                <div
                  key={entry.id}
                  className={`rounded-lg bg-white/[0.03] px-2 py-1 ${
                    entry.tone === 'win'
                      ? 'text-emerald-300 font-semibold'
                      : entry.tone === 'danger'
                        ? 'text-rose-300'
                        : entry.tone === 'gold'
                          ? 'text-amber-200'
                          : 'text-slate-300'
                  }`}
                >
                  {entry.text}
                </div>
              ))}
            </div>
          </div>
        )}
      </main>

      {/* Bottom Ergonomic Action Bar */}
      <footer className={`relative z-30 shrink-0 px-3 sm:px-6 ${isCompactHeight ? 'pb-1.5' : 'pb-2.5 sm:pb-3'}`}>
        <div className={`mx-auto ${isCompactHeight ? 'max-w-4xl' : 'max-w-2xl'}`}>
          {mySeat ? (
            <ActionDock
              snapshot={snapshot}
              mySeat={mySeat}
              isMyTurn={isMyTurn}
              isPortrait={isPortrait}
              isCompactHeight={isCompactHeight}
              onAction={onAction}
              onShowCards={onShowCards}
              onOpenBuyChips={() => setShowBuyModal(true)}
            />
          ) : (
            <div className="glass-panel flex items-center justify-between rounded-2xl border border-white/10 px-4 py-2.5 text-xs text-slate-300">
              <span>当前处于观战模式，点击桌面任意虚线空位即可携带筹码入座</span>
              <span className="rounded-full bg-white/10 px-2.5 py-0.5 text-[11px]">
                观战 {snapshot.spectators.length} 人
              </span>
            </div>
          )}
        </div>
      </footer>

      {/* Modals */}
      <RoomShareModal
        open={showShareModal}
        snapshot={snapshot}
        serverInfo={serverInfo}
        onClose={() => setShowShareModal(false)}
      />

      {mySeat && (
        <BuyChipsModal
          open={showBuyModal}
          initialChips={snapshot.config.initialChips}
          bigBlind={snapshot.config.bigBlind}
          currentChips={mySeat.chips}
          pendingRebuy={mySeat.pendingRebuy}
          onClose={() => setShowBuyModal(false)}
          onConfirm={onBuyChips}
        />
      )}

      {sitTargetSeat !== null && (
        <BuyChipsModal
          open={true}
          title={`入座 ${sitTargetSeat + 1} 号位`}
          subtitle="选择携带入座的初始筹码数量"
          initialChips={snapshot.config.initialChips}
          bigBlind={snapshot.config.bigBlind}
          currentChips={0}
          pendingRebuy={0}
          onClose={() => setSitTargetSeat(null)}
          onConfirm={(amount) => {
            onSitDown(sitTargetSeat, amount);
            setSitTargetSeat(null);
          }}
        />
      )}
    </div>
  );
}
