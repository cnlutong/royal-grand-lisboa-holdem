import type { RoomSnapshot, ServerInfoResponse } from '@poker/shared';
import { Check, Copy, QrCode, Trophy, Users, X } from 'lucide-react';
import QRCode from 'qrcode';
import { useEffect, useState } from 'react';

interface RoomShareModalProps {
  open: boolean;
  snapshot: RoomSnapshot;
  serverInfo: ServerInfoResponse | null;
  onClose: () => void;
}

export function RoomShareModal({
  open,
  snapshot,
  serverInfo,
  onClose,
}: RoomShareModalProps) {
  const [qrDataUrl, setQrDataUrl] = useState<string>('');
  const [copied, setCopied] = useState<'code' | 'url' | null>(null);

  const shareBase =
    serverInfo?.primaryUrl || (typeof window !== 'undefined' ? window.location.origin : '');
  const joinUrl = `${shareBase}?room=${snapshot.roomCode}`;

  useEffect(() => {
    if (!open || !joinUrl) return;
    QRCode.toDataURL(joinUrl, {
      width: 220,
      margin: 1,
      color: { dark: '#0b111b', light: '#fffdf8' },
    })
      .then(setQrDataUrl)
      .catch(() => {});
  }, [open, joinUrl]);

  if (!open) return null;

  const copyText = async (text: string, kind: 'code' | 'url') => {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(kind);
      setTimeout(() => setCopied(null), 1600);
    } catch {
      // ignore clipboard errors on non-HTTPS LAN origins
    }
  };

  const seatedPlayers = snapshot.seats
    .filter((s): s is NonNullable<typeof s> => s !== null)
    .sort((a, b) => (b.chips + b.pendingRebuy - b.totalBuyIn) - (a.chips + a.pendingRebuy - a.totalBuyIn));

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 p-3 sm:p-5 backdrop-blur-sm"
      onClick={onClose}
    >
      <div
        className="glass-panel max-h-[90dvh] w-full max-w-2xl overflow-y-auto rounded-2xl border border-amber-400/25 p-4 sm:p-6 shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="mb-4 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-amber-500/15 text-amber-300">
              <QrCode className="h-5 w-5" />
            </div>
            <div>
              <h3 className="text-base font-bold text-amber-100">邀请好友 & 实时记分账单</h3>
              <p className="text-xs text-slate-400">同局域网 Wi-Fi 下手机扫码或输入房间号即可加入</p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="flex h-9 w-9 items-center justify-center rounded-full bg-white/5 text-slate-400 hover:bg-white/10 hover:text-white"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="grid gap-4 sm:grid-cols-[220px_1fr]">
          {/* QR & Room Code */}
          <div className="flex flex-col items-center rounded-xl border border-white/10 bg-black/40 p-4">
            {qrDataUrl && (
              <img
                src={qrDataUrl}
                alt="加入房间二维码"
                className="mb-3 h-40 w-40 rounded-xl border-4 border-white shadow-lg"
              />
            )}
            <div className="text-[11px] uppercase tracking-widest text-slate-400">房间号</div>
            <button
              type="button"
              onClick={() => copyText(snapshot.roomCode, 'code')}
              className="tabular-nums mt-1 flex items-center gap-2 rounded-lg bg-amber-500/15 px-3 py-1.5 text-2xl font-black tracking-[0.2em] text-amber-300 ring-1 ring-amber-400/35"
            >
              {snapshot.roomCode}
              {copied === 'code' ? <Check className="h-4 w-4 text-emerald-400" /> : <Copy className="h-4 w-4 opacity-70" />}
            </button>

            <button
              type="button"
              onClick={() => copyText(joinUrl, 'url')}
              className="mt-2.5 flex w-full items-center justify-center gap-1.5 rounded-lg border border-white/10 bg-white/5 px-2.5 py-2 text-[11px] text-slate-300 hover:bg-white/10"
            >
              {copied === 'url' ? (
                <>
                  <Check className="h-3.5 w-3.5 text-emerald-400" /> 已复制局域网链接
                </>
              ) : (
                <>
                  <Copy className="h-3.5 w-3.5" /> 复制直连地址
                </>
              )}
            </button>
            <div className="mt-1.5 break-all text-center text-[10px] text-slate-400">{joinUrl}</div>
          </div>

          {/* Real-time Buy-in & Net Profit Ledger */}
          <div className="flex flex-col rounded-xl border border-white/10 bg-black/40 p-4">
            <div className="mb-3 flex items-center justify-between">
              <div className="flex items-center gap-1.5 text-sm font-bold text-amber-100">
                <Trophy className="h-4 w-4 text-amber-400" /> 牌桌战绩统计
              </div>
              <div className="flex items-center gap-1 text-xs text-slate-400">
                <Users className="h-3.5 w-3.5" /> 第 {snapshot.handNumber} 手 · 盲注 {snapshot.config.smallBlind}/{snapshot.config.bigBlind}
              </div>
            </div>

            <div className="space-y-2">
              {seatedPlayers.map((p) => {
                const effectiveStack = p.chips + p.pendingRebuy;
                const net = effectiveStack - p.totalBuyIn;
                return (
                  <div
                    key={p.id}
                    className="flex items-center justify-between rounded-xl border border-white/5 bg-white/[0.03] px-3 py-2 text-xs"
                  >
                    <div>
                      <div className="font-semibold text-white">
                        {p.name}
                        {p.isHost && (
                          <span className="ml-1.5 rounded bg-amber-500/20 px-1.5 py-0.5 text-[10px] text-amber-300">
                            房主
                          </span>
                        )}
                      </div>
                      <div className="tabular-nums text-[11px] text-slate-400">
                        总买入 {p.totalBuyIn.toLocaleString()} · 现有 {effectiveStack.toLocaleString()}
                      </div>
                    </div>
                    <div
                      className={`tabular-nums text-sm font-bold ${
                        net > 0 ? 'text-emerald-400' : net < 0 ? 'text-rose-400' : 'text-slate-300'
                      }`}
                    >
                      {net > 0 ? `+${net.toLocaleString()}` : net.toLocaleString()}
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
