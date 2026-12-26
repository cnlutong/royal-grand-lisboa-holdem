#!/usr/bin/env python3
"""Identify the *next deal* in the two archived reduced-motion movies.

Requires Python 3.12+ and FFmpeg. This compares only the recorded tail,
not the preceding hand. AAC, room reverb and the limiter change the PCM.
"""
import argparse
import array
import math
from pathlib import Path
import subprocess
import sys

CLIENT = Path(__file__).resolve().parents[1] / "client-godot"
RATE = 24000
START = 29 * RATE


def samples(path):
    p = subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-vn",
                                 "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-"])
    data = array.array("f", p)
    if sys.byteorder != "little":
        data.byteswap()
    return data.tolist()


def match(clip, reference, positions):
    # Use full recording energy so a brief accidental match cannot pass.
    energy = math.sumprod(clip, clip)
    best = (-1, 0)
    for offset in positions:
        ref = reference[:len(clip) - offset]
        part = clip[offset:offset + len(ref)]
        norm = math.sqrt(energy * math.sumprod(ref, ref))
        if norm:
            best = max(best, (math.sumprod(part, ref) / norm, offset))
    return best


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("video", type=Path, nargs="?", default=CLIENT / "build/table-next/video")
    args = parser.parse_args()
    baseline, product = (samples(args.video / f"{name}-normal-capture-reduced.mp4")[START:]
                         for name in ["baseline", "product"])
    if len(baseline) != len(product) or len(product) < RATE * 1.5:
        raise SystemExit("not a matched capture pair")
    # The next hand appears at frame 874 of the 30 fps movie. Allow one
    # frame either way for bus latency and AAC priming.
    fx = samples(CLIENT / "assets/sfx/deal.wav")
    origin = round(874 / 30 * RATE) - START
    radius = RATE // 30
    score, offset = match(product, fx, range(origin-radius, origin+radius))
    print(f"product deal.wav onset={29 + offset/RATE:.6f}s similarity={score:.4f}")
    delta = [a-b for a, b in zip(baseline, product)]
    # The voice and SFX start on the same event. Allow the high-pass
    # filter on Voice to shift the phase relative to SFX.
    positions = range(offset-8, offset+9)
    results = {}
    for path in sorted((CLIENT / "assets/voices/99").glob("deal-*.wav")):
        ref = samples(path)
        results[path.name] = [match(x, ref, positions)[0] for x in [baseline, product, delta]]
        a, b, d = results[path.name]
        print(f"{path.name} source={len(ref)/RATE:.3f}s captured={(len(delta)-offset)/RATE:.3f}s "
              f"baseline={a:.4f} product={b:.4f} difference={d:.4f}")
    voice = results["deal-6.wav"]
    if score < .9 or min(voice[0], voice[2]) < .7 or max(v[1] for v in results.values()) > .15:
        raise SystemExit("unrecognised tail")
    print("PASS next deal only: product deal SFX, baseline extra dealer deal-6. "
          "The archive ends before that line could finish.")


if __name__ == "__main__":
    main()
