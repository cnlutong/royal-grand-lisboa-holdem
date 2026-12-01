import { useSyncExternalStore } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { voice } from '../audio/voice.js';
import { type FxPref, setFxPref } from './perf.js';

export interface Settings {
  sound: boolean;
  /** character / dealer voice lines */
  voice: boolean;
  haptics: boolean;
  fourColor: boolean;
  /** render quality; `auto` picks by device and drops to low when frames lag */
  fx: FxPref;
}

const KEY = 'royal_holdem_settings_v3';
const LEGACY_KEY = 'royal_holdem_settings_v2';
const DEFAULTS: Settings = { sound: true, voice: true, haptics: true, fourColor: false, fx: 'auto' };

function load(): Settings {
  try {
    const raw = localStorage.getItem(KEY);
    if (raw) return { ...DEFAULTS, ...(JSON.parse(raw) as Partial<Settings>) };
    const legacy = localStorage.getItem(LEGACY_KEY);
    if (legacy) {
      // v2 always stored fx:'high' (the old default), so only an explicit 'low' survives
      const old = JSON.parse(legacy) as Partial<Settings>;
      return { ...DEFAULTS, ...old, fx: old.fx === 'low' ? 'low' : 'auto' };
    }
  } catch {
    // storage unavailable
  }
  return DEFAULTS;
}

let state: Settings = load();
const listeners = new Set<() => void>();

function apply(s: Settings) {
  soundEngine.setMuted(!s.sound);
  soundEngine.setHaptics(s.haptics);
  voice.setEnabled(s.voice);
  setFxPref(s.fx);
}
apply(state);

export function getSettings(): Settings {
  return state;
}

export function updateSettings(patch: Partial<Settings>): void {
  state = { ...state, ...patch };
  apply(state);
  try {
    localStorage.setItem(KEY, JSON.stringify(state));
  } catch {
    // ignore
  }
  for (const l of listeners) l();
}

export function useSettings(): Settings {
  return useSyncExternalStore(
    (cb) => {
      listeners.add(cb);
      return () => listeners.delete(cb);
    },
    () => state,
  );
}
