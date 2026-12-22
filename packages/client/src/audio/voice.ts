import { soundEngine } from './soundEngine.js';

/**
 * Character voice lines (pre-generated with MiMo TTS, see scripts/voices).
 * Clips are fetched lazily per character and played through the sound
 * engine's mixer with a touch of hall reverb.
 */

interface Clip {
  f: string;
  d: number;
  t: string;
}
type Manifest = { version: number; chars: Record<string, Record<string, Clip[]>> };

export type FighterCue =
  | 'select'
  | 'allin'
  | 'win1'
  | 'win2'
  | 'win3'
  | 'win4'
  | 'lose'
  | 'bust'
  | 'raise'
  | 'bigraise'
  | 'call'
  | 'check'
  | 'fold'
  /** sits down at a table others are already at */
  | 'sit'
  /** wins the pot with no showdown (everyone else folded) */
  | 'steal'
  /** facing a heavy bet on their own turn */
  | 'think';
export type DealerCue =
  | 'welcome'
  | 'deal'
  | 'flop'
  | 'turn'
  | 'river'
  | 'yourturn'
  | 'hurry'
  | 'allin'
  | 'showdown'
  | 'win'
  | 'fortune'
  | 'wink'
  | 'split'
  | 'consolation'
  | 'join'
  | 'leave'
  | 'bigbet'
  | 'uncontested'
  | 'bigpot';

export const DEALER_ID = 99;

interface PlayOpts {
  /** pick a specific variant (else random, avoiding the last one) */
  variant?: number;
  /** random pick only among variants >= this (e.g. skip the move-name shout at 0) */
  from?: number;
  /** probability of speaking at all (barks) */
  chance?: number;
  /** ms */
  delay?: number;
  /** cut off this character's current line (default true) */
  interrupt?: boolean;
  gain?: number;
}

interface Playing {
  src: AudioBufferSourceNode;
  gain: GainNode;
  end: number;
}

const BASE = `${import.meta.env.BASE_URL ?? '/'}voices/`;

class VoiceBank {
  private enabled = true;
  private manifest: Manifest | null = null;
  private manifestP: Promise<Manifest | null> | null = null;
  private raw = new Map<string, Promise<ArrayBuffer | null>>();
  private decoded = new Map<string, Promise<AudioBuffer | null>>();
  private last = new Map<string, number>();
  private bags = new Map<string, number[]>();
  private playing = new Map<number, Playing>();
  private cooldown = new Map<number, number>();
  private out: GainNode | null = null;

  setEnabled(on: boolean): void {
    this.enabled = on;
    if (!on) this.stopAll();
  }

  private loadManifest(): Promise<Manifest | null> {
    if (!this.manifestP) {
      this.manifestP = fetch(`${BASE}manifest.json`)
        .then((r) => (r.ok ? (r.json() as Promise<Manifest>) : null))
        .catch(() => null)
        .then((m) => (this.manifest = m));
    }
    return this.manifestP;
  }

  private fetchClip(file: string): Promise<ArrayBuffer | null> {
    let p = this.raw.get(file);
    if (!p) {
      p = fetch(BASE + file)
        .then((r) => (r.ok ? r.arrayBuffer() : null))
        .catch(() => null);
      this.raw.set(file, p);
    }
    return p;
  }

  private decode(ctx: AudioContext, file: string): Promise<AudioBuffer | null> {
    let p = this.decoded.get(file);
    if (!p) {
      p = this.fetchClip(file).then((ab) => (ab ? ctx.decodeAudioData(ab.slice(0)).catch(() => null) : null));
      this.decoded.set(file, p);
    }
    return p;
  }

  /**
   * Load these characters' clips from the local server and decode them up
   * front, so a line plays the instant it is triggered.
   */
  preload(ids: number[], only?: string[]): void {
    void this.loadManifest().then((m) => {
      if (!m) return;
      const ctx = soundEngine.bus()?.ctx ?? null;
      for (const id of ids) {
        const cues = m.chars[String(id)];
        if (!cues) continue;
        for (const [cue, list] of Object.entries(cues)) {
          if (only && !only.includes(cue)) continue;
          for (const c of list) {
            if (ctx) void this.decode(ctx, c.f);
            else void this.fetchClip(c.f);
          }
        }
      }
    });
  }

  /** Manifest duration (s) of a variant, 0 if unknown. */
  duration(id: number, cue: string, variant = 0): number {
    return this.manifest?.chars[String(id)]?.[cue]?.[variant]?.d ?? 0;
  }

  isSpeaking(id: number): boolean {
    const p = this.playing.get(id);
    return !!p && p.end > performance.now();
  }

