import type { PlayerActionPayload, RoomSnapshot, ServerInfoResponse } from '@poker/shared';
import { Armchair, Menu, Volume2, VolumeX } from 'lucide-react';
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { ambience } from '../../audio/sfxKit.js';
import { CasinoHall } from './CasinoHall.js';
import { DEALER_ID, voice } from '../../audio/voice.js';
import { soundEngine } from '../../audio/soundEngine.js';
import { dealOrder, isDramatic, useTableDirector } from '../../fx/director.js';
import { cutIn, dealer } from '../../fx/bridge.js';
import { DealerStage } from '../../fx/heroesBinding.js';
import { fx3d } from '../../fx/fx3d.js';
import { manga } from '../../fx/manga/bus.js';
import { MangaLayer } from '../../fx/manga/MangaLayer.js';
import { A, anchorRef } from '../../utils/anchors.js';
import { updateSettings, useSettings } from '../../utils/settings.js';
import { type BotPick, loadBotPick, saveBotPick } from '../../utils/botPrefs.js';
import { BotSheet } from '../BotSheet.js';
import { BuyChipsSheet } from '../BuyChipsSheet.js';
import { ActionDock, dockHeight } from './ActionDock.js';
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
  onSetCharacter: (id: number) => void;
  onAddBot: (seatIndex: number | undefined, pick: BotPick) => void;
  onRemoveBot: (playerId: string) => void;
  onConfigureBot: (playerId: string, pick: BotPick) => void;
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
  onSetCharacter,
  onAddBot,
  onRemoveBot,
  onConfigureBot,
}: PokerTableViewProps) {
  const settings = useSettings();
  const [stageRef, stage] = useSize<HTMLDivElement>();
  const rootRef = useRef<HTMLDivElement | null>(null);
  const fxHostRef = useRef<HTMLDivElement | null>(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const [menuTab, setMenuTab] = useState<MenuTab>('invite');
  const [buyOpen, setBuyOpen] = useState(false);
  const [sitSeat, setSitSeat] = useState<number | null>(null);
  const [botSheet, setBotSheet] = useState<{ mode: 'add'; seat?: number } | { mode: 'edit'; playerId: string } | null>(null);
  const [nextHandIn, setNextHandIn] = useState<number | null>(null);
  const [danger, setDanger] = useState(false);
  const firstHandRef = useRef(snapshot.handNumber);

  useTableDirector(snapshot);

  // Casino room tone while seated at the table; the dealer greets you
  useEffect(() => {
    ambience.start();
    voice.play(DEALER_ID, 'welcome', { delay: 1400 });
    return () => {
      ambience.stop();
      voice.stopAll();
    };
  }, []);
  const castKey = snapshot.seats.map((q) => (q ? q.characterId : '-')).join(',');
  useEffect(() => {
    const cast = [DEALER_ID, ...new Set(snapshot.seats.flatMap((q) => (q ? [q.characterId] : [])))];
    voice.preload(cast);
    // build + compile the cut-in rigs in idle time so the first cut-in doesn't hitch
    cutIn.prewarm(cast);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [castKey]);
  useEffect(() => () => cutIn.release(), []);

  // 3D effects host
  useEffect(() => {
    if (!fxHostRef.current) return;
    return fx3d.mount(fxHostRef.current);
  }, []);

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
        if (secs === 5) {
          dealer.act('hurry');
          voice.play(DEALER_ID, 'hurry', { chance: 0.7, interrupt: false });
        }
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

  const splitWinners = useMemo(() => {
    const s = new Set<string>();
    for (const pot of snapshot.showdownResults ?? []) {
      if (pot.winners.length > 1) for (const w of pot.winners) s.add(w.playerId);
    }
    return s;
  }, [snapshot.showdownResults]);

  const winningCardIds = useMemo(() => {
    const ids = new Set<string>();
    if (snapshot.street === 'showdown') {
      const pots = snapshot.showdownResults ?? [];
      let heroWonPot = false;
      for (const pot of pots) {
        for (const w of pot.winners) {
          if (w.playerId === snapshot.myPlayerId && w.hand?.bestFiveIds?.length) {
            heroWonPot = true;
            for (const id of w.hand.bestFiveIds) ids.add(id);
          }
        }
      }
      if (!heroWonPot && pots.length > 0) {
        for (const w of pots[0].winners) {
          for (const id of w.hand?.bestFiveIds ?? []) ids.add(id);
        }
      }
    }
    return ids;
  }, [snapshot.street, snapshot.showdownResults, snapshot.myPlayerId]);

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

  const dockH = dockHeight(mode);

  const editingBot =
    botSheet?.mode === 'edit' ? snapshot.seats.find((s) => s?.id === botSheet.playerId && s.isBot) ?? null : null;
  const openAddBot = (seat?: number) => setBotSheet({ mode: 'add', seat });
  const openEditBot = (playerId: string) => setBotSheet({ mode: 'edit', playerId });

  return (
    <div
      ref={rootRef}
      className="room-bg relative flex h-[100dvh] w-full flex-col overflow-hidden"
      style={{ paddingTop: 'var(--safe-top)', paddingLeft: 'var(--safe-left)', paddingRight: 'var(--safe-right)' }}
      onPointerDown={() => soundEngine.unlock()}
    >
      <Ambience />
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
            {/* Dealer stands behind the top rail; the rail (drawn next) hides her waist */}
            <div
              className="pointer-events-none absolute"
              style={{
                left: geo.dealer.x - geo.dealer.w / 2,
                top: geo.dealer.y,
                width: geo.dealer.w,
                height: geo.dealer.h,
              }}
            >
              <DealerSlot width={geo.dealer.w} height={geo.dealer.h} />
            </div>
            <div
              ref={anchorRef(A.stage)}
              className={`table-rail absolute rounded-[9999px] ${isMyTurn ? 'turn-glow' : ''}`}
              style={{
                left: geo.cx - geo.rx - pad,
                top: geo.cy - geo.ry - pad,
                width: (geo.rx + pad) * 2,
                height: (geo.ry + pad) * 2,
                padding: pad,
              }}
            >
              <div className="rail-stitch" />
              <div className="table-felt relative h-full w-full overflow-hidden rounded-[9999px]">
                <div className="lamp pointer-events-none absolute inset-0" />
                <FeltEmblem width={Math.min(geo.rx * 1.7, geo.ry * 3.6)} mode={mode} />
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
              onAddBot={() => openAddBot()}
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
                    splitWinner={Boolean(player && splitWinners.has(player.id))}
                    winAmount={player ? (winners.get(player.id) ?? 0) : 0}
                    winningCardIds={winningCardIds}
                    fourColor={settings.fourColor}
                    dealPos={dealPos >= 0 ? dealPos : null}
                    dealCount={order.length}
                    canSit={snapshot.mySeatIndex === null}
                    onSit={setSitSeat}
                    onAddBot={isHost && snapshot.mySeatIndex !== null ? openAddBot : undefined}
                    onEditBot={isHost ? openEditBot : undefined}
                    onHeroStackClick={hero ? () => setBuyOpen(true) : undefined}
                    handLabel={
                      hero
                        ? (snapshot.myEvaluatedHand?.detailName ?? snapshot.myEvaluatedHand?.categoryName ?? null)
                        : null
                    }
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
        className="relative z-40 flex shrink-0 items-stretch px-3 pb-2 sm:px-6"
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
        characterId={
          mySeat?.characterId ?? snapshot.spectators.find((p) => p.id === snapshot.myPlayerId)?.characterId ?? 0
        }
        onSetCharacter={onSetCharacter}
        isHost={isHost}
        onAddBot={() => {
          setMenuOpen(false);
          openAddBot();
        }}
        onEditBot={(id) => {
          setMenuOpen(false);
          openEditBot(id);
        }}
        onRemoveBot={onRemoveBot}
      />

      <BotSheet
        open={botSheet !== null && (botSheet.mode === 'add' || editingBot !== null)}
        title={
          editingBot
            ? `调整 ${editingBot.name}`
            : botSheet?.mode === 'add' && botSheet.seat !== undefined
              ? `添加机器人 · ${botSheet.seat + 1} 号位`
              : '添加机器人'
        }
        confirmLabel={editingBot ? '保存' : '入座'}
        initial={editingBot?.bot ? { level: editingBot.bot.level, style: editingBot.bot.style } : loadBotPick()}
        onClose={() => setBotSheet(null)}
        onConfirm={(pick) => {
          if (editingBot) {
            onConfigureBot(editingBot.id, pick);
          } else if (botSheet?.mode === 'add') {
            saveBotPick(pick);
            onAddBot(botSheet.seat, pick);
          }
        }}
        onRemove={editingBot ? () => onRemoveBot(editingBot.id) : undefined}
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

const BOKEH = [
  { l: '6%', t: '12%', s: 120, c: '#ff2fd0', o: 0.22, d: 13 },
  { l: '88%', t: '8%', s: 160, c: '#29e6ff', o: 0.16, d: 17 },
  { l: '78%', t: '78%', s: 140, c: '#f6c544', o: 0.18, d: 15 },
  { l: '14%', t: '70%', s: 180, c: '#8a3cff', o: 0.22, d: 19 },
  { l: '50%', t: '-6%', s: 260, c: '#ffd8a0', o: 0.12, d: 21 },
];
const MOTES = Array.from({ length: 14 }, (_, i) => ({
  l: `${12 + ((i * 53) % 76)}%`,
  t: `${30 + ((i * 37) % 50)}%`,
  d: `${7 + (i % 5) * 1.6}s`,
  delay: `${-(i * 0.9)}s`,
  dx: `${((i % 3) - 1) * 26}px`,
}));

/** Casino room: the Macau hall backdrop, blurred bokeh lights, lamp haze and drifting dust. */
function Ambience() {
  return (
    <div className="pointer-events-none absolute inset-0 overflow-hidden">
      <CasinoHall />
      {BOKEH.map((b, i) => (
        <div
          key={i}
          className="bokeh"
          style={
            {
              left: b.l,
              top: b.t,
              width: b.s,
              height: b.s,
              background: `radial-gradient(circle closest-side, ${b.c} 0%, ${b.c} 35%, transparent 100%)`,
              '--o': b.o,
              '--d': `${b.d}s`,
              '--dx': `${(i % 2 ? -1 : 1) * 30}px`,
            } as React.CSSProperties
          }
        />
      ))}
      <div className="lamp absolute inset-x-0 top-0 h-[70%]" />
      {MOTES.map((m, i) => (
        <span
          key={i}
          className="mote"
          style={{ left: m.l, top: m.t, '--d': m.d, '--delay': m.delay, '--dx': m.dx } as React.CSSProperties}
        />
      ))}
      <div className="halftone halftone-fade absolute inset-0 text-crimson/20" />
    </div>
  );
}

/** Faint gold crest printed into the felt under the board. */
function FeltEmblem({ width, mode }: { width: number; mode: string }) {
  return (
    <div className="pointer-events-none absolute inset-0 flex items-center justify-center opacity-[0.13]">
      <svg width={width} height={width / 2.2} viewBox="0 0 440 200" fill="none">
        <ellipse cx="220" cy="100" rx="210" ry="92" stroke="#f6c544" strokeWidth="3" />
        <ellipse cx="220" cy="100" rx="196" ry="80" stroke="#f6c544" strokeWidth="1.2" strokeDasharray="4 6" />
        {mode !== 'compact' && (
          <>
            <text x="220" y="40" textAnchor="middle" fontFamily="Anton, sans-serif" fontSize="16" letterSpacing="9" fill="#f6c544">
              ROYAL GRAND LISBOA
            </text>
            <text x="220" y="176" textAnchor="middle" fontFamily="Anton, sans-serif" fontSize="13" letterSpacing="12" fill="#f6c544">
              HOLD&apos;EM · SINCE 2026
            </text>
          </>
        )}
      </svg>
    </div>
  );
}

/** The house dealer, standing in a warm spotlight behind the top rail. */
function DealerSlot({ width, height }: { width: number; height: number }) {
  return (
    <>
      <div
        className="absolute inset-0"
        style={{
          background: `radial-gradient(${width * 0.5}px ${height * 0.6}px at 50% 60%, rgba(255,214,150,.18), transparent 70%)`,
        }}
      />
      <DealerStage width={width} height={height} className="absolute inset-0" />
    </>
  );
}
