import type { PlayerActionPayload, RoomSnapshot, ServerInfoResponse } from '@poker/shared';
import { Armchair, Menu, Volume2, VolumeX } from 'lucide-react';
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { soundEngine } from '../../audio/soundEngine.js';
import { dealOrder, isDramatic, useTableDirector } from '../../fx/director.js';
import { fx3d } from '../../fx/fx3d.js';
import { manga } from '../../fx/manga/bus.js';
import { MangaLayer } from '../../fx/manga/MangaLayer.js';
import { A, anchorRef } from '../../utils/anchors.js';
import { updateSettings, useSettings } from '../../utils/settings.js';
import { BuyChipsSheet } from '../BuyChipsSheet.js';
import { ActionDock } from './ActionDock.js';
import { computeGeo, modeFor } from './layout.js';
import { type MenuTab, MenuSheet } from './MenuSheet.js';
import { SeatPod } from './SeatPod.js';
import { TableCenter } from './TableCenter.js';
import { TableChips } from './TableChips.js';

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

function useSize<T extends HTMLElement>() {
  const ref = useRef<T | null>(null);
  const [size, setSize] = useState({ w: 0, h: 0 });
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const ro = new ResizeObserver(([e]) => {
      const r = e.contentRect;
      setSize({ w: Math.round(r.width), h: Math.round(r.height) });
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, size] as const;
}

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
  const settings = useSettings();
  const [stageRef, stage] = useSize<HTMLDivElement>();
  const rootRef = useRef<HTMLDivElement | null>(null);
  const fxHostRef = useRef<HTMLDivElement | null>(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const [menuTab, setMenuTab] = useState<MenuTab>('invite');
  const [buyOpen, setBuyOpen] = useState(false);
  const [sitSeat, setSitSeat] = useState<number | null>(null);
  const [nextHandIn, setNextHandIn] = useState<number | null>(null);
  const [danger, setDanger] = useState(false);
  const firstHandRef = useRef(snapshot.handNumber);

  useTableDirector(snapshot);

  // 3D effects host
  useEffect(() => {
    if (!fxHostRef.current) return;
    return fx3d.mount(fxHostRef.current);
  }, []);
  useEffect(() => fx3d.setQuality(settings.fx), [settings.fx]);

  // Screen shake
  useEffect(
    () =>
      manga.onShake((strength) => {
        const el = rootRef.current;
        if (!el) return;
        el.classList.remove('shake-s', 'shake-l');
        void el.offsetWidth;
        el.classList.add(strength === 'l' ? 'shake-l' : 'shake-s');
      }),
    [],
  );

  const mySeat = snapshot.mySeatIndex !== null ? snapshot.seats[snapshot.mySeatIndex] : null;
  const isMyTurn = snapshot.mySeatIndex !== null && snapshot.actingSeat === snapshot.mySeatIndex;
  const isHost = snapshot.myPlayerId === snapshot.hostId;

  // Last-seconds ticks & vignette
  useEffect(() => {
    setDanger(false);
    if (!isMyTurn || !snapshot.turnDeadline) return;
    let last = -1;
    const iv = setInterval(() => {
      const secs = Math.ceil((snapshot.turnDeadline! - Date.now()) / 1000);
      setDanger(secs <= 5 && secs > 0);
      if (secs > 0 && secs <= 5 && secs !== last) {
        last = secs;
        soundEngine.playTick();
      }
    }, 200);
    return () => clearInterval(iv);
  }, [isMyTurn, snapshot.turnDeadline]);

  useEffect(() => {
    if (!snapshot.nextHandAt || snapshot.street !== 'showdown') {
      setNextHandIn(null);
      return;
    }
    const tick = () => setNextHandIn(Math.max(0, Math.ceil((snapshot.nextHandAt! - Date.now()) / 1000)));
    tick();
    const t = setInterval(tick, 250);
    return () => clearInterval(t);
  }, [snapshot.nextHandAt, snapshot.street]);

  const winners = useMemo(() => {
    const m = new Map<string, number>();
    for (const pot of snapshot.showdownResults ?? []) for (const w of pot.winners) m.set(w.playerId, (m.get(w.playerId) ?? 0) + w.amount);
    return m;
  }, [snapshot.showdownResults]);

  const winningCardIds = useMemo(() => {
    const ids = new Set<string>();
    if (snapshot.street === 'showdown') {
      for (const pot of snapshot.showdownResults ?? []) for (const w of pot.winners) for (const id of w.hand?.bestFiveIds ?? []) ids.add(id);
    }
    return ids;
  }, [snapshot.street, snapshot.showdownResults]);

  const total = snapshot.config.maxPlayers;
  const anchor = snapshot.mySeatIndex ?? 0;
  const visualOf = (seat: number) => (((seat - anchor) % total) + total) % total;
  const mode = modeFor(window.innerWidth, window.innerHeight);
  const geo = useMemo(() => computeGeo(stage.w || 1, stage.h || 1, mode, total), [stage.w, stage.h, mode, total]);

  const freshHand = snapshot.handNumber !== firstHandRef.current;
  const order = useMemo(() => dealOrder(snapshot), [snapshot]);
  const readyCount = snapshot.seats.filter((s) => s && s.chips + s.pendingRebuy > 0).length;
  const dramatic = isDramatic(snapshot);
  const pad = Math.max(8, geo.ry * 0.08);

  const dockH = mode === 'compact' ? 62 : mode === 'portrait' ? 88 : 84;

  return (
    <div
      ref={rootRef}
      className="scene-bg relative flex h-[100dvh] w-full flex-col overflow-hidden"
      style={{ paddingTop: 'var(--safe-top)', paddingLeft: 'var(--safe-left)', paddingRight: 'var(--safe-right)' }}
      onPointerDown={() => soundEngine.unlock()}
    >
      <div className="halftone halftone-fade pointer-events-none absolute inset-0 text-violet/25" />
      <div ref={fxHostRef} className="pointer-events-none fixed inset-0 z-50" />
      <MangaLayer />
      {danger && <div className="danger-vignette pointer-events-none fixed inset-0 z-40" />}

      {/* HUD */}
      <header className="relative z-30 flex shrink-0 items-center justify-between gap-2 px-3 pt-2 sm:px-5">
        <div className="flex items-center gap-2">
          <button
            type="button"
            aria-label="菜单"
            onClick={() => {
              setMenuTab('ledger');
              setMenuOpen(true);
            }}
            className="btn btn-ghost btn-icon"
          >
            <Menu className="h-5 w-5" />
          </button>
          <button
            type="button"
            onClick={() => {
              setMenuTab('invite');
              setMenuOpen(true);
            }}
            className="hud-chip"
          >
            <span className="font-cn text-[13px] text-mute">房</span>
            <span className="num text-[17px] tracking-[0.18em] text-gold">{snapshot.roomCode}</span>
          </button>
        </div>
        <div className="flex items-center gap-2">
          <div className="hud-chip">
            <span className="num text-[16px] text-bone">
              {snapshot.config.smallBlind}/{snapshot.config.bigBlind}
            </span>
            {snapshot.config.ante > 0 && <span className="num text-[13px] text-mute">A{snapshot.config.ante}</span>}
            {snapshot.handNumber > 0 && <span className="num text-[13px] text-mute">#{snapshot.handNumber}</span>}
          </div>
          <button
            type="button"
            aria-label="音效"
            onClick={() => updateSettings({ sound: !settings.sound })}
            className="btn btn-ghost btn-icon"
          >
            {settings.sound ? <Volume2 className="h-5 w-5 text-gold" /> : <VolumeX className="h-5 w-5 text-blood" />}
          </button>
        </div>
      </header>

      {/* Stage */}
      <main ref={stageRef} className="relative min-h-0 flex-1">
        {stage.w > 0 && (
          <>
            <div
              ref={anchorRef(A.stage)}
              className="table-rail absolute rounded-[9999px]"
              style={{
                left: geo.cx - geo.rx - pad,
                top: geo.cy - geo.ry - pad,
                width: (geo.rx + pad) * 2,
                height: (geo.ry + pad) * 2,
                padding: pad,
              }}
            >
              <div className="table-felt relative h-full w-full rounded-[9999px]">
                {mode !== 'compact' && (
                  <div
                    className="num pointer-events-none absolute inset-x-0 text-center tracking-[0.5em] text-gold/20"
                    style={{ top: '13%', fontSize: Math.max(10, geo.ry * 0.07) }}
                  >
                    ROYAL GRAND LISBOA
                  </div>
                )}
              </div>
            </div>

            <TableChips snapshot={snapshot} geo={geo} visualOf={visualOf} />

            <TableCenter
              snapshot={snapshot}
              geo={geo}
              fourColor={settings.fourColor}
              winningCardIds={winningCardIds}
              dramatic={dramatic}
              nextHandIn={nextHandIn}
              isHost={isHost}
              readyCount={readyCount}
              onStart={() => {
                soundEngine.unlock();
                onStartGame();
              }}
            />

            {snapshot.seats.map((player, seat) => {
              const v = visualOf(seat);
              const g = geo.seats[v];
              if (!g) return null;
              const hero = seat === snapshot.mySeatIndex;
              const dealPos = freshHand && snapshot.street !== 'waiting' ? order.indexOf(seat) : -1;
              return (
                <div
                  key={seat}
                  className={`absolute ${hero ? 'z-30' : 'z-20'}`}
                  style={{ left: g.x, top: g.y, transform: 'translate(-50%, -50%)' }}
                >
                  <SeatPod
                    seatIndex={seat}
                    player={player}
                    hero={hero}
                    mode={mode}
                    avatar={hero ? Math.round(geo.avatar * 1.08) : geo.avatar}
                    cardW={hero ? geo.heroCardW : geo.oppCardW}
                    street={snapshot.street}
                    handNumber={snapshot.handNumber}
                    acting={snapshot.actingSeat === seat}
                    turnDeadline={snapshot.turnDeadline}
                    turnDurationMs={snapshot.turnDurationMs}
                    winner={Boolean(player && winners.has(player.id))}
                    winAmount={player ? (winners.get(player.id) ?? 0) : 0}
                    winningCardIds={winningCardIds}
                    fourColor={settings.fourColor}
                    dealPos={dealPos >= 0 ? dealPos : null}
                    dealCount={order.length}
                    canSit={snapshot.mySeatIndex === null}
                    onSit={setSitSeat}
                    onHeroStackClick={hero ? () => setBuyOpen(true) : undefined}
                    handLabel={hero ? (snapshot.myEvaluatedHand?.categoryName ?? null) : null}
                    revealBelow={!hero && Math.sin((g.a * Math.PI) / 180) < -0.35}
                  />
                </div>
              );
            })}
          </>
        )}
      </main>

      {/* Dock */}
      <footer
        className="relative z-40 flex shrink-0 items-center px-3 sm:px-6"
        style={{ height: dockH, paddingBottom: 'var(--safe-bottom)', boxSizing: 'content-box' }}
      >
        <div className="w-full">
          {mySeat ? (
            <ActionDock
              snapshot={snapshot}
              mySeat={mySeat}
              isMyTurn={isMyTurn}
              mode={mode}
              onAction={onAction}
              onShowCards={onShowCards}
              onBuy={() => setBuyOpen(true)}
            />
          ) : (
            <div className="flex items-center justify-center gap-2 font-cn text-[16px] text-mute">
              <Armchair className="h-5 w-5 text-gold" /> 点击 <span className="text-gold">+</span> 入座
            </div>
          )}
        </div>
      </footer>

      <MenuSheet
        open={menuOpen}
        tab={menuTab}
        onTab={setMenuTab}
        onClose={() => setMenuOpen(false)}
        snapshot={snapshot}
        serverInfo={serverInfo}
        seated={Boolean(mySeat)}
        onBuy={() => {
          setMenuOpen(false);
          setBuyOpen(true);
        }}
        onStand={() => {
          setMenuOpen(false);
          onStandUp();
        }}
        onLeave={onLeaveRoom}
      />

      <BuyChipsSheet
        open={buyOpen && Boolean(mySeat)}
        title="补充筹码"
        confirmLabel="购买"
        initialChips={snapshot.config.initialChips}
        bigBlind={snapshot.config.bigBlind}
        currentChips={mySeat?.chips ?? 0}
        pendingRebuy={mySeat?.pendingRebuy ?? 0}
        onClose={() => setBuyOpen(false)}
        onConfirm={onBuyChips}
      />

      <BuyChipsSheet
        open={sitSeat !== null}
        title={`入座 ${sitSeat !== null ? sitSeat + 1 : ''} 号`}
        confirmLabel="入座"
        initialChips={snapshot.config.initialChips}
        bigBlind={snapshot.config.bigBlind}
        onClose={() => setSitSeat(null)}
        onConfirm={(amount) => {
          if (sitSeat !== null) onSitDown(sitSeat, amount);
          setSitSeat(null);
        }}
      />
    </div>
  );
}
