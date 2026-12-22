import type { SeatPlayerView, Street } from '@poker/shared';
import { Bot, BotPlus, Crown, Plus, WifiOff } from 'lucide-react';
import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useRef, useState } from 'react';
import { DEAL_FLIGHT, DEAL_STAGGER } from '../../fx/timing.js';
import { botLevelLabel, botStyleLabel } from '@poker/shared';
import { A, anchorRef } from '../../utils/anchors.js';
import { LEVEL_TONE } from '../../utils/botPrefs.js';
import { getAvatar } from '../../utils/avatars.js';
import { fmt, fmtShort } from '../../utils/format.js';
import { PlayingCard } from '../PlayingCard.js';
import { Avatar } from '../ui/Avatar.js';

export interface SeatPodProps {
  seatIndex: number;
  player: SeatPlayerView | null;
  hero: boolean;
  mode: 'portrait' | 'landscape' | 'compact';
  avatar: number;
  cardW: number;
  street: Street;
  handNumber: number;
  acting: boolean;
  turnDeadline: number | null;
  turnDurationMs: number | null;
  winner: boolean;
  splitWinner?: boolean;
  winAmount: number;
  winningCardIds: Set<string>;
  fourColor: boolean;
  /** Order index in this hand's deal sequence (null = no deal animation) */
  dealPos: number | null;
  dealCount: number;
  canSit: boolean;
  onSit: (seat: number) => void;
  /** Host may drop a bot into this empty seat */
  onAddBot?: (seat: number) => void;
  /** Host may tap a bot to change its level/style */
  onEditBot?: (playerId: string) => void;
  onHeroStackClick?: () => void;
  handLabel?: string | null;
  /** Seat sits on the upper rail: open revealed cards toward the table centre */
  revealBelow?: boolean;
}

function actionText(p: SeatPlayerView, street: Street): { text: string; tone: string } | null {
  if (street === 'waiting') return p.status === 'busted' ? { text: '补码', tone: 'idle' } : null;
  if (p.status === 'waiting_next_hand') return { text: '下局', tone: 'idle' };
  if (p.status === 'busted') return { text: '补码', tone: 'idle' };
  const a = p.lastAction;
  if (!a) return null;
  const amt = a.amount ? ` ${fmtShort(a.amount)}` : '';
  switch (a.type) {
    case 'fold':
      return { text: '弃牌', tone: 'fold' };
    case 'check':
      return { text: '过牌', tone: 'check' };
    case 'call':
      return { text: `跟注${amt}`, tone: 'call' };
    case 'raise':
      return { text: `加注${amt}`, tone: 'raise' };
    case 'allin':
      return { text: 'ALL IN', tone: 'allin' };
    case 'sb':
      return { text: `小盲${amt}`, tone: 'blind' };
    case 'bb':
      return { text: `大盲${amt}`, tone: 'blind' };
    default:
      return null;
  }
}

const BUBBLE_TONE: Record<string, string> = {
  idle: 'bg-[#2a2238] text-mute',
  fold: 'bg-[#2a2238] text-mute',
  check: 'bg-cyan text-ink',
  call: 'bg-jade text-ink',
  raise: 'bg-gold text-ink',
  allin: 'bg-magenta text-white',
  blind: 'bg-[#cfc6e6] text-ink',
};

function TimerRing({ size, deadline, duration }: { size: number; deadline: number; duration: number }) {
  const r = size / 2 + 4;
  const c = 2 * Math.PI * r;
  const elapsed = Math.max(0, duration - (deadline - Date.now()));
  return (
    <svg
      className="pointer-events-none absolute"
      style={{ left: -6, top: -6, width: size + 12, height: size + 12, transform: 'rotate(-90deg)' }}
      viewBox={`0 0 ${size + 12} ${size + 12}`}
    >
      <circle cx={size / 2 + 6} cy={size / 2 + 6} r={r} fill="none" stroke="rgba(0,0,0,.7)" strokeWidth={6} />
      <circle
        key={deadline}
        className="timer-ring"
        cx={size / 2 + 6}
        cy={size / 2 + 6}
        r={r}
        fill="none"
        strokeWidth={4}
        strokeLinecap="round"
        strokeDasharray={c}
        style={
          {
            '--ring-c': `${c}px`,
            animationDuration: `${duration}ms, ${duration}ms`,
            animationDelay: `-${elapsed}ms, -${elapsed}ms`,
          } as React.CSSProperties
        }
      />
    </svg>
  );
}

