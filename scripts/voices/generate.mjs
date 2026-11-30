#!/usr/bin/env node
/**
 * Generate character voice lines with Xiaomi MiMo TTS.
 *
 *   MIMO_API_KEY=sk-... node scripts/voices/generate.mjs [--force] [--only=0,99]
 *
 * 1. Each character gets a designed voice (mimo-v2.5-tts-voicedesign) from the
 *    description in script.json; the reference clip is kept in refs/ so the
 *    voice stays stable across runs.
 * 2. Every line is cloned from that reference (mimo-v2.5-tts-voiceclone) with a
 *    per-line delivery instruction, trimmed, normalised and encoded to AAC
 *    (macOS afconvert) under packages/client/public/voices/.
 * 3. A manifest.json lists every cue's clips and durations for the game.
 *
 * Flags: --force regenerates every line (voices kept); --redesign also
 * redesigns the voices; --repolish re-processes clips from the raw
 * masters in .masters/ without calling the API; --only=0,99; --files=a.m4a,b.m4a
 * regenerates just those clips; --concurrency=N.
 *
 * The API key is only read from the environment and never written anywhere.
 */
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const outDir = path.join(root, 'packages/client/public/voices');
const refDir = path.join(here, 'refs');
/** raw TTS output, kept locally (git-ignored) so clips can be re-processed without the API */
const masterDir = path.join(here, '.masters');
const API = 'https://api.xiaomimimo.com/v1/chat/completions';
const KEY = process.env.MIMO_API_KEY;
const args = process.argv.slice(2);
if (!KEY && !args.includes('--repolish')) {
  console.error('Set MIMO_API_KEY');
  process.exit(1);
}
const force = args.includes('--force');
/** --files=0/select-0.m4a,... regenerates exactly these clips (voices kept) */
const onlyFiles = args.find((a) => a.startsWith('--files='))?.slice(8).split(',').filter(Boolean);
const CONCURRENCY = Number(args.find((a) => a.startsWith('--concurrency='))?.slice(14) ?? 2);
const only = args.find((a) => a.startsWith('--only='))?.slice(7).split(',');

const script = JSON.parse(fs.readFileSync(path.join(here, 'script.json'), 'utf8'));
fs.mkdirSync(outDir, { recursive: true });
fs.mkdirSync(refDir, { recursive: true });
fs.mkdirSync(masterDir, { recursive: true });
const manifestPath = path.join(outDir, 'manifest.json');
const old = fs.existsSync(manifestPath) ? JSON.parse(fs.readFileSync(manifestPath, 'utf8')) : { chars: {} };

async function tts(body, tries = 9) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(API, { method: 'POST', headers: { 'api-key': KEY, 'Content-Type': 'application/json' }, body: JSON.stringify(body), signal: AbortSignal.timeout(60000) });
      const txt = await r.text();
      if (!r.ok) throw new Error(`HTTP ${r.status}: ${txt.slice(0, 200)}`);
      const d = JSON.parse(txt);
      const b64 = d?.choices?.[0]?.message?.audio?.data;
      if (!b64) throw new Error(`no audio: ${txt.slice(0, 200)}`);
      return Buffer.from(b64, 'base64');
    } catch (e) {
      console.warn(`  retry ${i + 1}: ${e.message}`);
      await new Promise((res) => setTimeout(res, Math.min(45000, 3000 * 2 ** i) + Math.random() * 1000));
    }
  }
  throw new Error('TTS failed');
}

/** Parse a PCM16 mono WAV → { rate, samples:Int16Array } */
function readWav(buf) {
  let off = 12;
  let rate = 24000;
  let ch = 1;
  while (off < buf.length - 8) {
    const id = buf.toString('ascii', off, off + 4);
    const size = buf.readUInt32LE(off + 4);
    if (id === 'fmt ') {
      ch = buf.readUInt16LE(off + 10);
      rate = buf.readUInt32LE(off + 12);
    } else if (id === 'data') {
      const end = Math.min(buf.length, off + 8 + size);
      const raw = buf.subarray(off + 8, end);
      let s = new Int16Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + (raw.length & ~1)));
      if (ch > 1) s = s.filter((_, i) => i % ch === 0);
      return { rate, samples: s };
    }
    off += 8 + size + (size & 1);
  }
  throw new Error('bad wav');
}

function writeWav(rate, s) {
  const b = Buffer.alloc(44 + s.length * 2);
  b.write('RIFF', 0);
  b.writeUInt32LE(36 + s.length * 2, 4);
  b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16);
  b.writeUInt16LE(1, 20);
  b.writeUInt16LE(1, 22);
  b.writeUInt32LE(rate, 24);
  b.writeUInt32LE(rate * 2, 28);
  b.writeUInt16LE(2, 32);
  b.writeUInt16LE(16, 34);
  b.write('data', 36);
  b.writeUInt32LE(s.length * 2, 40);
  Buffer.from(s.buffer, s.byteOffset, s.length * 2).copy(b, 44);
  return b;
}

