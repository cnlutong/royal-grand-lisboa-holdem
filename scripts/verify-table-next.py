#!/usr/bin/env python3
"""Isolated Godot scene runner. Requires a Godot 4.8 import and local Cargo cache."""
import argparse
import contextlib
import json
import os
from pathlib import Path
import re
import shutil
import socket
import sys
import subprocess as sp
import tempfile
import time
import zlib

ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "client-godot"
DEFAULTS = """
quick_play table_defaults frame_rate scroll_edge selection_slide wager board_flip showdown_flip table_layout table_motion table_pilot table_playback
table_sound dealer room_transition cast navigation pace_contract pace_guard
action_intent action_wire fast_table fast_audio turn_haptics interrupt_voice voice_mix showdown_focus
table_link table_readability public_equity bot_table
""".split()
NETWORK = ["network_recovery", "weak_link", "pace_fault", "pace_network", "pace_background"]
ERROR = re.compile(r"SCRIPT ERROR|ERROR:|Assertion failed|Parse Error|Invalid access|\bFAIL\b|\b[1-9]\d* failures(?![=])|failures[ =]+[1-9]")
OK = re.compile(r"\bPASS\b|\b0 failures|failures[ =]+0\b", re.I)


def isolated(project):
    if not (CLIENT / ".godot/imported").is_dir():
        raise SystemExit("Import client-godot with Godot 4.8 in a sandbox first")
    for item in ["assets", "addons", "icon.svg", "icon.svg.import", "default_bus_layout.tres", "scenes", "tests"]:
        (project / item).symlink_to(CLIENT / item)
    cache = project / ".godot"
    cache.mkdir()
    for item in (CLIENT / ".godot").iterdir():
        if item.name == "imported":
            (cache / item.name).symlink_to(item)
        elif item.is_file():
            shutil.copyfile(item, cache / item.name)
    shutil.copytree(CLIENT / "scripts", project / "scripts")
    original = (CLIENT / "project.godot").read_text()
    name = f'config/name="DP-test-{project.name}"'
    config = re.sub(r"^config/name=.*", name, original, flags=re.M)
    assert name in config
    (project / "project.godot").write_text(config)
    settings = project / "scripts/autoload/AppSettings.gd"
    src = settings.read_text()
    assert 'if OS.has_feature("pc"):' in src and "wss://game.hjxpj.win/ws" in src
    settings.write_text(src.replace('if OS.has_feature("pc"):', "if false:", 1)
                        .replace("wss://game.hjxpj.win/ws", "ws://127.0.0.1:39671/ws"))
    network = project / "scripts/autoload/NetworkClient.gd"
    src = network.read_text()
    assert "\t\tstart_lan_discovery()" in src
    network.write_text(src.replace("\t\tstart_lan_discovery()", "\t\tpass"))
    home = project / "home"
    home.mkdir()
    return dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home), XDG_CONFIG_HOME=str(home), XDG_CACHE_HOME=str(home))


@contextlib.contextmanager
def process(command, **kwargs):
    proc = sp.Popen(command, cwd=ROOT, **kwargs)
    try:
        time.sleep(0.5)
        if proc.poll() is not None:
            raise RuntimeError(f"Local process failed to start: {command[0]}")
        yield proc
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except sp.TimeoutExpired:
                proc.kill()
                proc.wait()


def run(project, env, name, args):
    scene, *params = name.split(":")
    if not re.fullmatch(r"[a-z0-9_]+", scene) or not (project / f"tests/{scene}.tscn").is_file():
        raise SystemExit(f"Unknown scene: {scene}")
    command = [os.getenv("GODOT", "godot"), "--headless", "--path", project, f"res://tests/{scene}.tscn", "--", *params]
    try:
        result = sp.run(command, env=env, text=True, stdout=sp.PIPE, stderr=sp.STDOUT, timeout=220)
        output, code = result.stdout, result.returncode
    except sp.TimeoutExpired as exc:
        output, code = (exc.stdout or b"").decode(errors="replace") + "\nTIMEOUT", 124
    passed = not code and OK.search(output) and not ERROR.search(output)
    if args.logs:
        args.logs.mkdir(exist_ok=True, parents=True)
        (args.logs / (re.sub("[^a-zA-Z0-9_-]", "-", name) + ".log")).write_text(output)
    if not passed or not args.logs:
        print(output, flush=True)
    print(name, "PASS" if passed else "FAILED", "exit", code, flush=True)
    return bool(passed)


