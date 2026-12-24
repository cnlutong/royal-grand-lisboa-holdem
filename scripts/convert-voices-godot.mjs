#!/usr/bin/env node
/**
 * Converts existing .m4a voice clips from packages/client/public/voices/
 * into Godot-native audio (.ogg via ffmpeg, or 24kHz WAV fallback via macOS afconvert)
 * under client-godot/assets/voices/ and emits a Godot-ready manifest.json.
 */
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const srcDir = path.join(rootDir, 'packages/client/public/voices');
const dstDir = path.join(rootDir, 'client-godot/assets/voices');

function hasBinary(cmd) {
  try {
    execFileSync('which', [cmd], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

function hasFfmpegLibvorbis() {
  if (!hasBinary('ffmpeg')) return false;
  try {
    const out = execFileSync('ffmpeg', ['-hide_banner', '-encoders'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    });
    return /\blibvorbis\b/.test(out);
  } catch {
    return false;
  }
}

const useFfmpeg = hasFfmpegLibvorbis();
const useAfconvert = !useFfmpeg && hasBinary('afconvert');

if (!useFfmpeg && !useAfconvert) {
  console.error('Error: Neither ffmpeg nor macOS afconvert found.');
  console.error('Install ffmpeg with: brew install ffmpeg');
  process.exit(1);
}

const targetExt = useFfmpeg ? '.ogg' : '.wav';
console.log(
  useFfmpeg
    ? 'Using ffmpeg -> Ogg Vorbis (96kbps, recommended for Android/iOS bundle size)'
    : 'ffmpeg not found; falling back to macOS afconvert -> 24kHz mono WAV (install ffmpeg for smaller .ogg files)',
);

const manifestPath = path.join(srcDir, 'manifest.json');
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
fs.mkdirSync(dstDir, { recursive: true });

// The five playable roles are installed from cast.json. Only dealer cues remain.
manifest.chars = { '99': manifest.chars['99'] };

let converted = 0;
let skipped = 0;

const force = process.argv.includes('--force');

/** Extract raw PCM payload from an afconvert WAVE_FORMAT_EXTENSIBLE file and write canonical 44-byte PCM WAV (tag=1). */
function normalizeToStandardPcmWav(filePath, sampleRate = 24000, channels = 1, bitsPerSample = 16) {
  const buf = fs.readFileSync(filePath);
  let offset = 12; // skip RIFF + size + WAVE
  let pcm = null;
  while (offset + 8 <= buf.length) {
    const id = buf.toString('ascii', offset, offset + 4);
    const chunkSize = buf.readUInt32LE(offset + 4);
    const dataStart = offset + 8;
    if (id === 'data') {
      pcm = buf.subarray(dataStart, Math.min(buf.length, dataStart + chunkSize));
      break;
    }
    offset = dataStart + chunkSize + (chunkSize % 2);
  }
  if (!pcm) return;

  const byteRate = sampleRate * channels * (bitsPerSample / 8);
  const blockAlign = channels * (bitsPerSample / 8);
  const header = Buffer.alloc(44);
  header.write('RIFF', 0, 'ascii');
  header.writeUInt32LE(36 + pcm.length, 4);
  header.write('WAVE', 8, 'ascii');
  header.write('fmt ', 12, 'ascii');
  header.writeUInt32LE(16, 16); // standard PCM fmt chunk size
  header.writeUInt16LE(1, 20); // WAVE_FORMAT_PCM = 1
  header.writeUInt16LE(channels, 22);
  header.writeUInt32LE(sampleRate, 24);
  header.writeUInt32LE(byteRate, 28);
  header.writeUInt16LE(blockAlign, 32);
  header.writeUInt16LE(bitsPerSample, 34);
  header.write('data', 36, 'ascii');
  header.writeUInt32LE(pcm.length, 40);
  fs.writeFileSync(filePath, Buffer.concat([header, pcm]));
}

for (const [charId, cues] of Object.entries(manifest.chars)) {
  for (const [cue, clips] of Object.entries(cues)) {
    for (const clip of clips) {
      const srcFile = path.join(srcDir, clip.f);
      const relOut = clip.f.replace(/\.m4a$/i, targetExt);
      const dstFile = path.join(dstDir, relOut);
      fs.mkdirSync(path.dirname(dstFile), { recursive: true });

      if (fs.existsSync(srcFile)) {
        const srcStat = fs.statSync(srcFile);
        const needConvert =
          force ||
          !fs.existsSync(dstFile) ||
          fs.statSync(dstFile).mtimeMs < srcStat.mtimeMs;
        if (needConvert) {
          if (useFfmpeg) {
            execFileSync(
              'ffmpeg',
              ['-y', '-i', srcFile, '-c:a', 'libvorbis', '-q:a', '3', '-ac', '1', dstFile],
              { stdio: 'ignore' },
            );
          } else {
            execFileSync(
              'afconvert',
              ['-f', 'WAVE', '-d', 'LEI16@24000', '-c', '1', srcFile, dstFile],
              { stdio: 'ignore' },
            );
            normalizeToStandardPcmWav(dstFile, 24000, 1, 16);
          }
          converted++;
        } else {
          skipped++;
        }
      }
      clip.f = relOut;
    }
  }
}

fs.writeFileSync(path.join(dstDir, 'manifest.json'), JSON.stringify(manifest, null, 2));
console.log(`Done! Converted: ${converted}, Up-to-date: ${skipped}, Format: ${targetExt}`);
