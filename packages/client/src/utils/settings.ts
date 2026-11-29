import { useSyncExternalStore } from 'react';
import { soundEngine } from '../audio/soundEngine.js';
import { voice } from '../audio/voice.js';

export interface Settings {
  sound: boolean;
  /** character / dealer voice lines */
  voice: boolean;
  haptics: boolean;
  fourColor: boolean;
  fx: 'high' | 'low';
}

const KEY = 'royal_holdem_settings_v2';
const DEFAULTS: Settings = { sound: true, voice: true, haptics: true, fourColor: false, fx: 'high' };

function load(): Settings {
  try {
    const raw = localStorage.getItem(KEY);
    if (raw) return { ...DEFAULTS, ...(JSON.parse(raw) as Partial<Settings>) };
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
