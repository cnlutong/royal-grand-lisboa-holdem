import type { Card, EvaluatedHand, RoomSnapshot } from '@poker/shared';
import { BotPlus, Play, SkipForward } from 'lucide-react';
import { AnimatePresence, motion } from 'motion/react';
import { useRef } from 'react';
import { boardRevealDelay, streetForBoardIndex } from '../../fx/timing.js';
import { A, anchorRef } from '../../utils/anchors.js';
import { fmt, fmtShort } from '../../utils/format.js';
import { PlayingCard } from '../PlayingCard.js';
import { ChipStack } from '../ui/ChipStack.js';
import type { TableGeo } from './layout.js';

const RANK_TEXT: Record<number, string> = { 14: 'A', 13: 'K', 12: 'Q', 11: 'J' };
const SUIT_GLYPH: Record<Card['suit'], string> = { spades: '♠', hearts: '♥', diamonds: '♦', clubs: '♣' };

function rankLabel(rank: number): string {
  return RANK_TEXT[rank] ?? String(rank);
}

/** When winner and best loser share the exact same detailName, surface the kicker/high-card diff. */
function tiebreakerDiffTag(winEv?: EvaluatedHand | null, loseEv?: EvaluatedHand | null): string {
  if (!winEv || !loseEv) return '';
  if (winEv.category !== loseEv.category) return '';
  const wTbs = winEv.tiebreakers ?? [];
  const lTbs = loseEv.tiebreakers ?? [];
  const n = Math.min(wTbs.length, lTbs.length);
  for (let i = 0; i < n; i++) {
    if (wTbs[i] !== lTbs[i]) {
      const tag = [1, 2, 3, 7].includes(winEv.category) ? '踢脚' : '大牌';
      return `·${tag}${rankLabel(wTbs[i])}胜${rankLabel(lTbs[i])}`;
    }
  }
  return '';
}

