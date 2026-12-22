import { AnimatePresence, motion } from 'motion/react';
import { soundEngine } from '../audio/soundEngine.js';
import { voice } from '../audio/voice.js';
import { useEffect } from 'react';
import { CharacterPreview } from '../fx/heroes/CharacterPreview.js';
import { CHARACTERS, getCharacter } from '../fx/heroes/characters.js';

interface FighterSelectProps {
  value: number;
  onChange: (id: number) => void;
  /** Height of the 3D stage in px */
  stageHeight: number;
  className?: string;
}

/** Fighter showcase: live 3D model on a manga panel + a picker tile per fighter. */
export function FighterSelect({ value, onChange, stageHeight, className = '' }: FighterSelectProps) {
  useEffect(() => voice.preload(CHARACTERS.map((c) => c.id), ['select']), []);
  const c = getCharacter(value);
  return (
    <div className={`flex flex-col gap-2 ${className}`}>
      <div
        className="panel-hard relative overflow-hidden rounded-2xl border-2 border-ink"
        style={{
          height: stageHeight,
          background: `radial-gradient(80% 70% at 50% 60%, ${c.color}55 0%, ${c.dark} 70%, #07050c 100%)`,
        }}
      >
        {/* rays */}
        <div
          className="spin-slow absolute top-1/2 left-1/2 h-[260%] w-[260%] -translate-x-1/2 -translate-y-1/2 opacity-30"
          style={{
            background: `repeating-conic-gradient(from 0deg, ${c.color} 0deg 5deg, transparent 5deg 16deg)`,
            maskImage: 'radial-gradient(circle, #000 0%, transparent 50%)',
            WebkitMaskImage: 'radial-gradient(circle, #000 0%, transparent 50%)',
          }}
        />
        <div className="halftone absolute inset-0 opacity-25" style={{ color: '#000' }} />
        <div className="absolute inset-x-0 bottom-0 flex justify-center">
          <CharacterPreview id={value} height={stageHeight} />
        </div>
        <AnimatePresence mode="popLayout">
          <motion.div
            key={c.id}
            className="pointer-events-none absolute bottom-3 left-3 flex flex-col items-start"
            initial={{ x: -40, opacity: 0 }}
            animate={{ x: 0, opacity: 1 }}
            exit={{ x: 30, opacity: 0 }}
            transition={{ type: 'spring', stiffness: 500, damping: 30 }}
          >
            <span
              className="rounded border-2 border-ink px-1.5 py-0.5 text-[12px] font-black tracking-widest text-ink"
              style={{ background: c.color }}
            >
              {c.title}
            </span>
            <span className="brush-gold mt-1" style={{ fontSize: Math.max(30, stageHeight * 0.13) }}>
              {c.name}
            </span>
          </motion.div>
        </AnimatePresence>
        <span
          className="manga-text jitter pointer-events-none absolute top-2 right-3"
          style={{ fontFamily: 'var(--font-display)', fontSize: Math.max(22, stageHeight * 0.09), color: c.color, ['--rot' as string]: '10deg' }}
        >
          ゴゴゴ
        </span>
      </div>
      <div className="grid grid-cols-4 gap-1.5 sm:grid-cols-8">
        {CHARACTERS.map((ch) => {
          const on = ch.id === value;
          return (
            <button
              key={ch.id}
              type="button"
              aria-pressed={on}
              onClick={() => {
                if (on) return;
                soundEngine.playStamp();
                voice.play(ch.id, 'select', { delay: 120 });
                onChange(ch.id);
              }}
              className="relative flex h-14 flex-col items-center justify-center rounded-xl border-2 transition active:scale-95"
              style={{
                borderColor: on ? '#0b0712' : 'rgba(255,255,255,.1)',
                background: on ? `linear-gradient(180deg, ${ch.color}, ${ch.dark})` : 'rgba(0,0,0,.4)',
                boxShadow: on ? `0 3px 0 #000, 0 0 18px ${ch.color}88` : undefined,
              }}
            >
              <span className="manga-text-thin text-[22px] leading-none text-white" style={{ fontFamily: 'var(--font-display)' }}>
                {ch.glyph}
              </span>
              <span className={`mt-1 text-[11px] font-bold leading-none ${on ? 'text-white' : 'text-mute'}`}>{ch.name}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