/** Big countdown digits over the avatar during the last 10 seconds. */
function SecondsLeft({ deadline, size }: { deadline: number; size: number }) {
  const [secs, setSecs] = useState(() => Math.ceil((deadline - Date.now()) / 1000));
  useEffect(() => {
    const t = setInterval(() => setSecs(Math.ceil((deadline - Date.now()) / 1000)), 200);
    return () => clearInterval(t);
  }, [deadline]);
  if (secs > 10 || secs < 0) return null;
  return (
    <div
      className="num pointer-events-none absolute inset-0 flex items-center justify-center rounded-full bg-black/55"
      style={{ fontSize: size * 0.52, color: secs <= 5 ? '#ff3b4e' : '#fff' }}
    >
      {secs}
    </div>
  );
}

export function SeatPod(props: SeatPodProps) {
  const {
    seatIndex,
    player,
    hero,
    mode,
    avatar,
    cardW,
    street,
    handNumber,
    acting,
    turnDeadline,
    turnDurationMs,
    winner,
    splitWinner = false,
    winAmount,
    winningCardIds,
    fourColor,
    dealPos,
    dealCount,
    canSit,
    onSit,
    onAddBot,
    onEditBot,
    onHeroStackClick,
    handLabel,
    revealBelow = false,
  } = props;

  // Remember which revealed hand was already visible at mount, so only fresh reveals flip.
  const seenRevealRef = useRef<string | null>(player?.cards ? `${handNumber}:${player.cards.map((c) => c.id).join()}` : null);

  if (!player) {
    if (!canSit) {
      if (!onAddBot) return null;
      return (
        <motion.button
          type="button"
          onClick={() => onAddBot(seatIndex)}
          whileTap={{ scale: 0.92 }}
          className="flex items-center justify-center rounded-full border-2 border-dashed border-cyan/40 bg-black/35 text-cyan/70 transition hover:border-cyan hover:bg-cyan/10 hover:text-cyan"
          style={{ width: avatar * 0.78, height: avatar * 0.78 }}
          aria-label={`添加机器人到 ${seatIndex + 1} 号位`}
          title="添加机器人"
        >
          <BotPlus className="h-[42%] w-[42%]" strokeWidth={2.4} />
        </motion.button>
      );
    }
    return (
      <motion.button
        type="button"
        onClick={() => onSit(seatIndex)}
        whileTap={{ scale: 0.92 }}
        className="group flex flex-col items-center justify-center rounded-full border-2 border-dashed border-gold/50 bg-black/40 text-gold transition hover:border-gold hover:bg-gold/15"
        style={{ width: avatar, height: avatar }}
        aria-label={`入座 ${seatIndex + 1}`}
      >
        <Plus className="h-1/3 w-1/3" strokeWidth={3} />
      </motion.button>
    );
  }

  const av = getAvatar(player.avatarId);
  const folded = player.status === 'folded';
  const sittingOut = player.status === 'busted' || (player.status === 'waiting_next_hand' && street !== 'waiting');
  const bubble = actionText(player, street);
  const isShowdown = street === 'showdown';
  const hasHole = player.hasCards || Boolean(player.cards);
  const revealKey = player.cards ? `${handNumber}:${player.cards.map((c) => c.id).join()}` : null;
  const freshReveal = !hero && revealKey !== null && revealKey !== seenRevealRef.current;

  const dealDelay = (round: number) =>
    dealPos === null ? 0 : (round * dealCount + dealPos) * DEAL_STAGGER + DEAL_FLIGHT;

  // ── Cards ──
  const faceUp = Boolean(player.cards);
  const showBig = hero || faceUp;
  const w = hero ? cardW : faceUp ? Math.round(cardW * 1.5) : cardW;
  const cards = hasHole ? (
    <div
      ref={anchorRef(A.cards(seatIndex))}
      className={`relative flex ${folded ? 'opacity-40 grayscale' : ''}`}
      style={{ gap: showBig ? Math.round(w * 0.06) : 0 }}
    >
      {[0, 1].map((i) => {
        const c = player.cards?.[i] ?? null;
        const tilt = showBig ? (i === 0 ? -5 : 5) : i === 0 ? -10 : 8;
        const revealAfter = hero
          ? dealPos !== null
            ? Math.round(dealDelay(i) * 1000) + 260
            : undefined
          : freshReveal
            ? 140 + i * 110
            : undefined;
        return (
          <PlayingCard
            key={`${handNumber}-${i}-${c?.id ?? 'x'}`}
            card={c}
            faceDown={!c}
            w={w}
            tilt={tilt}
            fourColor={fourColor}
            highlight={Boolean(c && isShowdown && winningCardIds.has(c.id)) || Boolean(hero && c && !isShowdown && winningCardIds.has(c.id))}
            dimmed={Boolean(c && isShowdown && winningCardIds.size > 0 && !winningCardIds.has(c.id))}
            enter={dealPos !== null ? 'deal' : 'drop'}
            delay={dealPos !== null ? dealDelay(i) : 0}
            revealAfter={revealAfter}
            onRevealed={() => {
              seenRevealRef.current = revealKey;
            }}
            className={showBig ? '' : i === 1 ? '-ml-[45%]' : ''}
          />
        );
      })}
    </div>
  ) : null;

  const avatarNode = (
    <div ref={anchorRef(A.seat(seatIndex))} className="relative" style={{ width: avatar, height: avatar }}>
      {acting && turnDeadline && turnDurationMs ? (
        <TimerRing size={avatar} deadline={turnDeadline} duration={turnDurationMs} />
      ) : null}
      {acting && (
        <motion.div
          className="pointer-events-none absolute -inset-1 rounded-full"
          style={{ boxShadow: `0 0 0 2px #000, 0 0 22px 4px ${av.accent}` }}
          animate={{ opacity: [0.5, 1, 0.5] }}
          transition={{ duration: 1.2, repeat: Infinity }}
        />
      )}
      {winner && (
        <motion.div
          className="pointer-events-none absolute -inset-2 rounded-full"
          style={{ boxShadow: '0 0 0 3px #000, 0 0 0 6px #f6c544, 0 0 40px 10px rgba(246,197,68,.75)' }}
          initial={{ scale: 1.6, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          transition={{ type: 'spring', stiffness: 500, damping: 20 }}
        />
      )}
      <Avatar id={player.avatarId} size={avatar} dim={folded || sittingOut || !player.connected} />
      {acting && turnDeadline ? <SecondsLeft deadline={turnDeadline} size={avatar} /> : null}
      {player.isHost && (
        <span className="absolute -top-1 -left-1 flex h-[38%] w-[38%] items-center justify-center rounded-full border-2 border-ink bg-gold text-ink">
          <Crown className="h-[62%] w-[62%]" strokeWidth={2.6} />
        </span>
      )}
      {player.isBot && (
        <span
          className={`absolute -right-1 -bottom-1 flex h-[38%] w-[38%] items-center justify-center rounded-full border-2 border-ink ${
            LEVEL_TONE[player.bot?.level ?? 'normal']
          }`}
          title={player.bot ? `机器人 · ${botLevelLabel(player.bot.level)}·${botStyleLabel(player.bot.style)}` : '机器人'}
        >
          <Bot className="h-[62%] w-[62%]" strokeWidth={2.6} />
        </span>
      )}
      {!player.connected && (
        <span className="absolute -right-1 -bottom-1 flex h-[38%] w-[38%] items-center justify-center rounded-full border-2 border-ink bg-blood text-white">
          <WifiOff className="h-[60%] w-[60%]" strokeWidth={2.6} />
        </span>
      )}
    </div>
  );

  const editBot = player.isBot && onEditBot ? () => onEditBot(player.id) : undefined;
  const plateClick = hero ? onHeroStackClick : editBot;
  const plate = (
    <button
      type="button"
      disabled={!plateClick}
      onClick={plateClick}
      aria-label={editBot ? `调整机器人 ${player.name}` : undefined}
      className={`relative z-10 flex flex-col items-center rounded-lg border-2 px-2 py-[3px] leading-none ${
        winner
          ? 'border-ink bg-gold text-ink'
          : hero
            ? 'border-ink bg-[#1b1330] text-bone'
            : 'border-ink bg-[#120c1f]/95 text-bone'
      }`}
      style={{
        minWidth: avatar * 1.8,
        marginTop: -avatar * 0.16,
        boxShadow: winner ? '0 3px 0 #6b4106' : '0 3px 0 #000',
      }}
    >
      <span
        className="max-w-[8em] truncate font-bold"
        style={{ fontSize: Math.max(12, avatar * 0.22), opacity: winner ? 0.85 : 0.82 }}
      >
        {player.name}
      </span>
      <span className="num mt-[2px]" style={{ fontSize: Math.max(16, avatar * 0.34), color: winner ? '#1b1003' : '#f6c544' }}>
        {fmt(player.chips)}
        {player.pendingRebuy > 0 && (
          <span className="ml-1 text-jade" style={{ fontSize: '0.7em' }}>
            +{fmtShort(player.pendingRebuy)}
          </span>
        )}
      </span>
    </button>
  );

  const bubbleNode = (
    <AnimatePresence mode="popLayout">
      {bubble && !(isShowdown && !folded) && (
        <motion.div
          key={`${bubble.text}-${player.lastAction?.handId ?? 0}`}
          initial={{ scale: 0.3, opacity: 0, y: 6 }}
          animate={{ scale: 1, opacity: folded || sittingOut ? 0.75 : 1, y: 0 }}
          exit={{ scale: 0.6, opacity: 0 }}
          transition={{ type: 'spring', stiffness: 700, damping: 22 }}
          className={`pointer-events-none absolute z-20 rounded-md border-2 border-ink px-2 py-[3px] font-extrabold leading-none whitespace-nowrap ${BUBBLE_TONE[bubble.tone]}`}
          style={{
            fontSize: Math.max(13, avatar * 0.24),
            boxShadow: '0 2px 0 #000',
            ...(hero ? { right: '100%', top: avatar * 0.5, translate: '-6px -50%' } : { left: '50%', top: -4, translate: '-50% -100%' }),
            rotate: bubble.tone === 'allin' ? '-4deg' : undefined,
          }}
        >
          {bubble.text}
        </motion.div>
      )}
    </AnimatePresence>
  );

  const handTag =
    isShowdown && player.evaluatedHand && !folded ? (
      <motion.div
        initial={{ scale: 0.4, opacity: 0 }}
        animate={{ scale: 1, opacity: 1 }}
        transition={{ type: 'spring', stiffness: 600, damping: 20, delay: 0.25 }}
        className={`mt-1 rounded border-2 border-ink px-2 py-[3px] font-extrabold leading-none whitespace-nowrap ${
          winner
            ? splitWinner
              ? 'bg-jade text-ink'
              : 'bg-gold text-ink'
            : 'bg-[#3a1524] text-[#ffb8c8]'
        }`}
        style={{ fontSize: Math.max(12, avatar * 0.23), boxShadow: '0 2px 0 #000' }}
      >
        {winner ? (splitWinner ? '★ 平 · ' : '★ 胜 · ') : '负 · '}
        {player.evaluatedHand.detailName || player.evaluatedHand.categoryName}
      </motion.div>
    ) : null;

  // Lift opponent +amount above revealed face-up hole cards when cards sit above the avatar
  const winTagTop = !hero && faceUp && !revealBelow ? -(Math.round(w * 1.4) + avatar * 0.52) : -avatar * 0.5;
  const winTag = (
    <AnimatePresence>
      {winner && winAmount > 0 && (
        <motion.div
          key="win"
          className="manga-text pointer-events-none absolute left-1/2 z-30 whitespace-nowrap text-gold"
          style={{ top: winTagTop, fontFamily: 'var(--font-num)', fontSize: Math.max(18, avatar * 0.46) }}
          initial={{ x: '-50%', y: 20, scale: 0.4, opacity: 0 }}
          animate={{ x: '-50%', y: 0, scale: 1, opacity: 1 }}
          exit={{ opacity: 0, y: -20 }}
          transition={{ type: 'spring', stiffness: 500, damping: 18, delay: 1.1 }}
        >
          +{fmt(winAmount)}
        </motion.div>
      )}
    </AnimatePresence>
  );

  if (hero) {
    return (
      <div
        className="relative flex flex-row items-end gap-2"
        style={{ marginLeft: hasHole ? (mode === 'portrait' ? cardW * 0.9 : cardW * 1.1) : 0 }}
      >
        <div className="relative flex flex-col items-center">
          {bubbleNode}
          {winTag}
          {avatarNode}
          {plate}
        </div>
        <div className="relative flex flex-col items-center">
          <AnimatePresence>
            {handLabel && !folded && (
              <motion.div
                key={handLabel}
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0 }}
                className={`absolute -top-1 left-1/2 z-20 -translate-x-1/2 -translate-y-full rounded-md border-2 border-ink px-2 py-[3px] font-extrabold leading-none whitespace-nowrap ${
                  winner
                    ? splitWinner
                      ? 'bg-jade text-ink'
                      : 'bg-gold text-ink'
                    : isShowdown
                      ? 'bg-[#3a1524] text-[#ffb8c8]'
                      : 'bg-crimson text-white'
                }`}
                style={{ fontSize: Math.max(12, cardW * 0.2), boxShadow: '0 2px 0 #000' }}
              >
                {isShowdown ? (winner ? (splitWinner ? '★ 平 · ' : '★ 胜 · ') : '负 · ') : ''}
                {handLabel}
              </motion.div>
            )}
          </AnimatePresence>
          {cards}
        </div>
      </div>
    );
  }

  return (
    <div className="relative flex flex-col items-center">
      {faceUp && cards ? (
        <div
          className="absolute left-1/2 z-30 -translate-x-1/2"
          style={revealBelow ? { top: '100%', marginTop: 4 } : { bottom: avatar * 0.78 }}
        >
          {cards}
        </div>
      ) : null}
      {bubbleNode}
      {winTag}
      <div className="relative">
        {avatarNode}
        {!faceUp && cards ? (
          <div className="absolute" style={{ left: avatar * 0.62, top: -avatar * 0.12 }}>
            {cards}
          </div>
        ) : null}
      </div>
      {plate}
      {handTag}
    </div>
  );
}
