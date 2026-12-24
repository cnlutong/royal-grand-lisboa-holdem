"""Audit a completed LiveKit --dev text log without printing signaling payloads."""
import argparse
from collections import defaultdict
from datetime import datetime
import json
from pathlib import Path


def check(path, strict_close_sent=False):
    events = defaultdict(dict)
    warnings = []
    with path.open(errors="replace") as log:
        for number, line in enumerate(log, 1):
            parts = line.rstrip().split("\t", 5)
            if len(parts) != 6 or parts[4] not in (
                "received signal request", "finishing WS connection",
                "RTC session finishing", "error writing to websocket",
            ):
                continue
            stamp, _, _, _, message, payload = parts
            try:
                data = json.loads(payload)
                at = datetime.fromisoformat(stamp)
            except ValueError:
                raise SystemExit(f"{path}:{number} invalid LiveKit event") from None
            conn = data.get("connID")
            if message == "error writing to websocket":
                warnings.append((number, conn, at, str(data.get("error"))))
            elif conn and message == "received signal request":
                leave = data.get("request", {}).get("leave", {})
                if leave.get("reason") == "CLIENT_INITIATED" and leave.get("action") == "DISCONNECT":
                    events[conn]["leave"] = at
            elif conn and message == "finishing WS connection" and data.get("closedByClient") is True:
                events[conn]["close"] = at
            elif conn and message == "RTC session finishing":
                events[conn]["finish"] = at

    if not events and not warnings:
        raise SystemExit(f"{path} has no recognizable LiveKit disconnect events")
    review = pipes = closes = 0
    for number, conn, at, error in warnings:
        times = events.get(conn, {})
        # Allow reordered logging across goroutines, but never excuse an earlier
        # active-session failure just because the participant eventually left.
        if (len(times) == 3 and times["leave"] <= at
                and all(abs((t - at).total_seconds()) <= 1 for t in times.values())):
            if error.endswith("broken pipe"):
                pipes += 1
                continue
            if error == "websocket: close sent":
                closes += 1
                continue
        print(f"{path}:{number} review WebSocket write failure ({conn or 'unknown connection'})")
        review += 1
    print(f"{path} exit-time broken pipes={pipes}, close sent={closes}, review={review}")
    return review + (closes if strict_close_sent else 0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--strict-close-sent", action="store_true",
                        help="fail even on exit-time close sent warnings when testing the patched server")
    parser.add_argument("logs", nargs="+", type=Path)
    args = parser.parse_args()
    raise SystemExit(int(sum(check(path, args.strict_close_sent) for path in args.logs) > 0))
