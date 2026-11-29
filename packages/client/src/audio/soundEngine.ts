/**
 * Procedural Web Audio API Casino Sound Synthesizer + Mobile Haptics.
 * Generates zero-latency AAA tactile sounds without external audio assets.
 */
/** Phones/tablets: small speakers, weaker audio threads. */
export const IS_MOBILE =
  typeof window !== 'undefined' &&
  ((window.matchMedia?.('(pointer: coarse)').matches ?? false) || /iPhone|iPad|iPod|Android/i.test(navigator.userAgent));

class SoundEngine {
  private ctx: AudioContext | null = null;
  private muted = false;
  private hapticsEnabled = true;
  private master: AudioNode | null = null;
  private noiseBuf: AudioBuffer | null = null;
  private wetIn: AudioNode | null = null;
  private muteListeners = new Set<(muted: boolean) => void>();

  /** Shared hall reverb send (generated impulse). */
  private reverbIn(ctx: AudioContext): AudioNode {
    if (!this.wetIn) {
      // phones get a shorter mono tail: long stereo convolution can starve their audio thread
      const sr = ctx.sampleRate;
      const len = Math.floor(sr * (IS_MOBILE ? 1.3 : 2.6));
      const chans = IS_MOBILE ? 1 : 2;
      const buf = ctx.createBuffer(chans, len, sr);
      for (let ch = 0; ch < chans; ch++) {
        const d = buf.getChannelData(ch);
        for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.8);
      }
      const conv = ctx.createConvolver();
      conv.buffer = buf;
      const g = ctx.createGain();
      g.gain.value = 0.5;
      conv.connect(g);
      g.connect(this.out(ctx));
      this.wetIn = conv;
    }
    return this.wetIn;
  }

  /** Low-level routing for richer cues (null when muted / unsupported). */
  public bus(): { ctx: AudioContext; out: AudioNode; wet: AudioNode; noise: AudioBuffer } | null {
    const ctx = this.ensureContext();
    if (!ctx) return null;
    return { ctx, out: this.out(ctx), wet: this.reverbIn(ctx), noise: this.noise(ctx) };
  }

  public onMuteChange(fn: (muted: boolean) => void): () => void {
    this.muteListeners.add(fn);
    return () => this.muteListeners.delete(fn);
  }

  private out(ctx: AudioContext): AudioNode {
    if (!this.master) {
      const comp = ctx.createDynamicsCompressor();
      comp.threshold.value = -14;
      comp.knee.value = 8;
      comp.ratio.value = 4;
      comp.attack.value = 0.003;
      comp.release.value = 0.18;
      // brick-wall-ish limiter so stacked voice + effects never clip (harsh on small speakers)
      const limiter = ctx.createDynamicsCompressor();
      limiter.threshold.value = -3;
      limiter.knee.value = 0;
      limiter.ratio.value = 20;
      limiter.attack.value = 0.001;
      limiter.release.value = 0.12;
      const gain = ctx.createGain();
      gain.gain.value = 0.9;
      comp.connect(limiter);
      if (IS_MOBILE) {
        // phone speakers can't reproduce deep bass; feeding it to them makes them rattle/buzz
        const hp = ctx.createBiquadFilter();
        hp.type = 'highpass';
        hp.frequency.value = 140;
        hp.Q.value = 0.7;
        limiter.connect(hp);
        hp.connect(gain);
      } else limiter.connect(gain);
      gain.connect(ctx.destination);
      this.master = comp;
    }
    return this.master;
  }

  private noise(ctx: AudioContext): AudioBuffer {
    if (!this.noiseBuf) {
      const len = ctx.sampleRate * 2;
      const buf = ctx.createBuffer(1, len, ctx.sampleRate);
      const d = buf.getChannelData(0);
      for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
      this.noiseBuf = buf;
    }
    return this.noiseBuf;
  }

  private env(ctx: AudioContext, start: number, peak: number, attack: number, decay: number): GainNode {
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, start);
    g.gain.exponentialRampToValueAtTime(peak, start + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, start + attack + decay);
    return g;
  }

  private noiseHit(
    ctx: AudioContext,
    start: number,
    opts: { type: BiquadFilterType; freq: number; freqTo?: number; q?: number; peak: number; attack?: number; decay: number },
  ): void {
    const src = ctx.createBufferSource();
    src.buffer = this.noise(ctx);
    const f = ctx.createBiquadFilter();
    f.type = opts.type;
    f.frequency.setValueAtTime(opts.freq, start);
    if (opts.freqTo) f.frequency.exponentialRampToValueAtTime(opts.freqTo, start + (opts.attack ?? 0.005) + opts.decay);
    f.Q.value = opts.q ?? 1;
    const g = this.env(ctx, start, opts.peak, opts.attack ?? 0.005, opts.decay);
    src.connect(f);
    f.connect(g);
    g.connect(this.out(ctx));
    src.start(start, Math.random());
    src.stop(start + (opts.attack ?? 0.005) + opts.decay + 0.05);
  }

  private tone(
    ctx: AudioContext,
    start: number,
    opts: { type: OscillatorType; freq: number; freqTo?: number; peak: number; attack?: number; decay: number; detune?: number },
  ): void {
    const o = ctx.createOscillator();
    o.type = opts.type;
    o.frequency.setValueAtTime(opts.freq, start);
    if (opts.detune) o.detune.value = opts.detune;
    if (opts.freqTo) o.frequency.exponentialRampToValueAtTime(opts.freqTo, start + (opts.attack ?? 0.005) + opts.decay);
    const g = this.env(ctx, start, opts.peak, opts.attack ?? 0.005, opts.decay);
    o.connect(g);
    g.connect(this.out(ctx));
    o.start(start);
    o.stop(start + (opts.attack ?? 0.005) + opts.decay + 0.05);
  }

  private ensureContext(): AudioContext | null {
    if (this.muted || typeof window === 'undefined') return null;
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (AudioCtx) {
        // larger buffers on phones: fewer underruns (crackle) while the 3D effects run
        this.ctx = new AudioCtx({ latencyHint: IS_MOBILE ? 'playback' : 'interactive' });
      }
    }
    if (this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  public unlock(): void {
    this.ensureContext();
  }

  public setMuted(muted: boolean): void {
    if (this.muted === muted) return;
    this.muted = muted;
    for (const fn of this.muteListeners) fn(muted);
  }

  public isMuted(): boolean {
    return this.muted;
  }

  public setHaptics(enabled: boolean): void {
    this.hapticsEnabled = enabled;
  }

  public isHapticsEnabled(): boolean {
    return this.hapticsEnabled;
  }

  public vibrate(pattern: number | number[]): void {
    if (!this.hapticsEnabled || typeof navigator === 'undefined' || !navigator.vibrate) return;
    try {
      navigator.vibrate(pattern);
    } catch {
      // ignore unsupported browsers
    }
  }

  public playCardDeal(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;

    const now = ctx.currentTime;
    const bufferSize = Math.floor(ctx.sampleRate * 0.055);
    const buffer = ctx.createBuffer(1, bufferSize, ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < bufferSize; i++) {
      const env = Math.pow(1 - i / bufferSize, 2.5);
      data[i] = (Math.random() * 2 - 1) * env * 0.35;
    }

    const noise = ctx.createBufferSource();
    noise.buffer = buffer;

    const filter = ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(2400, now);
    filter.Q.setValueAtTime(1.4, now);

    const gain = ctx.createGain();
    gain.gain.setValueAtTime(0.32, now);
    gain.gain.exponentialRampToValueAtTime(0.01, now + 0.055);

    noise.connect(filter);
    filter.connect(gain);
    gain.connect(this.out(ctx));
    noise.start(now);
  }

  public playCardFlip(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;

    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(520, now);
    osc.frequency.exponentialRampToValueAtTime(1180, now + 0.06);

    gain.gain.setValueAtTime(0.08, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.07);

    osc.connect(gain);
    gain.connect(this.out(ctx));
    osc.start(now);
    osc.stop(now + 0.075);
  }

  public playChips(count = 2): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.vibrate(14);

    const clinks = Math.min(5, Math.max(1, count));
    for (let i = 0; i < clinks; i++) {
      const delay = i * 0.036;
      const now = ctx.currentTime + delay;

      const osc1 = ctx.createOscillator();
      const osc2 = ctx.createOscillator();
      const gain = ctx.createGain();

      const baseFreq = 2600 + Math.random() * 750;
      osc1.type = 'sine';
      osc1.frequency.setValueAtTime(baseFreq, now);
      osc2.type = 'sine';
      osc2.frequency.setValueAtTime(baseFreq * 1.48, now);

      gain.gain.setValueAtTime(0.001, now);
      gain.gain.linearRampToValueAtTime(0.11, now + 0.004);
      gain.gain.exponentialRampToValueAtTime(0.0008, now + 0.075);

      osc1.connect(gain);
      osc2.connect(gain);
      gain.connect(this.out(ctx));

      osc1.start(now);
      osc2.start(now);
      osc1.stop(now + 0.08);
      osc2.stop(now + 0.08);
    }
  }

  public playCheck(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.vibrate(10);

    // Double wood tap
    [0, 0.09].forEach((offset, idx) => {
      const now = ctx.currentTime + offset;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(idx === 0 ? 175 : 155, now);
      osc.frequency.exponentialRampToValueAtTime(65, now + 0.055);

      gain.gain.setValueAtTime(0.22, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.065);

      osc.connect(gain);
      gain.connect(this.out(ctx));
      osc.start(now);
      osc.stop(now + 0.07);
    });
  }

  public playFold(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;

    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(320, now);
    osc.frequency.exponentialRampToValueAtTime(110, now + 0.11);

    gain.gain.setValueAtTime(0.09, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.12);

    osc.connect(gain);
    gain.connect(this.out(ctx));
    osc.start(now);
    osc.stop(now + 0.125);
  }

  public playAllIn(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.vibrate([25, 35, 45]);

    const now = ctx.currentTime;
    // Deep dramatic boom + bright metallic shimmer
    const sub = ctx.createOscillator();
    const subGain = ctx.createGain();
    sub.type = 'sine';
    sub.frequency.setValueAtTime(130, now);
    sub.frequency.exponentialRampToValueAtTime(42, now + 0.45);
    subGain.gain.setValueAtTime(0.32, now);
    subGain.gain.exponentialRampToValueAtTime(0.001, now + 0.48);
    sub.connect(subGain);
    subGain.connect(this.out(ctx));
    sub.start(now);
    sub.stop(now + 0.5);

    [523.25, 659.25, 783.99].forEach((freq, idx) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, now + idx * 0.03);
      gain.gain.setValueAtTime(0.08, now + idx * 0.03);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.35 + idx * 0.03);
      osc.connect(gain);
      gain.connect(this.out(ctx));
      osc.start(now + idx * 0.03);
      osc.stop(now + 0.4 + idx * 0.03);
    });
  }

  public playTurnAlert(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.vibrate(22);

    const now = ctx.currentTime;
    [783.99, 1046.5].forEach((freq, i) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, now + i * 0.075);
      gain.gain.setValueAtTime(0.11, now + i * 0.075);
      gain.gain.exponentialRampToValueAtTime(0.001, now + i * 0.075 + 0.18);
      osc.connect(gain);
      gain.connect(this.out(ctx));
      osc.start(now + i * 0.075);
      osc.stop(now + i * 0.075 + 0.19);
    });
  }

  public playTick(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;

    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(980, now);
    gain.gain.setValueAtTime(0.05, now);
    gain.gain.exponentialRampToValueAtTime(0.001, now + 0.035);
    osc.connect(gain);
    gain.connect(this.out(ctx));
    osc.start(now);
    osc.stop(now + 0.04);
  }

  public playWin(isBig = false): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.vibrate(isBig ? [30, 40, 30, 40, 60] : [20, 30, 35]);

    const notes = isBig ? [523.25, 659.25, 783.99, 1046.5, 1318.5] : [523.25, 659.25, 783.99, 1046.5];
    notes.forEach((freq, idx) => {
      const start = ctx.currentTime + idx * 0.07;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, start);
      gain.gain.setValueAtTime(0.14, start);
      gain.gain.exponentialRampToValueAtTime(0.001, start + 0.42);
      osc.connect(gain);
      gain.connect(this.out(ctx));
      osc.start(start);
      osc.stop(start + 0.44);
    });
  }

  /** Manga "DON!" — sub boom + crack */
  public playImpact(power = 1): void {
    this.vibrate(power > 1 ? [40, 30, 60] : 35);
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    this.tone(ctx, t, { type: 'sine', freq: 160, freqTo: 34, peak: 0.55 * Math.min(1.4, power), decay: 0.55 + 0.2 * power });
    this.tone(ctx, t, { type: 'triangle', freq: 90, freqTo: 40, peak: 0.25, decay: 0.3 });
    this.noiseHit(ctx, t, { type: 'lowpass', freq: 2600, freqTo: 180, peak: 0.42, decay: 0.32 });
    this.noiseHit(ctx, t, { type: 'highpass', freq: 4200, peak: 0.18, decay: 0.06 });
  }

  /** Low tremolo rumble — the "ゴゴゴゴ" */
  public playMenacing(duration = 1.6): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    const lp = ctx.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.setValueAtTime(220, t);
    lp.frequency.linearRampToValueAtTime(520, t + duration);
    const trem = ctx.createGain();
    trem.gain.value = 0.5;
    const lfo = ctx.createOscillator();
    lfo.frequency.value = 11;
    const lfoGain = ctx.createGain();
    lfoGain.gain.value = 0.5;
    lfo.connect(lfoGain);
    lfoGain.connect(trem.gain);
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(0.4, t + duration * 0.6);
    g.gain.exponentialRampToValueAtTime(0.0001, t + duration);
    [48, 49.5, 72].forEach((f) => {
      const o = ctx.createOscillator();
      o.type = 'sawtooth';
      o.frequency.value = f;
      o.connect(lp);
      o.start(t);
      o.stop(t + duration + 0.05);
    });
    lp.connect(trem);
    trem.connect(g);
    g.connect(this.out(ctx));
    lfo.start(t);
    lfo.stop(t + duration + 0.05);
  }

  public playWhoosh(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    this.noiseHit(ctx, ctx.currentTime, { type: 'bandpass', freq: 400, freqTo: 3800, q: 2.2, peak: 0.3, attack: 0.08, decay: 0.22 });
  }

  /** Title stamp slam */
  public playStamp(): void {
    this.vibrate(28);
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    this.noiseHit(ctx, t, { type: 'bandpass', freq: 1800, q: 0.8, peak: 0.45, decay: 0.12 });
    this.tone(ctx, t, { type: 'square', freq: 220, freqTo: 70, peak: 0.18, decay: 0.18 });
    this.tone(ctx, t + 0.01, { type: 'triangle', freq: 1760, peak: 0.06, decay: 0.3 });
  }

  public playShuffle(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    for (let i = 0; i < 9; i++) {
      this.noiseHit(ctx, t + i * 0.028 + Math.random() * 0.01, { type: 'bandpass', freq: 3000 + Math.random() * 1500, q: 1.5, peak: 0.12, decay: 0.03 });
    }
  }

  /** Card reveal with shimmer */
  public playReveal(big = false): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    this.noiseHit(ctx, t, { type: 'highpass', freq: 2200, peak: 0.25, decay: 0.07 });
    const notes = big ? [987.8, 1318.5, 1975.5] : [1318.5, 1975.5];
    notes.forEach((f, i) => this.tone(ctx, t + 0.02 + i * 0.035, { type: 'sine', freq: f, peak: 0.07, decay: 0.5 }));
  }

  public playCoins(count = 14): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    for (let i = 0; i < count; i++) {
      const st = t + i * 0.045 + Math.random() * 0.03;
      const f = 2400 + Math.random() * 2200;
      this.tone(ctx, st, { type: 'sine', freq: f, peak: 0.05, decay: 0.16 });
      this.tone(ctx, st, { type: 'sine', freq: f * 1.51, peak: 0.025, decay: 0.1 });
    }
  }

  /** Descending dread for a lost showdown */
  public playLose(): void {
    this.vibrate([60, 40, 90]);
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    [392, 370, 311.1, 233.1].forEach((f, i) => {
      this.tone(ctx, t + i * 0.16, { type: 'sawtooth', freq: f, freqTo: f * 0.97, peak: 0.07, attack: 0.02, decay: 0.38 });
      this.tone(ctx, t + i * 0.16, { type: 'triangle', freq: f / 2, peak: 0.09, attack: 0.02, decay: 0.4 });
    });
    this.tone(ctx, t + 0.64, { type: 'sine', freq: 65, freqTo: 30, peak: 0.35, decay: 1.2 });
  }

  /** Grand fanfare for a big win */
  public playJackpot(): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const t = ctx.currentTime;
    const chord = [523.25, 659.25, 783.99, 1046.5];
    chord.forEach((f, i) => {
      this.tone(ctx, t + i * 0.06, { type: 'sawtooth', freq: f, peak: 0.05, attack: 0.01, decay: 0.9 });
      this.tone(ctx, t + i * 0.06, { type: 'triangle', freq: f * 2, peak: 0.05, decay: 0.7 });
    });
    this.tone(ctx, t + 0.32, { type: 'triangle', freq: 1568, peak: 0.09, decay: 1.2 });
    this.playCoins(22);
  }
}

export const soundEngine = new SoundEngine();
