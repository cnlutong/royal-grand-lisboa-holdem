#!/usr/bin/env python3
"""Verify offline Godot Voice samples against all approved source WAVs.

Use Python 3.12+ and a fresh output directory for this capture.

  mkdir -p "$OUT"
  DP_TEST_VOICE_PCM="$OUT" python3 scripts/verify-table-next.py \
      --logs "$OUT" fast_audio:--paced fast_audio:--paced-alt
  python3 scripts/table-next-audio-pcm.py "$OUT"
"""
import argparse
import array
import math
from pathlib import Path
import runpy
import sys
import wave

BANK = runpy.run_path(str(Path(__file__).with_name("check-fast-voices.py")))


def decode(kind, data):
    a = array.array(kind, data)
    if sys.byteorder == "big":
        a.byteswap()
    return a


def power(samples):
    return math.sumprod(samples, samples)


def inspect(source, capture):
    with wave.open(str(source), "rb") as wav:
        if (wav.getframerate(), wav.getsampwidth(), wav.getnchannels()) != (24000, 2, 1):
            raise ValueError(f"{source}: expected mono 24 kHz PCM16")
        src = [x / 32768 for x in decode("h", wav.readframes(wav.getnframes()))]
    dry = decode("f", capture.read_bytes())
    if not dry or dry[::2] != dry[1::2] or max(map(abs, dry)) >= 1:
        raise ValueError(f"{capture}: invalid mono mix or clipping")
    # Godot mixes 24 kHz into 48 kHz. Compare the original sample instants,
    # allowing only the initial mixer delay, never retiming the recording.
    actual = dry[::4].tolist()
    start = next((i for i, x in enumerate(actual) if x), -1)
    offsets = range(max(0, start - 128), min(start, len(actual)-len(src)) + 1)
    if not offsets:
        raise ValueError(f"{capture}: silent or too short")
    dot, lag = max((math.sumprod(src, actual[i:i+len(src)]), i) for i in offsets)
    similarity = dot / math.sqrt(power(src)*power(actual))
    gain = 10 * math.log10(power(actual)/power(src))
    # The last 100 ms of active speech is checked separately, including
    # the last voiced sample even when the file has trailing silence.
    end = max(i for i, x in enumerate(src) if abs(x) > .01) + 1
    tail = src[end-2400:end]
    heard = actual[lag+end-2400:lag+end]
    tail_match = math.sumprod(tail, heard) / math.sqrt(power(tail) * power(heard))
    return similarity, gain, tail_match, lag


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    results = {}
    errors = []
    for actor, (folder, pairs) in enumerate(BANK["PAIRS"].items()):
        target = -4 if actor in (5, 6) else 0
        for cue, takes in zip(BANK["CUES"], pairs, strict=True):
            for number in takes:
                name = f"{actor}-{cue}-V{number:02}.f32"
                source = BANK["ROOT"] / folder / f"V{number:02}.wav"
                match, db, tail, lag = inspect(source, args.directory / name)
                results[name] = (match, tail, abs(db-target))
                print(f"{name} similarity={match:.6f} gain={db:.4f}dB "
                      f"tail={tail:.6f} alignment={lag/24:.3f}ms")
                if match < .98 or abs(db-target) > .2 or tail < .90:
                    errors.append(name)
    if len(results) != 98 or set(results) != {p.name for p in args.directory.glob("*.f32")} or errors:
        raise SystemExit(f"Unexpected recording set or signal mismatch: {errors}")
    full, tail, error = zip(*results.values())
    print(f"PASS {len(results)} dry recordings: min similarity {min(full):.6f}, "
          f"min tail {min(tail):.6f}, max gain error {max(error):.4f} dB")


if __name__ == "__main__":
    main()
