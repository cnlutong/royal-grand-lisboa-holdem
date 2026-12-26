"""Compare viewer traces exported by the pace_replay integration test."""
from pathlib import Path
import json
import sys


def load(root, scenario, mode):
    frames = json.loads((root / f"{scenario}-{mode}.json").read_text())
    for frame in frames:
        snap = frame["snapshot"]
        assert snap["config"].pop("paceMode", "normal") == mode
        snap.pop("presentationCue", None)
    return frames


def outcome(frames):
    states = []
    for frame in frames:
        snap = frame["snapshot"]
        for key in ["turnDeadline", "nextHandAt", "presentationDurationMs"]:
            snap.pop(key, None)
        for action in snap["actionLog"]:
            action.pop("id")
            action.pop("timestamp")
        states.append(snap)
    return states


if __name__ == "__main__":
    before, after = map(Path, sys.argv[1:])
    for name in ["cinema", "side", "fold", "check"]:
        base = load(before, name, "normal")
        normal, fast = (load(after, name, mode) for mode in ["normal", "fast"])
        assert normal == base, f"{name}: normal timeline changed"
        for run in (normal, fast):
            for frame in run:
                snap = frame["snapshot"]
                if snap["actingSeat"] is not None:
                    assert snap["turnDurationMs"] == 30000
                    assert snap["turnDeadline"] == 100000 + frame["at"] + 30000
        assert outcome(normal) == outcome(fast), f"{name}: outcomes changed"
        print(name, len(normal), normal[-1]["at"], fast[-1]["at"], "ms PASS")
