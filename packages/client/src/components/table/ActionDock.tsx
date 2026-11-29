import type { PlayerActionPayload, RoomSnapshot, SeatPlayerView } from '@poker/shared';
import { Check, Eye, Minus, Plus } from 'lucide-react';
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

type PreAction = 'none' | 'checkfold' | 'callany';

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

  const [raiseTo, setRaiseTo] = useState(minRaiseTo);
  const [sizing, setSizing] = useState(false);
  const [pre, setPre] = useState<PreAction>('none');

  useEffect(() => {
    setRaiseTo(minRaiseTo);
    setSizing(false);
  }, [minRaiseTo, snapshot.street, snapshot.handNumber, isMyTurn]);

  useEffect(() => {
    setPre('none');
  }, [snapshot.handNumber, snapshot.street]);

  const step = Math.max(1, snapshot.config.smallBlind);
  const potBase = Math.max(snapshot.totalPot + toCall, snapshot.config.bigBlind * 2);
  const presets = useMemo(() => {
    const clampT = (v: number) => Math.max(minRaiseTo, Math.min(maxTotal, Math.round(v / step) * step));
    return [
      { label: '最小', v: minRaiseTo },
      { label: '½池', v: clampT(snapshot.currentHighestBet + potBase * 0.5) },
      { label: '¾池', v: clampT(snapshot.currentHighestBet + potBase * 0.75) },
      { label: '底池', v: clampT(snapshot.currentHighestBet + potBase) },
      { label: '全下', v: maxTotal },
    ];
  }, [minRaiseTo, maxTotal, potBase, snapshot.currentHighestBet, step]);

  const allInRaise = raiseTo >= maxTotal;

  const submit = useCallback(
    (payload: PlayerActionPayload) => {
      soundEngine.unlock();
      if (payload.type === 'fold') soundEngine.playFold();
      else if (payload.type === 'check') soundEngine.playCheck();
      else if (payload.type === 'allin') soundEngine.playAllIn();
      else soundEngine.playChips(payload.type === 'raise' ? 4 : 2);
      setSizing(false);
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
    if (!sizing) {
      setSizing(true);
      soundEngine.playChips(1);
      return;
    }
    submit(allInRaise ? { type: 'allin' } : { type: 'raise', raiseTo });
  }, [canRaise, raiseLocked, mySeat.chips, toCall, sizing, allInRaise, raiseTo, submit]);

  // Pre-actions fire when the turn arrives.
  const preRef = useRef(pre);
  preRef.current = pre;
  useEffect(() => {
    if (!isMyTurn || preRef.current === 'none') return;
    const choice = preRef.current;
    const t = setTimeout(() => {
      if (choice === 'checkfold') submit(toCall === 0 ? { type: 'check' } : { type: 'fold' });
      else submit(toCall === 0 ? { type: 'check' } : callIsAllIn ? { type: 'allin' } : { type: 'call' });
      setPre('none');
    }, 280);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isMyTurn]);

  // Keyboard
  useEffect(() => {
    if (!isMyTurn) return;
    const onKey = (e: KeyboardEvent) => {
      const tag = (e.target as HTMLElement | null)?.tagName;
      if (tag === 'INPUT' && (e.target as HTMLInputElement).type !== 'range') return;
      const k = e.key.toLowerCase();
      if (k === 'f') doFold();
      else if (k === 'c' || k === ' ') {
        e.preventDefault();
        doCall();
      } else if (k === 'r' || (k === 'enter' && sizing)) doRaise();
      else if (k === 'escape') setSizing(false);
      else if (sizing && (k === 'arrowup' || k === 'arrowright'))
        setRaiseTo((v) => Math.min(maxTotal, v + snapshot.config.bigBlind));
      else if (sizing && (k === 'arrowdown' || k === 'arrowleft'))
        setRaiseTo((v) => Math.max(minRaiseTo, v - snapshot.config.bigBlind));
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [isMyTurn, doFold, doCall, doRaise, sizing, maxTotal, minRaiseTo, snapshot.config.bigBlind]);

  const btnH = mode === 'compact' ? 48 : 58;
  const font = mode === 'compact' ? 18 : 21;
  const wrap = 'mx-auto grid w-full max-w-[680px] grid-cols-3 gap-2.5 sm:gap-3';

  // ── Non-acting states ──
  if (mySeat.status === 'busted' && snapshot.street !== 'showdown') {
    return (
      <div className="mx-auto flex w-full max-w-[680px] justify-center">
        <button type="button" onClick={onBuy} className="btn btn-gold btn-skew px-10" style={{ height: btnH, fontSize: font }}>
          <span className="flex items-center gap-2">
            <Plus className="h-5 w-5" strokeWidth={3} /> 补充筹码
          </span>
        </button>
      </div>
    );
  }

  if (mySeat.canShowCards) {
    return (
      <div className="mx-auto flex w-full max-w-[680px] justify-center">
        <button
          type="button"
          onClick={() => {
            soundEngine.playReveal(true);
            onShowCards();
          }}
          className="btn btn-violet btn-skew px-10"
          style={{ height: btnH, fontSize: font }}
        >
          <span className="flex items-center gap-2">
            <Eye className="h-5 w-5" /> 亮牌
          </span>
        </button>
      </div>
    );
  }

  if (!isMyTurn) {
    const inHand = mySeat.status === 'active' && mySeat.hasCards && snapshot.street !== 'showdown' && snapshot.street !== 'waiting';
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
        <div className="flex h-full items-center justify-center" style={{ minHeight: btnH }}>
          {label && <span className="font-cn text-[15px] tracking-widest text-mute">{label}</span>}
        </div>
      );
    }
    const toggle = (v: PreAction, text: string) => (
      <button
        type="button"
        aria-pressed={pre === v}
        onClick={() => setPre((cur) => (cur === v ? 'none' : v))}
        className={`btn btn-skew ${pre === v ? 'btn-violet' : 'btn-ghost'}`}
        style={{ height: btnH - 8, fontSize: font - 3 }}
      >
        <span className="flex items-center gap-2">
          <span
            className={`flex h-5 w-5 items-center justify-center rounded border-2 ${pre === v ? 'border-white bg-white text-violet' : 'border-white/30'}`}
          >
            {pre === v && <Check className="h-3.5 w-3.5" strokeWidth={4} />}
          </span>
          {text}
        </span>
      </button>
    );
    return (
      <div className={wrap}>
        {toggle('checkfold', '过 / 弃')}
        <div />
        {toggle('callany', toCall > 0 ? `跟 ${fmt(callAmt)}` : '跟任何')}
      </div>
    );
  }

  // ── My turn ──
  const fill = maxTotal > minRaiseTo ? ((raiseTo - minRaiseTo) / (maxTotal - minRaiseTo)) * 100 : 100;

  return (
    <div className="relative mx-auto w-full max-w-[680px]">
      <AnimatePresence>
        {sizing && canRaise && (
          <motion.div
            initial={{ opacity: 0, y: 16, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 12 }}
            transition={{ type: 'spring', stiffness: 520, damping: 34 }}
            className={`panel panel-hard absolute bottom-full z-40 mb-3 rounded-2xl p-3 ${
              mode === 'portrait' ? 'inset-x-0' : 'right-0 w-[min(400px,44%)] min-w-[300px]'
            }`}
          >
            <div className="mb-3 flex items-center gap-2">
              <button
                type="button"
                className="btn btn-ghost btn-icon shrink-0"
                aria-label="减少"
                onClick={() => setRaiseTo((v) => Math.max(minRaiseTo, v - snapshot.config.bigBlind))}
              >
                <Minus className="h-5 w-5" />
              </button>
              <div className="flex-1 text-center">
                <motion.div
                  key={allInRaise ? 'allin' : 'amt'}
                  initial={{ scale: 1.2 }}
                  animate={{ scale: 1 }}
                  className={`num leading-none ${allInRaise ? 'text-magenta' : 'text-gold'}`}
                  style={{ fontSize: 34 }}
                >
                  {allInRaise ? 'ALL IN' : fmt(raiseTo)}
                </motion.div>
              </div>
              <button
                type="button"
                className="btn btn-ghost btn-icon shrink-0"
                aria-label="增加"
                onClick={() => setRaiseTo((v) => Math.min(maxTotal, v + snapshot.config.bigBlind))}
              >
                <Plus className="h-5 w-5" />
              </button>
            </div>
            <input
              type="range"
              min={minRaiseTo}
              max={maxTotal}
              step={step}
              value={raiseTo}
              onChange={(e) => setRaiseTo(Number(e.target.value))}
              className="bet-slider w-full"
              style={{ '--fill': `${fill}%` } as React.CSSProperties}
              aria-label="加注金额"
            />
            <div className="mt-2 grid grid-cols-5 gap-1.5">
              {presets.map((p) => (
                <button
                  key={p.label}
                  type="button"
                  onClick={() => {
                    soundEngine.playChips(1);
                    setRaiseTo(p.v);
                  }}
                  className={`h-10 rounded-lg border-2 font-cn text-[15px] transition ${
                    raiseTo === p.v
                      ? p.label === '全下'
                        ? 'border-ink bg-magenta text-white'
                        : 'border-ink bg-gold text-ink'
                      : 'border-white/10 bg-white/5 text-bone/80'
                  }`}
                >
                  {p.label}
                </button>
              ))}
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      <motion.div
        className="grid grid-cols-3 gap-2.5 sm:gap-3"
        initial={{ y: 24, opacity: 0 }}
        animate={{ y: 0, opacity: 1 }}
        transition={{ type: 'spring', stiffness: 500, damping: 30 }}
      >
        <button type="button" onClick={doFold} className="btn btn-blood btn-skew" style={{ height: btnH, fontSize: font }}>
          <span>弃牌</span>
        </button>
        <button type="button" onClick={doCall} className="btn btn-jade btn-skew" style={{ height: btnH, fontSize: font }}>
          <span className="flex flex-col items-center leading-none">
            <span>{toCall === 0 ? '过牌' : callIsAllIn ? '全下' : '跟注'}</span>
            {toCall > 0 && (
              <span className="num mt-1" style={{ fontSize: font * 0.72 }}>
                {fmt(callAmt)}
              </span>
            )}
          </span>
        </button>
        <button
          type="button"
          onClick={doRaise}
          disabled={!canRaise && (raiseLocked || mySeat.chips <= toCall)}
          className={`btn btn-skew ${sizing && allInRaise ? 'btn-violet' : 'btn-gold'}`}
          style={{ height: btnH, fontSize: font }}
        >
          <span className="flex flex-col items-center leading-none">
            <span>
              {!canRaise ? '全下' : sizing ? (allInRaise ? 'ALL IN' : '确认') : snapshot.currentHighestBet === 0 ? '下注' : '加注'}
            </span>
            {canRaise && sizing && !allInRaise && (
              <span className="num mt-1" style={{ fontSize: font * 0.72 }}>
                {fmt(raiseTo)}
              </span>
            )}
          </span>
        </button>
      </motion.div>
    </div>
  );
}
