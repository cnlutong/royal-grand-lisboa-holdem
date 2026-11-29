import type { PlayerActionPayload, RoomSnapshot, SeatPlayerView } from '@poker/shared';
import { Check, Eye, Minus, Plus, SlidersHorizontal } from 'lucide-react';
import { AnimatePresence, motion } from 'motion/react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { soundEngine } from '../../audio/soundEngine.js';
import { fmt } from '../../utils/format.js';
import type { LayoutMode } from './layout.js';

interface ActionDockProps {
  snapshot: RoomSnapshot;
  mySeat: SeatPlayerView;
  isMyTurn: boolean;
  mode: LayoutMode;
  onAction: (payload: PlayerActionPayload) => void;
  onShowCards: () => void;
  onBuy: () => void;
}

type PreAction = 'none' | 'checkfold' | 'check' | 'callany';

/** Height the dock needs for a layout (two rows except on short landscape phones). */
export function dockHeight(mode: LayoutMode): number {
  return mode === 'compact' ? 60 : mode === 'portrait' ? 132 : 124;
}

export function ActionDock({ snapshot, mySeat, isMyTurn, mode, onAction, onShowCards, onBuy }: ActionDockProps) {
  const toCall = Math.max(0, snapshot.currentHighestBet - mySeat.betThisStreet);
  const maxTotal = mySeat.betThisStreet + mySeat.chips;
  const minRaiseTo = Math.min(maxTotal, snapshot.minRaiseTo);
  const raiseLocked = maxTotal > snapshot.currentHighestBet && snapshot.minRaiseTo <= snapshot.currentHighestBet;
  const canRaise =
    !raiseLocked &&
    mySeat.chips > toCall &&
    snapshot.minRaiseTo > snapshot.currentHighestBet &&
    maxTotal > snapshot.currentHighestBet;
  const callAmt = Math.min(mySeat.chips, toCall);
  const callIsAllIn = toCall > 0 && mySeat.chips <= toCall;
  const compact = mode === 'compact';

  const [raiseTo, setRaiseTo] = useState(minRaiseTo);
  const [slider, setSlider] = useState(false);
  const [pre, setPre] = useState<PreAction>('none');

  useEffect(() => {
    setRaiseTo(minRaiseTo);
    setSlider(false);
  }, [minRaiseTo, snapshot.street, snapshot.handNumber, isMyTurn]);

  useEffect(() => {
    setPre('none');
  }, [snapshot.handNumber, snapshot.street]);

  // "Check" pre-action is void once someone bets
  useEffect(() => {
    if (pre === 'check' && toCall > 0) setPre('none');
  }, [pre, toCall]);

  const step = Math.max(1, snapshot.config.smallBlind);
  const bb = snapshot.config.bigBlind;
  const potBase = Math.max(snapshot.totalPot + toCall, bb * 2);
  const presets = useMemo(() => {
    const clampT = (v: number) => Math.max(minRaiseTo, Math.min(maxTotal, Math.round(v / step) * step));
    const list = [
      { label: '最小', v: minRaiseTo },
      { label: '½池', v: clampT(snapshot.currentHighestBet + potBase * 0.5) },
      { label: '¾池', v: clampT(snapshot.currentHighestBet + potBase * 0.75) },
      { label: '底池', v: clampT(snapshot.currentHighestBet + potBase) },
      { label: '全下', v: maxTotal },
    ];
    // Drop presets that collapse onto the same amount (except the ends)
    return list.filter((p, i) => i === 0 || i === list.length - 1 || (p.v !== list[i - 1].v && p.v < maxTotal));
  }, [minRaiseTo, maxTotal, potBase, snapshot.currentHighestBet, step]);

  const allInRaise = raiseTo >= maxTotal;

  const submit = useCallback(
    (payload: PlayerActionPayload) => {
      soundEngine.unlock();
      soundEngine.vibrate(12);
      if (payload.type === 'fold') soundEngine.playFold();
      else if (payload.type === 'check') soundEngine.playCheck();
      else if (payload.type === 'allin') soundEngine.playAllIn();
      else soundEngine.playChips(payload.type === 'raise' ? 4 : 2);
      setSlider(false);
      onAction(payload);
    },
    [onAction],
  );

  const doFold = useCallback(() => submit({ type: 'fold' }), [submit]);
  const doCall = useCallback(
    () => submit(toCall === 0 ? { type: 'check' } : callIsAllIn ? { type: 'allin' } : { type: 'call' }),
    [submit, toCall, callIsAllIn],
  );
  const doRaise = useCallback(() => {
    if (!canRaise) {
      if (!raiseLocked && mySeat.chips > toCall) submit({ type: 'allin' });
      return;
    }
    submit(allInRaise ? { type: 'allin' } : { type: 'raise', raiseTo });
  }, [canRaise, raiseLocked, mySeat.chips, toCall, allInRaise, raiseTo, submit]);

  // Pre-actions fire when the turn arrives.
  const preRef = useRef(pre);
  preRef.current = pre;
  useEffect(() => {
    if (!isMyTurn || preRef.current === 'none') return;
    const choice = preRef.current;
    const t = setTimeout(() => {
      if (choice === 'checkfold') submit(toCall === 0 ? { type: 'check' } : { type: 'fold' });
      else if (choice === 'check') {
        if (toCall === 0) submit({ type: 'check' });
      } else submit(toCall === 0 ? { type: 'check' } : callIsAllIn ? { type: 'allin' } : { type: 'call' });
      setPre('none');
    }, 300);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isMyTurn]);

  // Keyboard: F fold · C/Space check-call · R raise · 1-5 presets · ↑↓ size
  useEffect(() => {
    if (!isMyTurn) return;
    const onKey = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement | null;
      if (el?.tagName === 'INPUT' && (el as HTMLInputElement).type !== 'range') return;
      const k = e.key.toLowerCase();
      if (k === 'f') doFold();
      else if (k === 'c' || k === ' ') {
        e.preventDefault();
        doCall();
      } else if (k === 'r' || k === 'enter') {
        e.preventDefault();
        doRaise();
      } else if (/^[1-5]$/.test(k) && presets[Number(k) - 1]) setRaiseTo(presets[Number(k) - 1].v);
      else if (k === 'arrowup' || k === 'arrowright') setRaiseTo((v) => Math.min(maxTotal, v + bb));
      else if (k === 'arrowdown' || k === 'arrowleft') setRaiseTo((v) => Math.max(minRaiseTo, v - bb));
      else if (k === 'escape') setSlider(false);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [isMyTurn, doFold, doCall, doRaise, presets, maxTotal, minRaiseTo, bb]);

  const btnH = compact ? 50 : mode === 'portrait' ? 62 : 60;
  const font = compact ? 18 : 22;
  const wrap = 'mx-auto w-full max-w-[780px]';

  // ── Context states ──
  if (mySeat.status === 'busted' && snapshot.street !== 'showdown') {
    return (
      <div className={`${wrap} flex h-full items-end justify-center`}>
        <button type="button" onClick={onBuy} className="btn btn-gold btn-skew px-12" style={{ height: btnH, fontSize: font }}>
          <span className="flex items-center gap-2">
            <Plus className="h-6 w-6" strokeWidth={3} /> 补充筹码
          </span>
        </button>
      </div>
    );
  }

  if (mySeat.canShowCards) {
    return (
      <div className={`${wrap} flex h-full items-end justify-center`}>
        <button
          type="button"
          onClick={() => {
            soundEngine.playReveal(true);
            onShowCards();
          }}
          className="btn btn-crimson btn-skew px-12"
          style={{ height: btnH, fontSize: font }}
        >
          <span className="flex items-center gap-2">
            <Eye className="h-6 w-6" /> 亮牌
          </span>
        </button>
      </div>
    );
  }

  const infoLine = (
    <div className="flex items-center justify-center gap-3 text-[15px] font-bold text-bone/70">
      {toCall > 0 && (
        <span>
          需跟 <span className="num text-[18px] text-gold">{fmt(callAmt)}</span>
        </span>
      )}
      {snapshot.totalPot > 0 && (
        <span>
          底池 <span className="num text-[18px] text-bone">{fmt(snapshot.totalPot)}</span>
        </span>
      )}
    </div>
  );

  if (!isMyTurn) {
    const inHand =
      mySeat.status === 'active' && mySeat.hasCards && snapshot.street !== 'showdown' && snapshot.street !== 'waiting';
    if (!inHand) {
      const label =
        mySeat.status === 'folded'
          ? '已弃牌'
          : mySeat.status === 'allin'
            ? 'ALL IN'
            : mySeat.status === 'waiting_next_hand' && snapshot.street !== 'waiting'
              ? '下一手入局'
              : null;
      return (
        <div className={`${wrap} flex h-full items-end justify-center pb-3`}>
          {label && <span className="text-[17px] font-bold tracking-[0.3em] text-mute">{label}</span>}
        </div>
      );
    }
    const toggle = (v: PreAction, text: string) => (
      <button
        type="button"
        aria-pressed={pre === v}
        onClick={() => {
          soundEngine.vibrate(8);
          setPre((cur) => (cur === v ? 'none' : v));
        }}
        className={`btn btn-skew ${pre === v ? 'btn-crimson' : 'btn-ghost'}`}
        style={{ height: btnH - 6, fontSize: font - 3 }}
      >
        <span className="flex items-center gap-2">
          <span
            className={`flex h-5 w-5 shrink-0 items-center justify-center rounded border-2 ${pre === v ? 'border-white bg-white text-crimson' : 'border-white/35'}`}
          >
            {pre === v && <Check className="h-3.5 w-3.5" strokeWidth={4} />}
          </span>
          {text}
        </span>
      </button>
    );
    return (
      <div className={`${wrap} flex h-full flex-col justify-end gap-2`}>
        {!compact && infoLine}
        <div className="grid grid-cols-3 gap-2.5 sm:gap-3">
          {toggle('checkfold', '过 / 弃')}
          {toCall === 0 ? toggle('check', '自动过牌') : <div />}
          {toggle('callany', toCall > 0 ? `跟 ${fmt(callAmt)}` : '跟任何')}
        </div>
      </div>
    );
  }

  // ── My turn ──
  const fill = maxTotal > minRaiseTo ? ((raiseTo - minRaiseTo) / (maxTotal - minRaiseTo)) * 100 : 100;

  const presetRow = canRaise ? (
    <div className={`flex items-center gap-1.5 ${compact ? '' : 'justify-center'}`}>
      {presets.map((p, i) => {
        const on = raiseTo === p.v;
        const isAll = p.v >= maxTotal;
        return (
          <button
            key={p.label}
            type="button"
            onClick={() => {
              soundEngine.playChips(1);
              soundEngine.vibrate(6);
              setRaiseTo(p.v);
            }}
            className={`flex shrink-0 flex-col items-center justify-center rounded-lg border-2 leading-none transition active:scale-95 ${
              on ? (isAll ? 'border-ink bg-magenta text-white' : 'border-ink bg-gold text-ink') : 'border-white/12 bg-black/45 text-bone'
            }`}
            style={{ height: compact ? 44 : 46, minWidth: compact ? 50 : 64, padding: '0 8px', boxShadow: on ? '0 3px 0 #000' : undefined }}
            title={`${i + 1}`}
          >
            <span className="text-[14px] font-extrabold">{p.label}</span>
            {!compact && <span className={`num mt-0.5 text-[13px] ${on ? '' : 'text-gold/80'}`}>{fmt(p.v)}</span>}
          </button>
        );
      })}
      <button
        type="button"
        aria-label="精确下注"
        aria-pressed={slider}
        onClick={() => setSlider((v) => !v)}
        className={`flex shrink-0 items-center justify-center rounded-lg border-2 transition active:scale-95 ${
          slider ? 'border-ink bg-crimson text-white' : 'border-white/12 bg-black/45 text-bone'
        }`}
        style={{ height: compact ? 44 : 46, width: compact ? 44 : 50 }}
      >
        <SlidersHorizontal className="h-5 w-5" />
      </button>
    </div>
  ) : (
    !compact && infoLine
  );

  const buttons = (
    <div className={`grid grid-cols-3 gap-2.5 sm:gap-3 ${compact ? 'min-w-0 flex-1' : ''}`}>
      <button type="button" onClick={doFold} className="btn btn-ash btn-skew" style={{ height: btnH, fontSize: font }}>
        <span>弃牌</span>
      </button>
      <button type="button" onClick={doCall} className="btn btn-jade btn-skew" style={{ height: btnH, fontSize: font }}>
        <span className="flex flex-col items-center leading-none">
          <span>{toCall === 0 ? '过牌' : callIsAllIn ? '全下' : '跟注'}</span>
          {toCall > 0 && (
            <span className="num mt-1" style={{ fontSize: font * 0.8 }}>
              {fmt(callAmt)}
            </span>
          )}
        </span>
      </button>
      <button
        type="button"
        onClick={doRaise}
        disabled={!canRaise && (raiseLocked || mySeat.chips <= toCall)}
        className={`btn btn-skew ${allInRaise || !canRaise ? 'btn-crimson' : 'btn-gold'}`}
        style={{ height: btnH, fontSize: font }}
      >
        <span className="flex flex-col items-center leading-none">
          <span>{!canRaise || allInRaise ? 'ALL IN' : snapshot.currentHighestBet === 0 ? '下注' : '加注'}</span>
          {canRaise && !allInRaise && (
            <span className="num mt-1" style={{ fontSize: font * 0.8 }}>
              {fmt(raiseTo)}
            </span>
          )}
        </span>
      </button>
    </div>
  );

  return (
    <div className={`relative ${wrap} flex h-full flex-col justify-end`}>
      <AnimatePresence>
        {slider && canRaise && (
          <motion.div
            initial={{ opacity: 0, y: 14 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: 10 }}
            transition={{ type: 'spring', stiffness: 520, damping: 34 }}
            className="panel panel-hard absolute bottom-full right-0 left-0 z-40 mx-auto mb-2 flex max-w-[560px] items-center gap-3 rounded-2xl px-3 py-2.5"
          >
            <button
              type="button"
              className="btn btn-ghost btn-icon shrink-0"
              aria-label="减少"
              onClick={() => setRaiseTo((v) => Math.max(minRaiseTo, v - bb))}
            >
              <Minus className="h-5 w-5" />
            </button>
            <input
              type="range"
              min={minRaiseTo}
              max={maxTotal}
              step={step}
              value={raiseTo}
              onChange={(e) => setRaiseTo(Number(e.target.value))}
              className="bet-slider min-w-0 flex-1"
              style={{ '--fill': `${fill}%` } as React.CSSProperties}
              aria-label="加注金额"
            />
            <button
              type="button"
              className="btn btn-ghost btn-icon shrink-0"
              aria-label="增加"
              onClick={() => setRaiseTo((v) => Math.min(maxTotal, v + bb))}
            >
              <Plus className="h-5 w-5" />
            </button>
            <span className={`num w-[4.6em] shrink-0 text-right text-[24px] ${allInRaise ? 'text-magenta' : 'text-gold'}`}>
              {allInRaise ? 'ALL IN' : fmt(raiseTo)}
            </span>
          </motion.div>
        )}
      </AnimatePresence>

      <motion.div
        className={compact ? 'flex items-center gap-2.5' : 'flex flex-col gap-2'}
        initial={{ y: 20, opacity: 0 }}
        animate={{ y: 0, opacity: 1 }}
        transition={{ type: 'spring', stiffness: 520, damping: 30 }}
      >
        {presetRow}
        {buttons}
      </motion.div>
    </div>
  );
}
