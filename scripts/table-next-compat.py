#!/usr/bin/env python3
"""Exercise 51112634 and working-tree clients and servers without touching live data."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess as sp
import sys
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "client-godot"
BASELINE = "51112634"
PAIRS = [("old", "current"), ("current", "old"), ("old", "old"), ("current", "current")]
ERROR = re.compile(r"SCRIPT ERROR|ERROR:|Assertion failed|Parse Error|Invalid access|\bFAIL\b")


def prepare(work, logs, version):
    root = work / version
    root.mkdir()
    files = ("backend/Cargo.lock", "backend/Cargo.toml", "backend/crates",
             "client-godot/scripts", "client-godot/scenes", "client-godot/project.godot")
    if version == "old":
        with sp.Popen(["git", "archive", BASELINE, *files], cwd=ROOT, stdout=sp.PIPE,
                      env=dict(os.environ, GIT_NO_LAZY_FETCH="1")) as archive:
            sp.run(["tar", "-xf", "-", "-C", root], stdin=archive.stdout, check=True)
            if archive.wait():
                raise RuntimeError(f"Local Git data for {BASELINE} required")
    else:
        for item in files:
            source = ROOT / item
            (root / item).parent.mkdir(exist_ok=True, parents=True)
            if source.is_dir():
                shutil.copytree(source, root / item)
            else:
                shutil.copyfile(source, root / item)
    test = root / "backend/crates/poker-core/tests/compat.rs"
    test.parent.mkdir(exist_ok=True)
    shutil.copyfile(ROOT / "scripts/table-next-compat-replay.rs", test)
    env = dict(os.environ, CARGO_TARGET_DIR=str(root / "target"), COMPAT_REPLAY=str(root / "replay.json"))
    print("Building", version, "offline", flush=True)
    with (logs / f"build-{version}.log").open("w") as log:
        for action, args in [("build", ["--bin", "poker-server"]),
                             ("test", ["-p", "poker-core", "--test", "compat", "--", "--nocapture"])]:
            sp.run(["cargo", action, "--offline", "--locked", "--release", "--jobs", "3", *args],
                   cwd=root / "backend", env=env, check=True, stdout=log, stderr=sp.STDOUT)
    return (root / "replay.json").read_bytes()


def isolated_client(source, project, port):
    """Clone imports locally. Neither Godot nor the script writes into the shared cache."""
    project.mkdir()
    for folder in ["scenes", "scripts"]:
        shutil.copytree(source / folder, project / folder)
    for item in ["assets", "addons", ".godot/imported"]:
        dst = project / item
        dst.parent.mkdir(exist_ok=True)
        if sys.platform == "darwin":
            sp.run(["cp", "-cR", CLIENT / item, dst], check=True)
        else:
            shutil.copytree(CLIENT / item, dst)
    for path in (CLIENT / ".godot").iterdir():
        if path.is_file():
            shutil.copyfile(path, project / ".godot" / path.name)
    for item in ["icon.svg", "icon.svg.import", "default_bus_layout.tres",
                 "tests/legacy_compat.tscn", "tests/legacy_compat.gd",
                 "tests/fixtures/pace_contract.json"]:
        (project / item).parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(CLIENT / item, project / item)
    name = f'config/name="DP-test-compat-{project.parent.name}-{port}"'
    config = (source / "project.godot").read_text()
    config, changes = re.subn(r"^config/name=.*", name, config, flags=re.M)
    if changes != 1:
        raise RuntimeError("Cannot isolate project settings")
    (project / "project.godot").write_text(config)
    for script, old, new in [
        ("AppSettings", 'if OS.has_feature("pc"):', "if false:"),
        ("AppSettings", "wss://game.hjxpj.win/ws", f"ws://127.0.0.1:{port}/ws"),
        ("NetworkClient", "\t\tstart_lan_discovery()", "\t\tpass"),
    ]:
        path = project / "scripts/autoload" / f"{script}.gd"
        body = path.read_text()
        if body.count(old) != 1:
            raise RuntimeError(f"Cannot isolate {script}")
        path.write_text(body.replace(old, new))


def run_pair(sandbox, logs, godot, client, server):
    port = 39780 + PAIRS.index((client, server))
    label = f"{client}-client-{server}-server"
    project = sandbox / label
    source = sandbox / client / "client-godot"
    isolated_client(source, project, port)
    home = project / "home"
    home.mkdir()
    env = dict(PATH=os.environ["PATH"], HOME=str(home), XDG_DATA_HOME=str(home),
               XDG_CONFIG_HOME=str(home), XDG_CACHE_HOME=str(home))
    server_env = dict(env, PORT=str(port), BIND_ADDR="127.0.0.1", LAN_BEACON="0",
                      PLAYER_DB=":memory:", HJXPJ_FAST_PACE="1", HJXPJ_CHARACTER_STYLE="1")
    with socket.socket() as check:
        check.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        check.bind(("127.0.0.1", port))
    print("Starting", label, "on loopback", port, flush=True)
    binary = sandbox / server / "target/release/poker-server"
    logfile = logs / f"{label}.log"
    with logfile.open("w") as log:
        proc = sp.Popen([binary], env=server_env, cwd=home, stdout=sp.DEVNULL, stderr=log)
        try:
            time.sleep(0.5)
            if proc.poll() is not None:
                raise RuntimeError(f"{label} server failed to start")
            result = sp.run([godot, "--headless", "--audio-driver", "Dummy",
                             "--path", project, "res://tests/legacy_compat.tscn",
                             "--", str(port), client, server], env=env, cwd=home,
                            timeout=150, stdout=log, stderr=sp.STDOUT)
        finally:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(5)
                except sp.TimeoutExpired:
                    proc.kill()
                    proc.wait()
    output = logfile.read_text()
    if result.returncode or ERROR.search(output) or "LEGACY COMPAT PASS" not in output:
        raise RuntimeError(f"{label} failed, see {logfile}")
    modes = ["normal", "fast"] if client == server == "current" else ["normal"]
    expected = {"ACK ignored room:create": 1, "ACK ignored room:join": 2 * len(modes),
                "CREDENTIAL JOIN": 2 * len(modes), "LEGACY QUOTE": 2}
    if client == server == "current":
        expected["STALE"] = 4
    elif client != server:
        expected["INCOMPATIBLE" if client == "old" else "UNSUPPORTED"] = 1
    for token, count in expected.items():
        if output.count(token) != count:
            raise RuntimeError(f"Incomplete {token} evidence, see {logfile}")
    for pace in modes:
        for seats in [6, 9]:
            if output.count(f"TABLE seats={seats} pace={pace} ") != 1:
                raise RuntimeError(f"Incomplete table evidence, see {logfile}")
    print(label, "PASS", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="Absolute path to Godot 4.8")
    parser.add_argument("--logs", type=Path, default=CLIENT / "build/table-close/compat",
                        help="Parent for a unique run directory")
    args = parser.parse_args()
    if not args.godot.is_absolute() or not os.access(args.godot, os.X_OK):
        parser.error("--godot must be an absolute executable path")
    if not (CLIENT / ".godot/imported").is_dir():
        parser.error("A prior Godot 4.8 asset import is required")
    args.logs.mkdir(exist_ok=True, parents=True)
    logs = Path(tempfile.mkdtemp(prefix="matrix-", dir=args.logs.resolve()))
    print("Evidence:", logs, flush=True)
    with tempfile.TemporaryDirectory(prefix="dp-next-compat-") as tmp:
        work = Path(tmp)
        with ThreadPoolExecutor(max_workers=2) as pool:
            old, current = pool.map(lambda v: prepare(work, logs, v), ["old", "current"])
            if not old or old != current:
                raise RuntimeError("Seeded six/nine-seat replay mismatch")
            digest = hashlib.sha256(old).hexdigest()
            print("Matching seeded replay SHA256", digest, flush=True)
            jobs = [pool.submit(run_pair, work, logs, args.godot, c, s) for c, s in PAIRS]
            for job in jobs:
                job.result()
    summary = (f"Baseline {BASELINE} vs working tree\n"
               f"Seeded 6/9 normal x2: cards, turns, deadlines and chips SHA256 {digest}\n"
               "4 client/server pairs, 8 normal and 2 fast tables PASS\n")
    (logs / "summary.log").write_text(summary)
    print(summary, end="")


if __name__ == "__main__":
    main()