/** Shorten long internal pauses (TTS sometimes leaves seconds of dead air at "……"). */
function squeezePauses(s, rate, maxGap = 0.5, keep = 0.42) {
  const win = Math.floor(rate * 0.02);
  let peak = 1;
  for (const v of s) peak = Math.max(peak, Math.abs(v));
  const thr = peak * 0.06;
  const voiced = [];
  for (let i = 0; i < s.length; i += win) {
    let m = 0;
    for (let k = i; k < Math.min(s.length, i + win); k++) m = Math.max(m, Math.abs(s[k]));
    voiced.push(m > thr);
  }
  // ranges of samples to drop: the middle of every inner pause longer than maxGap
  const drops = [];
  let i = 0;
  while (i < voiced.length) {
    if (voiced[i]) {
      i++;
      continue;
    }
    let j = i;
    while (j < voiced.length && !voiced[j]) j++;
    const inner = i > 0 && j < voiced.length;
    if (inner && (j - i) * win > maxGap * rate) {
      const half = Math.floor((keep * rate) / 2);
      drops.push([i * win + half, j * win - half]);
    }
    i = j;
  }
  if (!drops.length) return s;
  // splice with a short equal-power crossfade at each cut — only where audio was removed
  const xf = Math.floor(rate * 0.012);
  const out = [];
  let from = 0;
  for (const [a, b] of drops) {
    out.push({ a: from, b: a });
    from = b;
  }
  out.push({ a: from, b: s.length });
  let n = 0;
  for (const r of out) n += r.b - r.a;
  const res = new Float32Array(n);
  let o = 0;
  out.forEach((r, idx) => {
    const seg = s.subarray(r.a, r.b);
    for (let k = 0; k < seg.length; k++) {
      let g = 1;
      if (idx > 0 && k < xf) g *= Math.sin((k / xf) * (Math.PI / 2));
      if (idx < out.length - 1 && k >= seg.length - xf) g *= Math.sin(((seg.length - k) / xf) * (Math.PI / 2));
      res[o + k] = seg[k] * g;
    }
    o += seg.length;
  });
  return Int16Array.from(res, (v) => Math.round(v));
}

/** Soft noise gate: duck the hiss floor between words (ramped, so no clicks). */
function gate(s, rate) {
  const win = Math.floor(rate * 0.01);
  let peak = 1;
  for (const v of s) peak = Math.max(peak, Math.abs(v));
  const thr = peak * 0.035;
  const target = [];
  for (let i = 0; i < s.length; i += win) {
    let m = 0;
    for (let k = i; k < Math.min(s.length, i + win); k++) m = Math.max(m, Math.abs(s[k]));
    target.push(m > thr ? 1 : 0.18);
  }
  // hold open briefly around speech so word tails and breaths are kept
  const held = target.map((v, i) => Math.max(v, ...target.slice(Math.max(0, i - 3), i + 4)));
  const out = new Int16Array(s.length);
  let g = 1;
  for (let i = 0; i < s.length; i++) {
    const t = held[Math.floor(i / win)];
    g += (t - g) * (t > g ? 0.02 : 0.0015);
    out[i] = Math.round(s[i] * g);
  }
  return out;
}

/** Trim leading/trailing silence, squeeze long pauses, gate the hiss floor, normalise. */
function polish({ rate, samples }) {
  const thr = 420;
  const win = Math.floor(rate * 0.01);
  const loud = (i) => {
    let m = 0;
    for (let k = i; k < Math.min(samples.length, i + win); k++) m = Math.max(m, Math.abs(samples[k]));
    return m > thr;
  };
  let a = 0;
  while (a < samples.length && !loud(a)) a += win;
  let z = samples.length - win;
  while (z > a && !loud(z)) z -= win;
  a = Math.max(0, a - Math.floor(rate * 0.04));
  z = Math.min(samples.length, z + win + Math.floor(rate * 0.12));
  const cut = gate(squeezePauses(samples.slice(a, z), rate), rate);
  let peak = 1;
  for (const v of cut) peak = Math.max(peak, Math.abs(v));
  // modest make-up gain only: boosting quiet takes a lot just raises their hiss
  const g = Math.min(2.2, (32767 * 0.84) / peak);
  const out = new Int16Array(cut.length);
  const fade = Math.floor(rate * 0.008);
  for (let i = 0; i < cut.length; i++) {
    let v = cut[i] * g;
    if (i < fade) v *= i / fade;
    if (i > cut.length - fade) v *= (cut.length - i) / fade;
    out[i] = Math.max(-32768, Math.min(32767, Math.round(v)));
  }
  return { rate, samples: out, dur: out.length / rate };
}

function encode(wavBuf, dest) {
  const tmp = path.join(os.tmpdir(), `mimo-${process.pid}-${Math.random().toString(36).slice(2)}.wav`);
  fs.writeFileSync(tmp, wavBuf);
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  execFileSync('afconvert', ['-f', 'm4af', '-d', 'aac', '-b', '64000', '-q', '127', tmp, dest]);
  fs.unlinkSync(tmp);
}