  /**
   * Speak a line. Returns the chosen clip's duration in seconds (0 when
   * nothing will play), known synchronously once the manifest has loaded.
   */
  play(id: number, cue: FighterCue | DealerCue, o: PlayOpts = {}): number {
    if (!this.enabled || soundEngine.isMuted()) return 0;
    if (o.chance !== undefined && Math.random() > o.chance) return 0;
    const m = this.manifest;
    if (!m) {
      void this.loadManifest().then((mm) => mm && this.play(id, cue, { ...o, chance: undefined }));
      return 0;
    }
    const list = m.chars[String(id)]?.[cue];
    if (!list?.length) return 0;
    const key = `${id}|${cue}`;
    const lo = Math.min(list.length - 1, Math.max(0, o.from ?? 0));
    let v = o.variant ?? this.nextVariant(key, lo, list.length);
    v = Math.min(list.length - 1, Math.max(0, v));
    this.last.set(key, v);
    const clip = list[v];
    const requested = performance.now() + (o.delay ?? 0);
    const go = () => {
      const b = soundEngine.bus();
      if (!b) return;
      void this.decode(b.ctx, clip.f).then((buf) => {
        if (!buf || !this.enabled || soundEngine.isMuted()) return;
        // drop lines that arrive far too late to still match the moment
        if (performance.now() - requested > 900) return;
        this.start(b, id, buf, o);
      });
    };
    if (o.delay) window.setTimeout(go, o.delay);
    else go();
    return clip.d;
  }

  private nextVariant(key: string, lo: number, total: number): number {
    const span = total - lo;
    if (span <= 1) return lo;
    const bagKey = `${key}|${lo}`;
    let bag = this.bags.get(bagKey);
    if (!bag || bag.length === 0) {
      bag = Array.from({ length: span }, (_, idx) => lo + idx);
      for (let i = bag.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [bag[i], bag[j]] = [bag[j], bag[i]];
      }
      const prev = this.last.get(key);
      if (prev !== undefined && bag[bag.length - 1] === prev) {
        const swap = Math.floor(Math.random() * (bag.length - 1));
        [bag[swap], bag[bag.length - 1]] = [bag[bag.length - 1], bag[swap]];
      }
      this.bags.set(bagKey, bag);
    }
    return bag.pop()!;
  }

  private start(b: NonNullable<ReturnType<typeof soundEngine.bus>>, id: number, buf: AudioBuffer, o: PlayOpts): void {
    const ctx = b.ctx;
    const now = performance.now();
    const cur = this.playing.get(id);
    if (cur && cur.end > now) {
      if (o.interrupt === false) return;
      try {
        cur.gain.gain.setTargetAtTime(0, ctx.currentTime, 0.03);
        cur.src.stop(ctx.currentTime + 0.12);
      } catch {
        // already stopped
      }
    }
    // keep the table from turning into a crowd: at most two voices at once
    const busy = [...this.playing.entries()].filter(([k, p]) => k !== id && p.end > now);
    if (busy.length >= 2) return;
    if (!this.out) {
      const g = ctx.createGain();
      g.gain.value = 1.15;
      const hp = ctx.createBiquadFilter();
      hp.type = 'highpass';
      hp.frequency.value = 90;
      const presence = ctx.createBiquadFilter();
      presence.type = 'peaking';
      presence.frequency.value = 3200;
      presence.gain.value = 1.5;
      // trim the very top, where codec hiss lives
      const lp = ctx.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 9000;
      lp.Q.value = 0.5;
      g.connect(hp);
      hp.connect(presence);
      presence.connect(lp);
      lp.connect(b.out);
      const wet = ctx.createGain();
      wet.gain.value = 0.1;
      lp.connect(wet);
      wet.connect(b.wet);
      this.out = g;
    }
    const src = ctx.createBufferSource();
    src.buffer = buf;
    const g = ctx.createGain();
    g.gain.value = o.gain ?? 1;
    src.connect(g);
    g.connect(this.out);
    src.start();
    const p: Playing = { src, gain: g, end: now + buf.duration * 1000 };
    this.playing.set(id, p);
    src.onended = () => {
      if (this.playing.get(id) === p) this.playing.delete(id);
    };
  }

  /** Short table barks (call/raise/…) with a per-character cooldown. */
  bark(id: number, cue: FighterCue, chance: number): void {
    const now = performance.now();
    if ((this.cooldown.get(id) ?? 0) > now || this.isSpeaking(id)) return;
    const d = this.play(id, cue, { chance, interrupt: false });
    if (d > 0) this.cooldown.set(id, now + 2500);
  }

  stopAll(): void {
    for (const p of this.playing.values()) {
      try {
        p.src.stop();
      } catch {
        // ignore
      }
    }
    this.playing.clear();
  }
}

export const voice = new VoiceBank();
