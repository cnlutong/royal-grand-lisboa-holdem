"""Generate user services without putting tunnel credentials in process arguments."""
import os
from pathlib import Path
import plistlib
import sys


def generate(root, output):
    output.mkdir(mode=0o700, parents=True, exist_ok=True)
    prefix = "win.hjxpj.game."
    for role, arguments in {
        "server": [root / "bin/poker-server"],
        "tunnel": [root / "bin/cloudflared", "tunnel", "--no-autoupdate", "run",
                   "--token-file", root / "etc/connector.token"],
        "backup": [sys.executable, root / "bin/backup.py", root / "data/players.sqlite3",
                   root / "backups"],
    }.items():
        label = prefix + role
        service = dict(Label=label, ProgramArguments=list(map(str, arguments)), Umask=0o077,
                       WorkingDirectory=str(root), RunAtLoad=True, ThrottleInterval=15,
                       StandardOutPath=str(root / ("logs/" + role + ".log")),
                       StandardErrorPath=str(root / ("logs/" + role + ".log")))
        if role == "backup":
            service.update(StartInterval=21600, ProcessType="Background")
        else:
            service["KeepAlive"] = True
        if role == "server":
            service["EnvironmentVariables"] = dict(
                BIND_ADDR="127.0.0.1", PORT="13001", LAN_BEACON="0",
                PLAYER_DB=str(root / "data/players.sqlite3"), RUST_LOG="info",
            )
        with (output / (label + ".plist")).open("wb") as stream:
            plistlib.dump(service, stream)


if __name__ == "__main__":
    os.umask(0o077)
    generate(Path(sys.argv[1]).resolve(), Path(sys.argv[2]))
