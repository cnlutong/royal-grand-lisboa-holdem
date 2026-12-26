#!/usr/bin/env python3
"""Check every character WAV. Rebuild the fast voice index from reviewed takes only."""
import argparse
import array
import json
import math
from pathlib import Path
import re
import statistics
import subprocess
import sys
import wave

CLIENT = Path(__file__).resolve().parents[1] / "client-godot"
ROOT = CLIENT / "assets" / "voices"
INDEX = CLIENT / "scripts" / "fx" / "FastLines.gd"
CUES = ("bet", "raise", "reraise", "call", "fold", "check", "allin")
# In CUES order. Pairs are approved by ear, not the first two shortest clips.
PAIRS = {
    "zheng":       ((19, 74), (23, 77), (27, 80), (14, 15), (31, 32), (10, 11), (34, 85)),
    "shan-ya":     ((19, 75), (23, 77), (27, 81), (16, 71), (32, 82), (10, 12), (37, 86)),
    "chen-yao":    ((18, 21), (22, 25), (29, 28), (17, 72), (30, 31), (11, 12), (34, 86)),
    "da-run-fa":   ((18, 74), (23, 26), (27, 28), (15, 71), (30, 31), (11, 12), (34, 35)),
    "li-guorong":  ((19, 74), (23, 25), (27, 80), (15, 17), (30, 32), (10, 11), (34, 85)),
    "fukada":      ((18, 74), (22, 79), (27, 29), (14, 15), (30, 31), (10, 13), (34, 85)),
    "yume":        ((76, 20), (23, 25), (27, 81), (15, 71), (82, 84), (11, 13), (34, 85)),
}
SLUGS = ("zheng-haonan", "shan-ya", "chen-yao", "da-run-fa", "li-guorong", "fukada", "yume")


DEALER = {"deal": 0, "flop": 2, "turn": 0, "river": 0, "win": 1, "split": 0, "hurry": 2}


def loudness(path):
    command = ["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
               "-af", "ebur128=peak=true", "-f", "null", "-"]
    log = subprocess.run(command, capture_output=True, check=True, text=True).stderr
    return float(re.search(r"I:\s*(-?[0-9.]+) LUFS", log.split("Summary:")[-1]).group(1))


def dbfs(level):
    return 20 * math.log10(max(1, level) / 32768)


def inspect(path):
    with wave.open(str(path)) as clip:
        if clip.getnchannels() != 1 or clip.getsampwidth() != 2:
            raise ValueError(f"{path}: expected mono PCM16")
        count = clip.getnframes()
        rate = clip.getframerate()
        pcm = array.array("h", clip.readframes(count))
        if sys.byteorder == "big":
            pcm.byteswap()
        if not count or len(pcm) != count:
            raise ValueError(f"{path}: empty or truncated PCM")
    peak = max(map(abs, pcm))
    rms = math.sqrt(sum(x * x for x in pcm) / count)
    if peak >= 32767 or dbfs(rms) < -50:
        raise ValueError(f"{path}: check for clipping or silence")
    # Edge level catches hard cuts independently of the manifest duration.
    edge = max(abs(pcm[0]), abs(pcm[-1]))
    return count / rate, dbfs(rms), dbfs(peak), dbfs(edge)


def check(lufs):
    cast = json.loads((ROOT / "cast.json").read_text())
    output, reviewed = [], []
    total = available = 0
    for uid, (folder, pairs) in enumerate(PAIRS.items()):
        actor = cast[str(uid)]
        if actor["slug"] != SLUGS[uid]:
            raise ValueError(f"{uid}: character changed")
        bank = {}
        for cue, lines in actor["voices"].items():
            for line in lines:
                path = f"{folder}/{line['id']}.wav"
                if line["f"] != path:
                    raise ValueError(f"{path}: character/take mismatch")
                metrics = inspect(ROOT / path)
                total += 1
                if cue in CUES and metrics[0] <= (1.7 if cue == "allin" else 1.1):
                    available += 1
                    bank[cue, line["id"]] = (line["t"], *metrics)
        entry = {}
        for cue, pair in zip(CUES, pairs, strict=True):
            ids = [f"V{number:02}" for number in pair]
            if len(set(ids)) < 2:
                raise ValueError(f"{uid} {cue}: need two distinct takes")
            for take in ids:
                reviewed.append((uid, cue, take, *bank[cue, take]))
            entry[cue] = ids
        output.append(entry)
    print(f"{total} WAV, {available} short candidates, {len(reviewed)} reviewed, "
          f"{len(output)} actors × {len(CUES)} cues × 2")
    for pos, desc in [(4, "seconds"), (5, "RMS dBFS"), (6, "peak dBFS"), (7, "edge dBFS")]:
        values = [row[pos] for row in reviewed]
        print(f"{desc} {min(values):.3f} .. {max(values):.3f}")
    dealer = json.loads((ROOT / "manifest.json").read_text())["chars"]["99"]
    for cue, index in DEALER.items():
        line = dealer[cue][index]
        path = f"99/{cue}-{index}.wav"
        if line["f"] != path:
            raise ValueError(f"{path}: dealer take mismatch")
        reviewed.append((99, cue, f"{cue}-{index}", line["t"], *inspect(ROOT / path)))
    if lufs:
        for actor, folder in zip([*range(7), 99], [*PAIRS, "99"]):
            levels = [loudness(ROOT / folder / f"{row[2]}.wav") for row in reviewed if row[0] == actor]
            print(f"{folder} LUFS median {statistics.median(levels):.1f} "
                  f"range {min(levels):.1f} .. {max(levels):.1f}")
    return output, reviewed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="regenerate approved ID pairs")
    parser.add_argument("--report", type=Path, help="write audition and level table")
    parser.add_argument("--loudness", action="store_true", help="use FFmpeg EBU R128 meter")
    args = parser.parse_args()
    output, reviewed = check(args.loudness)
    rows = ["\t{" + ", ".join(f'"{key}": {json.dumps(value)}' for key, value in entry.items()) + "}"
            for entry in output]
    script = ("extends RefCounted\n## Generated by scripts/check-fast-voices.py --write. "
              "Indices are character IDs.\nconst TAKES := [\n" + ",\n".join(rows) + "\n]\n")
    script += "const DEALER := " + json.dumps(DEALER) + "\n"
    if args.write:
        INDEX.write_text(script)
    elif not INDEX.exists() or INDEX.read_text() != script:
        raise SystemExit("ERROR: FastLines.gd differs from reviewed ID pairs")
    print(f"PASS {len(reviewed)} reviewed clips including dealer, index matches")
    if args.report:
        with args.report.open("w") as out:
            print("# 极速短句逐条核验\n", file=out)
            print("角色见 cast.json，荷官 99 见 manifest.json。标签是原始清单文字。时长由 WAV 帧数和采样率计算，"
                  "全段 RMS、峰值、首末采样较高值均用 dBFS。听审方法和例外见同目录 README。\n", file=out)
            print("|角色|动作|录音|标签|秒|RMS|峰值|首末|", file=out)
            print("|--:|---|---|---|--:|--:|--:|--:|", file=out)
            for uid, cue, take, label, sec, rms, peak, edge in reviewed:
                print(f"|{uid}|{cue}|{take}|{label}|{sec:.3f}|{rms:.1f}|{peak:.1f}|{edge:.1f}|", file=out)


if __name__ == "__main__":
    main()