def check_capture(manifest: Path) -> int:
    """Validate the saved evidence independently of lossy stdout/logcat."""
    try:
        report = json.loads(manifest.read_text())
        tags = ["ready", "raise", "flop", "showdown"]
        if report["frames"] != tags or not manifest.name.endswith("-capture.json"):
            raise ValueError("expected four ordered readbacks and a *-capture.json manifest")
        for flag in ("focus", "interactive", "silver", "gold"):
            if report[flag] is not True:
                raise ValueError(f"{flag} missing at capture")
        if report["sent"] != [{"turnId": 1, "type": "call"}]:
            raise ValueError("expected exactly one call on turn 1")
        if not (report["crossings"] > 0 and report["gap"] > 0):
            raise ValueError("missing or overlapping chip flight")
        prefix = manifest.name.removesuffix("capture.json")
        if "threads" in report or prefix == "android-" or sys.platform == "darwin":
            checks = report["threads"]
            if [c["case"] for c in checks] != ["fast", "leave", "account", "stop"]:
                raise ValueError("incomplete cancellation coverage")
            if checks[1]["active"] or not any(c["active"] for c in checks):
                raise ValueError("need both an active load and an unclaimed result")
            if any(not c["ok"] or c["pending"] or c["cache"] for c in checks):
                raise ValueError("cancelled dealer load retained")
        dimensions = set()
        images = set()
        for tag in tags:
            data = manifest.with_name(prefix + tag + ".png").read_bytes()
            if not data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") or not data.endswith(b"IEND\xaeB`\x82"):
                raise ValueError(f"invalid or truncated {tag} PNG")
            dimensions.add(data[16:24])
            images.add(data)
            offset = 8
            while offset < len(data):
                end = offset + 8 + int.from_bytes(data[offset:offset+4], "big")
                if end + 4 > len(data) or zlib.crc32(data[offset+4:end]) != int.from_bytes(data[end:end+4], "big"):
                    raise ValueError(f"damaged {tag} PNG at offset {offset}")
                offset = end + 4
        if len(dimensions) != 1 or len(images) != len(tags):
            raise ValueError("duplicate or mismatched screenshots")
    except (OSError, ValueError, TypeError, KeyError) as err:
        print("Capture FAILED", err)
        return 1
    print("Capture PASS", manifest)
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--network", action="store_true", help="start a disposable loopback server and fault proxy")
    parser.add_argument("--legacy-binary", type=Path, help="run pace_network against a local pre-change server")
    parser.add_argument("--playtest", choices=["A","B"], help="start an interactive, temporary offline practice server and game")
    views = parser.add_mutually_exclusive_group()
    views.add_argument("--review", type=Path, help="directory of viewer traces from pace_replay")
    views.add_argument("--render", type=Path, help="render one full cinema trace, e.g. cinema-fast.json")
    views.add_argument("--check-capture", type=Path, help="verify a saved *-capture.json and its four sibling PNGs")
    parser.add_argument("--render-test", action="append", choices=["mute", "reduced", "check_sound", "loop", "short", "soak", "profile", "buffered", "live", "entry", "overlay", "fixed_cast", "capture"], default=[])
    parser.add_argument("--mode", choices=["normal","fast"], default="normal")
    parser.add_argument("--record", type=Path, help="write the replay to an AVI file")
    parser.add_argument("--logs", type=Path)
    parser.add_argument("scenes", nargs="*")
    args = parser.parse_args()
    network = args.network or args.legacy_binary or args.playtest
    if args.check_capture:
        if network or args.scenes or args.render_test or args.record:
            parser.error("--check-capture only reads saved evidence")
        return check_capture(args.check_capture)
    if (args.render or args.review) and (network or args.scenes):
        parser.error("Render and review use offline traces only")
    if args.render_test and not args.render:
        parser.error("--render-test requires --render")
    durations = {"loop", "short", "soak"}.intersection(args.render_test)
    if len(durations) > 1 or (durations and args.record):
        parser.error("Choose one duration and record only single hands")
    if "live" in args.render_test and "buffered" in args.render_test:
        parser.error("Choose either synchronous live output or buffered output")
    if "capture" in args.render_test:
        if "fixed_cast" not in args.render_test:
            args.render_test.append("fixed_cast")
        if durations or args.record or args.render.name != "cinema-normal.json":
            parser.error("Capture needs one unrecorded cinema-normal.json hand")
        if not args.logs:
            parser.error("Choose --logs DIRECTORY to keep the four capture PNGs")
        if "profile" not in args.render_test:
            args.render_test.append("profile")
    if "overlay" in args.render_test and (args.record or "loop" not in durations or sys.platform != "darwin"):
        parser.error("Window cover checks require macOS, --render-test loop and no recording")
    if args.record and not (args.render or args.review):
        parser.error("--record requires --render or --review")
    if "check_sound" in args.render_test and ("loop" in durations or "mute" in args.render_test):
        parser.error("Sound checks require an unmuted, real-time hand")
    scenes = args.scenes or (NETWORK if network else DEFAULTS)
    if args.legacy_binary:
        scenes = ["pace_network:--legacy"]
    if not network and any(scene.split(":")[0] in NETWORK for scene in scenes):
        parser.error("Use --network for network scenes")
    with tempfile.TemporaryDirectory(prefix="table-next-") as tmp, contextlib.ExitStack() as stack:
        project = Path(tmp)
        env = isolated(project)
        if "capture" in args.render_test:
            args.logs.mkdir(exist_ok=True, parents=True)
            env["DP_CAPTURE_DIR"] = str(args.logs.resolve())
        if args.review or args.render:
            command = [os.getenv("GODOT","godot"), "--path", project]
            if args.record:
                command += ["--write-movie", args.record.resolve(), "--fixed-fps", "30", "--quit-after", "2100"]
            if args.review:
                command += ["res://tests/pace_review.tscn", "--", args.review.resolve(), args.mode]
                marker = "PACE REVIEW PASS checkpoints=10"
            else:
                command += ["res://tests/pace_render.tscn", "--", args.render.resolve(), *args.render_test]
                marker = "PACE RENDER PASS"
            timeout = 2400 if "soak" in durations else 165
            result = sp.run(command, env=env, text=True, stdout=sp.PIPE, stderr=sp.STDOUT, timeout=timeout)
            print(result.stdout)
            if result.returncode or ERROR.search(result.stdout) or marker not in result.stdout:
                return 1
            if "capture" in args.render_test:
                return check_capture(args.logs / "pace-capture.json")
            return 0
        if network:
            for port in (39671, 39672):
                with socket.socket() as sock:
                    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                    sock.bind(("127.0.0.1", port))
            if not args.legacy_binary:
                build = ["cargo", "build", "--locked", "--offline", "--bin", "poker-server"]
                if args.playtest == "B":
                    build += ["--features", "poker-core/pace-trial-b", "--target-dir", project / "trial"]
                sp.run(build, cwd=ROOT / "backend", check=True, timeout=420)
            binary = args.legacy_binary.resolve() if args.legacy_binary else ROOT / "backend/target/debug/poker-server"
            if args.playtest == "B":
                binary = project / "trial/debug/poker-server"
            server_env = dict(env, PORT="39671", BIND_ADDR="127.0.0.1", LAN_BEACON="0", PLAYER_DB=":memory:",
                              HJXPJ_FAST_PACE="1", HJXPJ_CHARACTER_STYLE="1")
            for key in list(server_env):
                if key.startswith("LIVEKIT_"):
                    del server_env[key]
            stack.enter_context(process([binary], env=server_env))
            if args.playtest:
                return sp.call([os.getenv("GODOT","godot"), "--path", project], env=env)
            if any(name in ("weak_link", "pace_fault") for name in scenes):
                stack.enter_context(process(["node", "scripts/weak-link.mjs"], env=env))
        results = []
        for i, name in enumerate(scenes):
            # A previous scene may have left a valid login on either port.
            # Isolate all per-user settings and tokens, even on a shared test server.
            case = project / f"{project.name}-{i}"
            case.mkdir()
            results.append(run(case, isolated(case), name, args))
        print(f"{sum(results)}/{len(results)} scenes passed")
        return int(not all(results))


if __name__ == "__main__":
    raise SystemExit(main())
