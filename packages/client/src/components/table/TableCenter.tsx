import type { RoomSnapshot } from '@poker/shared';
import { BotPlus, Play, SkipForward } from 'lucide-react';
import { AnimatePresence, motion } from 'motion/react';
import { useRef } from 'react';
import { boardRevealDelay, streetForBoardIndex } from '../../fx/timing.js';
import { A, anchorRef } from '../../utils/anchors.js';
import { fmt } from '../../utils/format.js';
import { PlayingCard } from '../PlayingCard.js';
import { ChipStack } from '../ui/ChipStack.js';
import type { TableGeo } from './layout.js';

interface TableCenterProps {
  snapshot: RoomSnapshot;
  geo: TableGeo;
  fourColor: boolean;
  winningCardIds: Set<string>;
  dramatic: boolean;
  nextHandIn: number | null;
  isHost: boolean;
  readyCount: number;
  onStart: () => void;
  onAddBot: () => void;
}

export function TableCenter({
  snapshot,
  geo,
  fourColor,
  winningCardIds,
  dramatic,
  nextHandIn,
  isHost,
  readyCount,
  onStart,
  onAddBot,
}: TableCenterProps) {
  const hasEmptySeat = snapshot.seats.some((s) => s === null);
  const w = geo.boardCardW;
  const h = Math.round(w * 1.4);
  const gap = Math.round(w * 0.12);
  const boardW = w * 5 + gap * 4;
  const bb = snapshot.config.bigBlind;

  // Cards on board at first render are shown instantly; later arrivals get a suspense delay.
  const delaysRef = useRef<Map<string, number> | null>(null);
  if (delaysRef.current === null) {
    delaysRef.current = new Map(snapshot.communityCards.map((c) => [c.id, 0]));
  }
  const delays = delaysRef.current;
  snapshot.communityCards.forEach((c, i) => {
    if (!delays.has(c.id)) {
      const street = streetForBoardIndex(i);
      const first = street === 'flop' ? 0 : i;
      delays.set(c.id, boardRevealDelay(street, i - first, dramatic));
    }
  });
  if (snapshot.communityCards.length === 0 && delays.size > 0) delays.clear();

  const isShowdown = snapshot.street === 'showdown';
  const waiting = snapshot.street === 'waiting';

  return (
    <div
      className="pointer-events-none absolute"
      style={{ left: geo.cx, top: geo.cy, width: 0, height: 0 }}
    >
      {/* deck anchor for dealing */}
      <div ref={anchorRef(A.deck)} className="absolute" style={{ left: -4, top: -h * 1.15, width: 8, height: 8 }} />

      {/* Pot */}
      <div
        className="absolute left-0 flex -translate-x-1/2 flex-col items-center"
        style={{ bottom: h / 2 + Math.max(8, h * 0.14) }}
      >
        <AnimatePresence>
          {snapshot.totalPot > 0 && (
            <motion.div
              key="pot"
              initial={{ scale: 0.5, opacity: 0 }}
              animate={{ scale: 1, opacity: 1 }}
              exit={{ scale: 0.5, opacity: 0 }}
              className="flex items-center gap-2 rounded-full border-2 border-ink bg-black/70 py-1 pr-3 pl-2"
              style={{ boxShadow: '0 3px 0 #000, inset 0 0 0 1px rgba(246,197,68,.35)' }}
            >
              <div ref={anchorRef(A.pot)}>
                <ChipStack amount={snapshot.totalPot} unit={bb} size={Math.max(18, w * 0.34)} />
              </div>
              <motion.span
                key={snapshot.totalPot}
                initial={{ scale: 1.35, color: '#ffffff' }}
                animate={{ scale: 1, color: '#f6c544' }}
                transition={{ type: 'spring', stiffness: 600, damping: 20 }}
                className="num leading-none"
                style={{ fontSize: Math.max(22, w * 0.44) }}
              >
                {fmt(snapshot.totalPot)}
              </motion.span>
            </motion.div>
          )}
        </AnimatePresence>
        {snapshot.pots.length > 1 && (
          <div className="mt-1 flex gap-1">
            {snapshot.pots.map((p, i) => (
              <span
                key={p.label}
                className="num rounded-full border border-ink bg-black/60 px-2 py-[1px] text-[11px] text-bone/80"
              >
                {i === 0 ? '主' : `边${i}`} {fmt(p.amount)}
              </span>
            ))}
          </div>
        )}
      </div>

      {/* Board */}
      {!waiting && (
        <div
          className="absolute flex"
          style={{ left: -boardW / 2, top: -h / 2, gap, width: boardW, height: h }}
        >
          {Array.from({ length: 5 }).map((_, i) => {
            const card = snapshot.communityCards[i];
            return (
              <div key={i} ref={anchorRef(A.board(i))} className="relative" style={{ width: w, height: h }}>
                <div className="card-slot absolute inset-0" />
                {card && (
                  <PlayingCard
                    key={card.id}
                    card={card}
                    w={w}
                    fourColor={fourColor}
                    enter="drop"
                    revealAfter={delays.get(card.id) || undefined}
                    suspense={i >= 3}
                    highlight={isShowdown && winningCardIds.has(card.id)}
                    dimmed={isShowdown && winningCardIds.size > 0 && !winningCardIds.has(card.id)}
                  />
                )}
              </div>
            );
          })}
        </div>
      )}

      {/* Waiting / next hand */}
      <div
        className={`absolute ${waiting || geo.mode === 'portrait' ? '-translate-x-1/2' : '-translate-y-1/2'}`}
        style={
          waiting
            ? { left: 0, top: -24 }
            : geo.mode === 'portrait'
              ? { left: 0, top: h / 2 + 10 }
              : { left: boardW / 2 + gap * 2, top: 0 }
        }
      >
        {waiting ? (
          <div className="pointer-events-auto flex flex-col items-center gap-2">
            <div className="num flex items-center gap-2 text-bone/70" style={{ fontSize: Math.max(14, w * 0.26) }}>
              {Array.from({ length: snapshot.config.maxPlayers }).map((_, i) => (
                <span
                  key={i}
                  className={`inline-block h-2.5 w-2.5 rounded-full border border-ink ${i < readyCount ? 'bg-gold' : 'bg-white/10'}`}
                />
              ))}
            </div>
            {isHost ? (
              <button
                type="button"
                disabled={readyCount < 2}
                onClick={onStart}
                className={`btn btn-gold btn-skew px-8 ${readyCount >= 2 ? 'pulse-ring' : ''}`}
                style={{ height: Math.max(46, w * 0.75), fontSize: Math.max(18, w * 0.32) }}
              >
                <span className="flex items-center gap-2">
                  <Play className="h-5 w-5 fill-current" />
                  发牌
                </span>
              </button>
            ) : null}
            {isHost && hasEmptySeat && (
              <button
                type="button"
                onClick={onAddBot}
                className="btn btn-ghost h-9 px-4 text-[14px]"
              >
                <BotPlus className="h-4 w-4 text-cyan" />
                <span className="font-cn">{readyCount < 2 ? '加个机器人陪玩' : '添加机器人'}</span>
              </button>
            )}
            {isHost ? null : (
              <div className="font-cn text-bone/60" style={{ fontSize: Math.max(14, w * 0.26) }}>
                等待房主
              </div>
            )}
          </div>
        ) : isShowdown && nextHandIn !== null ? (
          <div className={`pointer-events-auto flex items-center gap-2 ${geo.mode === 'portrait' ? '' : 'flex-col'}`}>
            <span className="num flex h-11 w-11 flex-col items-center justify-center rounded-full border-2 border-ink bg-black/70 leading-none text-bone/80">
              <span className="text-[9px] tracking-widest text-mute">NEXT</span>
              <span className="text-[18px]">{nextHandIn}</span>
            </span>
            {isHost && readyCount >= 2 && (
              <button type="button" onClick={onStart} className="btn btn-ghost h-8 w-8 rounded-full p-0" aria-label="立即下一手">
                <SkipForward className="h-4 w-4" />
              </button>
            )}
          </div>
        ) : null}
      </div>
    </div>
  );
}
