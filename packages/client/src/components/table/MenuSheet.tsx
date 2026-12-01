import type { RoomSnapshot, ServerInfoResponse } from '@poker/shared';
import { Armchair, Bot, BotPlus, Check, Coins, Copy, LogOut, X } from 'lucide-react';
import QRCode from 'qrcode';
import { useEffect, useState } from 'react';
import { botLevelLabel, botStyleLabel } from '@poker/shared';
import { LEVEL_TONE } from '../../utils/botPrefs.js';
import { fmt } from '../../utils/format.js';
import { type FxPref, clearDemotion, useFxTier } from '../../utils/perf.js';
import { updateSettings, useSettings } from '../../utils/settings.js';
import { FighterSelect } from '../FighterSelect.js';
import { Avatar } from '../ui/Avatar.js';
import { Segmented } from '../ui/Segmented.js';
import { Sheet } from '../ui/Sheet.js';

export type MenuTab = 'invite' | 'ledger' | 'fighter' | 'log' | 'settings';

interface MenuSheetProps {
  open: boolean;
  tab: MenuTab;
  onTab: (t: MenuTab) => void;
  onClose: () => void;
  snapshot: RoomSnapshot;
  serverInfo: ServerInfoResponse | null;
  seated: boolean;
  onBuy: () => void;
  onStand: () => void;
  onLeave: () => void;
  characterId: number;
  onSetCharacter: (id: number) => void;
  isHost: boolean;
  onAddBot: () => void;
  onEditBot: (playerId: string) => void;
  onRemoveBot: (playerId: string) => void;
}

const TABS: Array<{ id: MenuTab; label: string }> = [
  { id: 'invite', label: '邀请' },
  { id: 'ledger', label: '战绩' },
  { id: 'fighter', label: '角色' },
  { id: 'log', label: '记录' },
  { id: 'settings', label: '设置' },
];