function MiniCardPill({
  card,
  fourColor,
  used = true,
  isWinner = false,
}: {
  card: Card;
  fourColor: boolean;
  used?: boolean;
  isWinner?: boolean;
}) {
  const rank = rankLabel(card.rank);
  const suit = SUIT_GLYPH[card.suit];
  const color = fourColor
    ? card.suit === 'hearts'
      ? '#e0162f'
      : card.suit === 'diamonds'
        ? '#1d5fe0'
        : card.suit === 'clubs'
          ? '#0f8a4e'
          : '#141019'
    : card.suit === 'hearts' || card.suit === 'diamonds'
      ? '#e0162f'
      : '#141019';
  return (
    <span
      className={`inline-flex items-center rounded border px-1 py-[1px] font-bold leading-none ${
        used
          ? isWinner
            ? 'border-[#f6c544] bg-[#fff9eb] ring-1 ring-[#f6c544]/60'
            : 'border-[#b8a5e0] bg-[#f7f2ea]'
          : 'border-ink/60 bg-[#e6dfd5] opacity-55'
      }`}
      style={{ fontSize: 11, color }}
    >
      {rank}
      {suit}
    </span>
  );
}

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

  // Showdown hand-comparison summary so players clearly see who won, who lost, and with what hands
  const showdownSummary = (() => {
    if (!isShowdown || !snapshot.showdownResults?.length) return null;
    const winMap = new Map<string, number>();
    const splitWinnerIds = new Set<string>();
    const mainPotWinners = new Set<string>();
    let revealed = false;
    let mainPotSplit = false;
    let mainWinnerName = '';
    let mainWinAmt = 0;
    snapshot.showdownResults.forEach((pot, potIdx) => {
      if (potIdx === 0 && pot.winners.length > 1) mainPotSplit = true;
      for (const w of pot.winners) {
        winMap.set(w.playerId, (winMap.get(w.playerId) ?? 0) + w.amount);
        if (pot.winners.length > 1) splitWinnerIds.add(w.playerId);
        if (potIdx === 0) mainPotWinners.add(w.playerId);
        if (!mainWinnerName) {
          mainWinnerName = w.playerName;
          mainWinAmt = w.amount;
        }
        if (w.hand) revealed = true;
      }
    });
    const myWon = winMap.get(snapshot.myPlayerId) ?? 0;
    const iWon = myWon > 0;
    const myIsSplit = splitWinnerIds.has(snapshot.myPlayerId);
    const wonMainPot = mainPotWinners.has(snapshot.myPlayerId);
    const mySeat = snapshot.mySeatIndex !== null ? snapshot.seats[snapshot.mySeatIndex] : null;
    const iLost = !iWon && revealed && Boolean(mySeat && mySeat.status !== 'folded');
    const allContenders = revealed
      ? snapshot.seats
          .filter((s): s is NonNullable<typeof s> => Boolean(s && s.status !== 'folded' && s.cards?.length === 2))
          .map((s) => ({
            id: s.id,
            name: s.name,
            isMe: s.id === snapshot.myPlayerId,
            won: winMap.get(s.id) ?? 0,
            isSplit: splitWinnerIds.has(s.id),
            score: s.evaluatedHand?.score ?? 0,
            ev: s.evaluatedHand ?? null,
            bestIds: new Set(s.evaluatedHand?.bestFiveIds ?? []),
            detail: s.evaluatedHand?.detailName ?? s.evaluatedHand?.categoryName ?? '',
            cards: s.cards!,
          }))
          .sort((a, b) => b.won - a.won || b.score - a.score || (a.isMe ? -1 : b.isMe ? 1 : 0))
      : [];

    // Keep up to 4 rows, always preserving Hero if Hero reached showdown
    let contenders = allContenders.slice(0, 4);
    if (allContenders.length > 4 && !contenders.some((c) => c.isMe)) {
      const meRow = allContenders.find((c) => c.isMe);
      if (meRow) contenders = [...allContenders.slice(0, 3), meRow];
    }

    // Surface kicker/high-card diff when top winner and top loser share the exact same detailName
    const topWinner = contenders.find((c) => c.won > 0);
    const topLoser = contenders.find((c) => c.won === 0);
    if (topWinner && topLoser && topWinner.detail && topWinner.detail === topLoser.detail) {
      const diff = tiebreakerDiffTag(topWinner.ev, topLoser.ev);
      if (diff) topWinner.detail = `${topWinner.detail}${diff}`;
    }

    const header = revealed
      ? iWon && myIsSplit
        ? `✦ 开牌结果 · 平分底池 +${fmt(myWon)}`
        : iWon && !wonMainPot
          ? `★ 开牌结果 · 赢下边池 +${fmt(myWon)}`
          : iWon
            ? `★ 开牌结果 · 你赢了 +${fmt(myWon)}`
            : iLost
              ? `✕ 开牌结果 · 惜败（${mainWinnerName} 胜出）`
              : mainPotSplit
                ? '✦ 开牌结果 · 平分底池'
                : `✦ 开牌结果 · ${mainWinnerName} 胜出`
      : iWon
        ? `★ 不战而胜 · 你收下 +${fmt(myWon)}`
        : `✦ ${mainWinnerName} 不战而胜 · +${fmt(mainWinAmt)}`;
    return { revealed, myIsSplit, iWon, iLost, header, contenders };
  })();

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

      {/* Waiting / showdown comparison panel (always centered below community cards at showdown) */}
      <div
        className="absolute -translate-x-1/2"
        style={waiting ? { left: 0, top: -24 } : { left: 0, top: h / 2 + 10 }}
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
        ) : isShowdown && showdownSummary ? (
          <motion.div
            initial={{ opacity: 0, y: 8, scale: 0.94 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            className={`pointer-events-auto flex flex-col gap-1 rounded-xl border-2 px-3 py-2 backdrop-blur-sm ${
              showdownSummary.iLost
                ? 'border-[#d94868] bg-[#180a16]/90'
                : showdownSummary.iWon && showdownSummary.myIsSplit
                  ? 'border-jade bg-[#081918]/90'
                  : 'border-gold bg-[#140910]/90'
            }`}
            style={{ width: Math.min(Math.max(boardW + 30, 260), 380), boxShadow: '0 6px 18px rgba(0,0,0,.65)' }}
          >
            <div className="flex items-center justify-between gap-2">
              <span
                className={`truncate font-cn text-[12px] font-bold ${
                  showdownSummary.iLost
                    ? 'text-[#ff8da1]'
                    : showdownSummary.iWon && showdownSummary.myIsSplit
                      ? 'text-jade'
                      : 'text-gold'
                }`}
              >
                {showdownSummary.header}
              </span>
              {nextHandIn !== null && (
                <div className="flex shrink-0 items-center gap-1">
                  <span className="num text-[12px] text-bone/70">{nextHandIn}s</span>
                  {isHost && readyCount >= 2 && (
                    <button type="button" onClick={onStart} className="btn btn-ghost h-6 w-6 rounded-full p-0" aria-label="立即下一手">
                      <SkipForward className="h-3.5 w-3.5" />
                    </button>
                  )}
                </div>
              )}
            </div>
            {showdownSummary.revealed ? (
              <div className="flex flex-col gap-1">
                {showdownSummary.contenders.map((c) => {
                  const isW = c.won > 0;
                  return (
                    <div
                      key={c.id}
                      className={`flex items-center gap-1.5 rounded-md border px-2 py-1 text-[11px] ${
                        isW
                          ? c.isSplit
                            ? 'border-jade/50 bg-[#0d2c28]/80'
                            : 'border-gold/60 bg-[#362507]/80'
                          : 'border-white/10 bg-[#1c1224]/75'
                      }`}
                    >
                      <span
                        className={`rounded px-1.5 py-[1px] text-[10px] font-extrabold leading-none ${
                          isW
                            ? c.isSplit
                              ? 'bg-jade text-ink'
                              : 'bg-gold text-ink'
                            : 'bg-[#4a1a2e] text-[#ff9cb0]'
                        }`}
                      >
                        {isW ? (c.isSplit ? '平' : '胜') : '负'}
                      </span>
                      <span className={`max-w-[64px] truncate font-bold ${isW ? 'text-gold' : 'text-bone'}`}>
                        {c.name}
                        {c.isMe ? '(你)' : ''}
                      </span>
                      <span className="flex shrink-0 items-center gap-0.5">
                        {c.cards.map((card) => (
                          <MiniCardPill
                            key={card.id}
                            card={card}
                            fourColor={fourColor}
                            used={c.bestIds.size === 0 || c.bestIds.has(card.id)}
                            isWinner={isW}
                          />
                        ))}
                      </span>
                      <span className={`min-w-0 flex-1 truncate ${isW ? 'text-white' : 'text-bone/70'}`}>{c.detail}</span>
                      {isW && <span className="num shrink-0 text-[12px] text-gold">+{fmtShort(c.won)}</span>}
                    </div>
                  );
                })}
              </div>
            ) : (
              <div className="font-cn text-[11px] text-mute">其余玩家全数弃牌，直接收下底池</div>
            )}
          </motion.div>
        ) : null}
      </div>
    </div>
  );
}
