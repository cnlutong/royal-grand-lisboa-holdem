import type { PlayerActionPayload, RoomSnapshot, SeatPlayerView } from '@poker/shared';
import { Flame, Hand, ShieldAlert, TrendingUp } from 'lucide-react';
import { useEffect, useState } from 'react';
import { soundEngine } from '../audio/soundEngine.js';

interface ActionDockProps {
  snapshot: RoomSnapshot;
  mySeat: SeatPlayerView;
  isMyTurn: boolean;
  isPortrait: boolean;
  isCompactHeight: boolean;
  onAction: (payload: PlayerActionPayload) => void;
  onShowCards: () => void;
  onOpenBuyChips: () => void;
}

export function ActionDock({
  snapshot,
  mySeat,
  isMyTurn,
  isPortrait,
  isCompactHeight,
  onAction,
  onShowCards,
  onOpenBuyChips,
}: ActionDockProps) {
  const toCall = Math.max(0, snapshot.currentHighestBet - mySeat.betThisStreet);
  const maxTotal = mySeat.betThisStreet + mySeat.chips;
  const minRaiseTo = Math.min(maxTotal, snapshot.minRaiseTo);
  const isRaiseLockedOut =
    maxTotal > snapshot.currentHighestBet && snapshot.minRaiseTo <= snapshot.currentHighestBet;
  const canRaise =
    !isRaiseLockedOut &&
    mySeat.chips > toCall &&
    snapshot.minRaiseTo > snapshot.currentHighestBet &&
    maxTotal > snapshot.currentHighestBet;

  const [raiseTo, setRaiseTo] = useState<number>(minRaiseTo);

  useEffect(() => {
    setRaiseTo(minRaiseTo);
  }, [minRaiseTo, snapshot.street, snapshot.handNumber, isMyTurn]);

  if (mySeat.status === 'busted' && snapshot.street !== 'showdown') {
    return (
      <div className="glass-panel flex items-center justify-between gap-3 rounded-2xl border border-amber-400/35 px-4 py-2.5 shadow-xl">
        <div className="text-xs text-amber-100">您的桌面筹码已耗尽，购买筹码即可继续参与下一局</div>
        <button
          type="button"
          onClick={onOpenBuyChips}
          className="gold-btn min-h-[42px] shrink-0 rounded-xl px-4 text-xs font-extrabold"
        >
          立即购买筹码
        </button>
      </div>
    );
  }

  if (mySeat.canShowCards) {
    return (
      <div className="glass-panel flex items-center justify-center gap-3 rounded-2xl border border-amber-400/35 px-4 py-2 shadow-xl">
        <span className="text-xs text-amber-100/90">对手已全部弃牌，是否亮出您的底牌？</span>
        <button
          type="button"
          onClick={() => {
            soundEngine.playCardFlip();
            onShowCards();
          }}
          className="gold-btn min-h-[40px] rounded-xl px-4 text-xs font-extrabold"
        >
          亮出底牌
        </button>
      </div>
    );
  }

  if (!isMyTurn) {
    return (
      <div className="flex items-center justify-between gap-3 rounded-2xl border border-white/10 bg-[#080d15]/85 px-3.5 py-2 backdrop-blur-md">
        <div className="flex items-center gap-2 text-xs text-slate-300">
          {snapshot.myEvaluatedHand ? (
            <>
              <span className="rounded-md bg-emerald-500/20 px-2 py-0.5 font-bold text-emerald-300 ring-1 ring-emerald-400/30">
                当前牌型
              </span>
              <span className="font-semibold text-amber-200">{snapshot.myEvaluatedHand.detailName}</span>
            </>
          ) : (
            <span className="text-slate-400">
              {snapshot.street === 'waiting'
                ? '等待开局中...'
                : mySeat.status === 'waiting_next_hand'
                  ? '已入座，将在下一手自动发牌'
                  : mySeat.status === 'folded'
                    ? '本局已弃牌，等待结算'
                    : mySeat.status === 'allin'
                      ? '已全下 ALL IN，等待发牌结算'
                      : '等待其他玩家行动...'}
            </span>
          )}
        </div>
        <button
          type="button"
          onClick={onOpenBuyChips}
          className="min-h-[36px] shrink-0 rounded-xl border border-amber-400/35 bg-amber-500/10 px-3 text-xs font-bold text-amber-200 hover:bg-amber-500/20"
        >
          + 补码
        </button>
      </div>
    );
  }

  const potBase = Math.max(snapshot.totalPot, snapshot.config.bigBlind * 2);
  const presetCandidates = [
    { label: '1/2 池', target: Math.round(snapshot.currentHighestBet + potBase * 0.5) },
    { label: '2/3 池', target: Math.round(snapshot.currentHighestBet + potBase * 0.67) },
    { label: '满池', target: Math.round(snapshot.currentHighestBet + potBase) },
  ].map((p) => ({
    ...p,
    target: Math.max(minRaiseTo, Math.min(maxTotal, p.target)),
  }));

  const isGoingAllInWithRaise = raiseTo >= maxTotal;

  const submitAction = (payload: PlayerActionPayload) => {
    soundEngine.unlock();
    if (payload.type === 'fold') soundEngine.playFold();
    else if (payload.type === 'check') soundEngine.playCheck();
    else if (payload.type === 'allin' || (payload.type === 'raise' && isGoingAllInWithRaise))
      soundEngine.playAllIn();
    else soundEngine.playChips(payload.type === 'raise' ? 4 : 2);
    onAction(payload);
  };

  const btnHeight = isCompactHeight ? 'min-h-[38px]' : 'min-h-[46px]';

  if (isCompactHeight) {
    return (
      <div className="glass-panel flex w-full items-center gap-2 rounded-xl border border-amber-400/40 px-2 py-1 shadow-[0_8px_30px_rgba(0,0,0,0.85)]">
        {/* Compact Action Buttons */}
        <div className="grid shrink-0 grid-cols-3 gap-1.5">
          <button
            type="button"
            onClick={() => submitAction({ type: 'fold' })}
            className="crimson-btn flex min-h-[36px] items-center justify-center gap-1 rounded-lg px-2.5 text-xs font-extrabold active:scale-95"
          >
            弃牌
          </button>

          {toCall === 0 ? (
            <button
              type="button"
              onClick={() => submitAction({ type: 'check' })}
              className="emerald-btn flex min-h-[36px] items-center justify-center rounded-lg px-2.5 text-xs font-extrabold active:scale-95"
            >
              过牌
            </button>
          ) : (
            <button
              type="button"
              onClick={() => submitAction({ type: 'call' })}
              className="emerald-btn flex min-h-[36px] items-center justify-center gap-1 rounded-lg px-2.5 text-xs font-extrabold active:scale-95"
            >
              <span>{mySeat.chips <= toCall ? '全下' : '跟'}</span>
              <span className="tabular-nums">{Math.min(mySeat.chips, toCall).toLocaleString()}</span>
            </button>
          )}

          {canRaise ? (
            <button
              type="button"
              onClick={() =>
                submitAction(
                  isGoingAllInWithRaise ? { type: 'allin' } : { type: 'raise', raiseTo },
                )
              }
              className="gold-btn flex min-h-[36px] items-center justify-center gap-1 rounded-lg px-2.5 text-xs font-black active:scale-95"
            >
              <span>{isGoingAllInWithRaise ? '全下' : snapshot.currentHighestBet === 0 ? '下注' : '加注'}</span>
              <span className="tabular-nums">{raiseTo.toLocaleString()}</span>
            </button>
          ) : (
            <button
              type="button"
              disabled={isRaiseLockedOut || mySeat.chips <= 0 || mySeat.chips <= toCall}
              onClick={() => submitAction({ type: 'allin' })}
              className="gold-btn flex min-h-[36px] items-center justify-center rounded-lg px-2.5 text-xs font-black disabled:opacity-35"
            >
              {isRaiseLockedOut ? '仅跟' : '全下'}
            </button>
          )}
        </div>

        {/* Inline Raise Presets + Slider */}
        {canRaise && (
          <div className="flex min-w-0 flex-1 items-center gap-1.5">
            {presetCandidates.map((preset) => (
              <button
                key={preset.label}
                type="button"
                onClick={() => {
                  soundEngine.playChips(1);
                  setRaiseTo(preset.target);
                }}
                className={`min-h-[32px] shrink-0 rounded-lg border px-1.5 text-[10px] font-bold transition ${
                  raiseTo === preset.target
                    ? 'border-amber-300 bg-amber-500/25 text-amber-100'
                    : 'border-white/12 bg-white/5 text-slate-200'
                }`}
              >
                {preset.label}
              </button>
            ))}
            <button
              type="button"
              onClick={() => {
                soundEngine.playChips(2);
                setRaiseTo(maxTotal);
              }}
              className={`min-h-[32px] shrink-0 rounded-lg border px-1.5 text-[10px] font-extrabold ${
                isGoingAllInWithRaise
                  ? 'border-rose-400 bg-rose-500/30 text-rose-100'
                  : 'border-rose-400/30 bg-rose-500/10 text-rose-200'
              }`}
            >
              全下
            </button>
            <input
              type="range"
              min={minRaiseTo}
              max={maxTotal}
              step={Math.max(1, snapshot.config.smallBlind)}
              value={raiseTo}
              onChange={(e) => setRaiseTo(Number(e.target.value))}
              className="poker-slider h-6 min-w-[70px] flex-1"
            />
          </div>
        )}
      </div>
    );
  }

  return (
    <div
      className={`glass-panel w-full rounded-2xl border border-amber-400/40 shadow-[0_10px_40px_rgba(0,0,0,0.8)] ${
        isPortrait ? 'p-2.5' : isCompactHeight ? 'px-2.5 py-1.5' : 'px-3 py-2'
      }`}
    >
      {/* Raise Slider & Quick Sizing Row */}
      {canRaise && (
        <div className={`${isCompactHeight ? 'mb-1.5' : 'mb-2'} flex flex-wrap items-center gap-1.5 sm:gap-2`}>
          <div className="flex items-center gap-1.5">
            {presetCandidates.map((preset) => (
              <button
                key={preset.label}
                type="button"
                onClick={() => {
                  soundEngine.playChips(1);
                  setRaiseTo(preset.target);
                }}
                className={`${isCompactHeight ? 'min-h-[30px] px-2' : 'min-h-[34px] px-2.5'} rounded-lg border text-[11px] font-bold transition ${
                  raiseTo === preset.target
                    ? 'border-amber-300 bg-amber-500/25 text-amber-100'
                    : 'border-white/12 bg-white/5 text-slate-200 hover:bg-white/10'
                }`}
              >
                {preset.label}
              </button>
            ))}
            <button
              type="button"
              onClick={() => {
                soundEngine.playChips(2);
                setRaiseTo(maxTotal);
              }}
              className={`${isCompactHeight ? 'min-h-[30px] px-2' : 'min-h-[34px] px-2.5'} rounded-lg border text-[11px] font-extrabold transition ${
                isGoingAllInWithRaise
                  ? 'border-rose-400 bg-rose-500/30 text-rose-100'
                  : 'border-rose-400/30 bg-rose-500/10 text-rose-200 hover:bg-rose-500/20'
              }`}
            >
              全下
            </button>
          </div>

          <div className="flex min-w-[140px] flex-1 items-center gap-2 px-1">
            <input
              type="range"
              min={minRaiseTo}
              max={maxTotal}
              step={Math.max(1, snapshot.config.smallBlind)}
              value={raiseTo}
              onChange={(e) => setRaiseTo(Number(e.target.value))}
              className="poker-slider h-6 w-full"
            />
            <span className="tabular-nums min-w-[56px] rounded-lg border border-amber-400/35 bg-black/50 px-2 py-0.5 text-center text-xs font-black text-amber-300">
              {raiseTo.toLocaleString()}
            </span>
          </div>
        </div>
      )}

      {/* Primary Action Buttons */}
      <div className="grid grid-cols-3 gap-2">
        <button
          type="button"
          onClick={() => submitAction({ type: 'fold' })}
          className={`crimson-btn flex ${btnHeight} items-center justify-center gap-1.5 rounded-xl text-sm font-extrabold tracking-wide transition active:scale-95`}
        >
          <ShieldAlert className="h-4 w-4" />
          弃牌
        </button>

        {toCall === 0 ? (
          <button
            type="button"
            onClick={() => submitAction({ type: 'check' })}
            className={`emerald-btn flex ${btnHeight} items-center justify-center gap-1.5 rounded-xl text-sm font-extrabold tracking-wide transition active:scale-95`}
          >
            <Hand className="h-4 w-4" />
            过牌
          </button>
        ) : (
          <button
            type="button"
            onClick={() => submitAction({ type: 'call' })}
            className={`emerald-btn flex ${btnHeight} flex-col items-center justify-center rounded-xl leading-tight transition active:scale-95`}
          >
            <span className="text-sm font-extrabold">
              {mySeat.chips <= toCall ? '全下跟注' : '跟注'}
            </span>
            <span className="tabular-nums text-[11px] font-bold text-emerald-100/90">
              {Math.min(mySeat.chips, toCall).toLocaleString()}
            </span>
          </button>
        )}

        {canRaise ? (
          <button
            type="button"
            onClick={() =>
              submitAction(
                isGoingAllInWithRaise ? { type: 'allin' } : { type: 'raise', raiseTo },
              )
            }
            className={`gold-btn flex ${btnHeight} flex-col items-center justify-center rounded-xl leading-tight transition active:scale-95`}
          >
            <span className="flex items-center gap-1 text-sm font-black">
              {isGoingAllInWithRaise ? (
                <>
                  <Flame className="h-4 w-4" /> 全下 ALL IN
                </>
              ) : (
                <>
                  <TrendingUp className="h-4 w-4" /> {snapshot.currentHighestBet === 0 ? '下注至' : '加注至'}
                </>
              )}
            </span>
            <span className="tabular-nums text-[11px] font-extrabold opacity-90">
              {raiseTo.toLocaleString()}
            </span>
          </button>
        ) : (
          <button
            type="button"
            disabled={isRaiseLockedOut || mySeat.chips <= 0 || mySeat.chips <= toCall}
            onClick={() => submitAction({ type: 'allin' })}
            className={`gold-btn flex ${btnHeight} items-center justify-center gap-1 rounded-xl text-xs font-black disabled:opacity-35 sm:text-sm`}
          >
            <Flame className="h-4 w-4" /> {isRaiseLockedOut ? '不可再加注' : '全下'}
          </button>
        )}
      </div>
    </div>
  );
}
