"""Run full-table voice cycles against disposable local servers. CPU load is opt-in."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
WARNINGS = ("SCRIPT ERROR:", "unknown FFI handle", "native audio stream queue overflow", "failed to negotiate the publisher",
            "track_muted for unknown track sid", "track_unmuted for unknown track sid")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=0, help="additional busy CPU workers")
    parser.add_argument("--fast-exit", action="store_true", help="close immediately after 20 publications before the full table test")
    args = parser.parse_args()
    if not 0 <= args.workers < (os.cpu_count() or 1):
        parser.error("leave at least one CPU free")
    workers = []
    try:
        for _ in range(args.workers):
            workers.append(subprocess.Popen([sys.executable, "-c",
                "import time\nend=time.monotonic()+80\nwhile time.monotonic()<end: sum(range(50000))"]))
        result = subprocess.run(
            [os.getenv("GODOT", "godot"), "--headless", "--path", str(ROOT / "client-godot"),
             "res://tests/voice_chat.tscn"],
            env={**os.environ, "DP_TEST_VOICE": "1", "DP_VOICE_FULL": "1", "DP_VOICE_CYCLES": "1",
                 "DP_VOICE_OUTAGE": "0", "DP_VOICE_RECONNECT": "0",
                 "DP_VOICE_FAST_EXIT": "1" if args.fast_exit else "0"},
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=75)
        print(result.stdout, end="")
        if (result.returncode or any(marker in result.stdout for marker in WARNINGS)
                or (args.fast_exit and "20 immediate publisher disconnects OK" not in result.stdout)
                or "9 connected, 72 remote audio subscriptions" not in result.stdout
                or "Resume cycle 5 OK" not in result.stdout or "LiveKit table voice OK" not in result.stdout):
            raise SystemExit(1)
    finally:
        for worker in workers:
            worker.terminate()
            worker.wait()


if __name__ == "__main__":
    main()