async function ensureRef(id, c) {
  // a character may reuse another's voice (`"voice": "99"`: playable 莉莎 is the dealer off duty)
  if (c.voice && c.voice !== id) {
    const shared = path.join(refDir, `${c.voice}.wav`);
    if (fs.existsSync(shared)) return fs.readFileSync(shared);
    return ensureRef(c.voice, script.characters[c.voice]);
  }
  const p = path.join(refDir, `${id}.wav`);
  if (fs.existsSync(p) && !args.includes('--redesign')) return fs.readFileSync(p);
  console.log(`designing voice ${id} ${c.name}`);
  const wav = await tts({
    model: 'mimo-v2.5-tts-voicedesign',
    messages: [
      { role: 'user', content: c.desc },
      { role: 'assistant', content: c.ref },
    ],
    audio: { format: 'wav' },
  });
  const p2 = polish(readWav(wav));
  const buf = writeWav(p2.rate, p2.samples);
  fs.writeFileSync(p, buf);
  return buf;
}

async function pool(items, n, fn) {
  let i = 0;
  await Promise.all(
    Array.from({ length: n }, async () => {
      while (i < items.length) {
        const k = i++;
        await fn(items[k], k);
      }
    }),
  );
}

if (args.includes('--repolish')) {
  // re-process every clip from its raw master without calling the API
  const man = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  let changed = 0;
  for (const cues of Object.values(man.chars))
    for (const list of Object.values(cues))
      for (const e of list) {
        // always start from the raw TTS master: never re-encode an already-compressed clip
        const master = path.join(masterDir, e.f.replace(/\.m4a$/, '.wav'));
        if (!fs.existsSync(master)) {
          console.warn(`${e.f}: no master, skipped (regenerate it with --force)`);
          continue;
        }
        const p = polish(readWav(fs.readFileSync(master)));
        encode(writeWav(p.rate, p.samples), path.join(outDir, e.f));
        e.d = Math.round(p.dur * 100) / 100;
        changed++;
      }
  fs.writeFileSync(manifestPath, JSON.stringify(man, null, 1));
  console.log(`repolished ${changed} clips`);
  process.exit(0);
}

const manifest = { version: 1, chars: {} };
const jobs = [];
for (const [id, c] of Object.entries(script.characters)) {
  if (only && !only.includes(id)) {
    if (old.chars[id]) manifest.chars[id] = old.chars[id];
    continue;
  }
  const ref = await ensureRef(id, c);
  const refHash = createHash('sha1').update(ref).digest('hex').slice(0, 10);
  const refUri = `data:audio/wav;base64,${ref.toString('base64')}`;
  manifest.chars[id] = {};
  for (const [cue, lines] of Object.entries(c.cues)) {
    manifest.chars[id][cue] = [];
    lines.forEach(([text, style], n) => {
      const file = `${id}/${cue}-${n}.m4a`;
      const hash = createHash('sha1').update(`${refHash}|${text}|${style}`).digest('hex').slice(0, 10);
      const prev = old.chars[id]?.[cue]?.find((x) => x.f === file);
      const entry = { f: file, d: prev?.d ?? 0, h: hash, t: text };
      manifest.chars[id][cue].push(entry);
      if (onlyFiles) {
        if (!onlyFiles.includes(file)) return;
      } else if (!force && prev?.h === hash && fs.existsSync(path.join(outDir, file))) return;
      jobs.push({ id, c, cue, text, style, file, entry, refUri });
    });
  }
}

console.log(`${jobs.length} lines to generate`);
const save = () => fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 1));
let done = 0;
const failed = [];
await pool(jobs, CONCURRENCY, async (j) => {
  try {
    const wav = await tts({
      model: 'mimo-v2.5-tts-voiceclone',
      messages: [
        { role: 'user', content: `${j.c.name}：${j.style}` },
        { role: 'assistant', content: j.text },
      ],
      audio: { format: 'wav', voice: j.refUri },
    });
    const master = path.join(masterDir, j.file.replace(/\.m4a$/, '.wav'));
    fs.mkdirSync(path.dirname(master), { recursive: true });
    fs.writeFileSync(master, wav);
    const p = polish(readWav(wav));
    encode(writeWav(p.rate, p.samples), path.join(outDir, j.file));
    j.entry.d = Math.round(p.dur * 100) / 100;
    done++;
    console.log(`[${done}/${jobs.length}] ${j.file} ${j.entry.d}s  ${j.text}`);
    save();
  } catch (e) {
    failed.push(j.file);
    j.entry.h = 'failed';
    console.error(`FAILED ${j.file}: ${e.message}`);
  }
});

// drop entries whose audio never got produced
for (const cues of Object.values(manifest.chars))
  for (const [cue, list] of Object.entries(cues)) cues[cue] = list.filter((x) => x.h !== 'failed' && fs.existsSync(path.join(outDir, x.f)));
save();
console.log(failed.length ? `done with ${failed.length} failures (re-run to retry): ${failed.join(', ')}` : 'all lines generated');