export function MenuSheet(props: MenuSheetProps) {
  const { open, tab, onTab, onClose, snapshot, serverInfo, seated, onBuy, onStand, onLeave, characterId, onSetCharacter, isHost, onAddBot, onEditBot, onRemoveBot } =
    props;
  return (
    <Sheet open={open} onClose={onClose} variant="side" title={<span className="num tracking-widest">#{snapshot.roomCode}</span>}>
      <div className="seg mb-4">
        {TABS.map((t) => (
          <button key={t.id} type="button" aria-pressed={tab === t.id} onClick={() => onTab(t.id)}>
            <span className="font-cn">{t.label}</span>
          </button>
        ))}
      </div>

      <div className="min-h-[300px]">
        {tab === 'invite' && <InviteTab snapshot={snapshot} serverInfo={serverInfo} />}
        {tab === 'ledger' && <LedgerTab snapshot={snapshot} isHost={isHost} onAddBot={onAddBot} onEditBot={onEditBot} onRemoveBot={onRemoveBot} />}
        {tab === 'fighter' && <FighterSelect value={characterId} onChange={onSetCharacter} stageHeight={300} />}
        {tab === 'log' && <LogTab snapshot={snapshot} />}
        {tab === 'settings' && <SettingsTab />}
      </div>

      <div className="mt-5 grid grid-cols-3 gap-2">
        <button type="button" disabled={!seated} onClick={onBuy} className="btn btn-jade h-12 text-[15px]">
          <Coins className="h-4 w-4" /> 补码
        </button>
        <button type="button" disabled={!seated} onClick={onStand} className="btn btn-ghost h-12 text-[15px]">
          <Armchair className="h-4 w-4" /> 站起
        </button>
        <button type="button" onClick={onLeave} className="btn btn-blood h-12 text-[15px]">
          <LogOut className="h-4 w-4" /> 离开
        </button>
      </div>
    </Sheet>
  );
}

function InviteTab({ snapshot, serverInfo }: { snapshot: RoomSnapshot; serverInfo: ServerInfoResponse | null }) {
  const [qr, setQr] = useState('');
  const [copied, setCopied] = useState<string | null>(null);
  const base = serverInfo?.primaryUrl || window.location.origin;
  const url = `${base}?room=${snapshot.roomCode}`;

  useEffect(() => {
    QRCode.toDataURL(url, { width: 320, margin: 1, color: { dark: '#0b0712', light: '#fffaf0' } })
      .then(setQr)
      .catch(() => {});
  }, [url]);

  const copy = async (text: string, k: string) => {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(k);
      setTimeout(() => setCopied(null), 1400);
    } catch {
      // clipboard unavailable on plain-http LAN origins
    }
  };

  return (
    <div className="flex flex-col items-center">
      <div className="rounded-2xl border-[3px] border-ink bg-[#fffaf0] p-2 shadow-[6px_6px_0_#000]">
        {qr ? <img src={qr} alt="" className="h-52 w-52" /> : <div className="h-52 w-52" />}
      </div>
      <button
        type="button"
        onClick={() => copy(snapshot.roomCode, 'code')}
        className="mt-5 flex items-center gap-3 rounded-xl border-2 border-ink bg-black/50 px-5 py-2"
      >
        <span className="num text-4xl tracking-[0.25em] text-gold">{snapshot.roomCode}</span>
        {copied === 'code' ? <Check className="h-5 w-5 text-jade" /> : <Copy className="h-5 w-5 text-mute" />}
      </button>
      <button type="button" onClick={() => copy(url, 'url')} className="mt-3 flex max-w-full items-center gap-2 text-[13px] text-mute">
        <span className="truncate">{url.replace(/^https?:\/\//, '')}</span>
        {copied === 'url' ? <Check className="h-4 w-4 shrink-0 text-jade" /> : <Copy className="h-4 w-4 shrink-0" />}
      </button>
    </div>
  );
}

function LedgerTab({
  snapshot,
  isHost,
  onAddBot,
  onEditBot,
  onRemoveBot,
}: {
  snapshot: RoomSnapshot;
  isHost: boolean;
  onAddBot: () => void;
  onEditBot: (playerId: string) => void;
  onRemoveBot: (playerId: string) => void;
}) {
  const hasEmptySeat = snapshot.seats.some((s) => s === null);
  const rows = snapshot.seats
    .filter((s): s is NonNullable<typeof s> => s !== null)
    .map((p) => ({ p, net: p.chips + p.pendingRebuy - p.totalBuyIn }))
    .sort((a, b) => b.net - a.net);
  return (
    <div className="space-y-2">
      <div className="mb-1 flex justify-between px-1 font-cn text-[13px] text-mute">
        <span>第 {snapshot.handNumber} 手</span>
        <span className="num">
          {snapshot.config.smallBlind}/{snapshot.config.bigBlind}
          {snapshot.config.ante > 0 ? ` · A${snapshot.config.ante}` : ''}
        </span>
      </div>
      {rows.map(({ p, net }, i) => (
        <div key={p.id} className="flex items-center gap-3 rounded-xl border-2 border-ink bg-black/35 px-3 py-2">
          <span className={`num w-5 text-center text-lg ${i === 0 && net > 0 ? 'text-gold' : 'text-mute'}`}>{i + 1}</span>
          <Avatar id={p.avatarId} size={34} />
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-1.5 truncate text-[14px] font-semibold">
              <span className="truncate">{p.name}</span>
              {p.isBot && (
                <button
                  type="button"
                  disabled={!isHost}
                  onClick={() => onEditBot(p.id)}
                  className={`flex shrink-0 items-center gap-1 rounded-full border border-ink px-1.5 py-[1px] text-[11px] leading-tight ${
                    LEVEL_TONE[p.bot?.level ?? 'normal']
                  }`}
                  aria-label={isHost ? `调整机器人 ${p.name}` : '机器人'}
                >
                  <Bot className="h-3 w-3" />
                  {p.bot ? `${botLevelLabel(p.bot.level)}·${botStyleLabel(p.bot.style)}` : 'AI'}
                </button>
              )}
            </div>
            <div className="num text-[12px] text-mute">
              {fmt(p.totalBuyIn)} → {fmt(p.chips + p.pendingRebuy)}
            </div>
          </div>
          <span className={`num text-xl ${net > 0 ? 'text-jade' : net < 0 ? 'text-blood' : 'text-mute'}`}>
            {net > 0 ? '+' : ''}
            {fmt(net)}
          </span>
          {isHost && p.isBot && (
            <button
              type="button"
              onClick={() => onRemoveBot(p.id)}
              className="btn btn-ghost btn-icon h-8 w-8 shrink-0 p-0"
              aria-label={`移除机器人 ${p.name}`}
              title="移除机器人"
            >
              <X className="h-4 w-4" />
            </button>
          )}
        </div>
      ))}
      {isHost && hasEmptySeat && (
        <button
          type="button"
          onClick={onAddBot}
          className="flex w-full items-center justify-center gap-2 rounded-xl border-2 border-dashed border-cyan/40 py-2.5 font-cn text-[15px] text-cyan/80 transition hover:border-cyan hover:text-cyan"
        >
          <BotPlus className="h-4 w-4" /> 添加机器人
        </button>
      )}
      {snapshot.spectators.length > 0 && (
        <div className="flex flex-wrap items-center gap-2 pt-2">
          {snapshot.spectators.map((s) => (
            <div key={s.id} className="flex items-center gap-1.5 rounded-full bg-white/5 py-1 pr-3 pl-1 text-[12px] text-mute">
              <Avatar id={s.avatarId} size={22} />
              {s.name}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

function LogTab({ snapshot }: { snapshot: RoomSnapshot }) {
  const tone: Record<string, string> = {
    win: 'text-gold',
    danger: 'text-blood',
    gold: 'text-cyan',
    normal: 'text-bone/75',
  };
  return (
    <div className="space-y-1">
      {[...snapshot.actionLog].reverse().map((e) => (
        <div key={e.id} className={`rounded-lg bg-white/[0.03] px-3 py-1.5 text-[13px] ${tone[e.tone ?? 'normal']}`}>
          {e.text}
        </div>
      ))}
    </div>
  );
}

function SettingsTab() {
  const s = useSettings();
  const tier = useFxTier();
  const row = (label: string, on: boolean, toggle: () => void) => (
    <button
      type="button"
      onClick={toggle}
      className="flex w-full items-center justify-between rounded-xl border-2 border-ink bg-black/35 px-4 py-3"
    >
      <span className="font-cn text-[17px]">{label}</span>
      <span className={`relative h-7 w-12 rounded-full border-2 border-ink transition ${on ? 'bg-gold' : 'bg-white/10'}`}>
        <span
          className={`absolute top-0.5 h-5 w-5 rounded-full border-2 border-ink bg-white transition-all ${on ? 'left-[22px]' : 'left-0.5'}`}
        />
      </span>
    </button>
  );
  return (
    <div className="space-y-2">
      {row('音效', s.sound, () => updateSettings({ sound: !s.sound }))}
      {row('角色语音', s.voice, () => updateSettings({ voice: !s.voice }))}
      {row('震动', s.haptics, () => updateSettings({ haptics: !s.haptics }))}
      {row('四色牌', s.fourColor, () => updateSettings({ fourColor: !s.fourColor }))}
      <div className="rounded-xl border-2 border-ink bg-black/35 px-4 py-3">
        <div className="mb-2 flex items-baseline justify-between">
          <span className="font-cn text-[17px]">画质</span>
          <span className="text-[12px] text-mute">{s.fx === 'auto' ? `当前：${tier === 'high' ? '高' : '省电'}` : '低配手机或发热时选省电'}</span>
        </div>
        <Segmented<FxPref>
          value={s.fx}
          options={[
            { value: 'auto', label: '自动' },
            { value: 'high', label: '高' },
            { value: 'low', label: '省电' },
          ]}
          onChange={(fx) => {
            if (fx === 'auto') clearDemotion();
            updateSettings({ fx });
          }}
        />
      </div>
    </div>
  );
}
