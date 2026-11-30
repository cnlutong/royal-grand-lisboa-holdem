import { BOT_LEVELS, BOT_STYLES, type BotLevel, type BotStylePick } from '@poker/shared';
import { Bot, Trash2 } from 'lucide-react';
import { useEffect, useState } from 'react';
import type { BotPick } from '../utils/botPrefs.js';
import { Sheet } from './ui/Sheet.js';

interface BotSheetProps {
  open: boolean;
  title: string;
  confirmLabel: string;
  initial: BotPick;
  onClose: () => void;
  onConfirm: (pick: BotPick) => void;
  /** Edit mode: offer to take the bot off the table */
  onRemove?: () => void;
}

export function BotSheet({ open, title, confirmLabel, initial, onClose, onConfirm, onRemove }: BotSheetProps) {
  const [level, setLevel] = useState<BotLevel>(initial.level);
  const [style, setStyle] = useState<BotStylePick>(initial.style);
  useEffect(() => {
    if (open) {
      setLevel(initial.level);
      setStyle(initial.style);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  return (
    <Sheet open={open} onClose={onClose} title={title}>
      <BotPicker level={level} style={style} onLevel={setLevel} onStyle={setStyle} />
      <div className={`mt-5 grid gap-2 ${onRemove ? 'grid-cols-[auto_1fr]' : ''}`}>
        {onRemove && (
          <button
            type="button"
            onClick={() => {
              onRemove();
              onClose();
            }}
            className="btn btn-blood h-14 px-4 text-[16px]"
            aria-label="移除机器人"
          >
            <Trash2 className="h-5 w-5" /> 移除
          </button>
        )}
        <button
          type="button"
          onClick={() => {
            onConfirm({ level, style });
            onClose();
          }}
          className="btn btn-gold btn-skew h-14 w-full text-xl"
        >
          <span className="flex items-center gap-2">
            <Bot className="h-5 w-5" /> {confirmLabel}
          </span>
        </button>
      </div>
    </Sheet>
  );
}

/** Level + style chooser, also used in the create-table form. */
export function BotPicker({
  level,
  style,
  onLevel,
  onStyle,
  compact = false,
}: {
  level: BotLevel;
  style: BotStylePick;
  onLevel: (l: BotLevel) => void;
  onStyle: (s: BotStylePick) => void;
  compact?: boolean;
}) {
  const levelDesc = BOT_LEVELS.find((l) => l.id === level)?.desc;
  const styleDesc = BOT_STYLES.find((s) => s.id === style)?.desc;
  return (
    <div className="space-y-4">
      <div>
        <div className="mb-2 text-[15px] font-bold text-mute">水平</div>
        <div className="seg">
          {BOT_LEVELS.map((l) => (
            <button key={l.id} type="button" aria-pressed={level === l.id} onClick={() => onLevel(l.id)}>
              <span className="font-cn">{l.label}</span>
            </button>
          ))}
        </div>
        {levelDesc && <div className="mt-1.5 px-1 text-[13px] text-bone/60">{levelDesc}</div>}
      </div>
      <div>
        <div className="mb-2 text-[15px] font-bold text-mute">风格</div>
        {compact ? (
          <div className="seg">
            {BOT_STYLES.map((s) => (
              <button key={s.id} type="button" aria-pressed={style === s.id} onClick={() => onStyle(s.id)}>
                <span className="font-cn">{s.label}</span>
              </button>
            ))}
          </div>
        ) : (
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
            {BOT_STYLES.map((s) => (
              <button
                key={s.id}
                type="button"
                aria-pressed={style === s.id}
                onClick={() => onStyle(s.id)}
                className={`rounded-xl border-2 px-3 py-2 text-left transition ${
                  style === s.id ? 'border-gold bg-gold/15' : 'border-ink bg-black/35 hover:border-gold/50'
                }`}
              >
                <div className={`font-cn text-[16px] ${style === s.id ? 'text-gold' : 'text-bone'}`}>{s.label}</div>
                <div className="mt-0.5 text-[12px] leading-snug text-bone/55">{s.desc}</div>
              </button>
            ))}
          </div>
        )}
        {compact && styleDesc && <div className="mt-1.5 px-1 text-[13px] text-bone/60">{styleDesc}</div>}
      </div>
    </div>
  );
}
