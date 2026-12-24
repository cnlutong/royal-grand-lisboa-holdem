"""Consistent, validated SQLite snapshots. Run as the game service user."""
from datetime import datetime, timezone
from pathlib import Path
import argparse
import os
import sqlite3
import tempfile


def snapshot(source, directory, keep, group_read=False):
    os.umask(0o077)
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    name = datetime.now(timezone.utc).strftime("players-%Y%m%dT%H%M%S%fZ.sqlite3")
    with tempfile.TemporaryDirectory(dir=directory) as work:
        temporary = Path(work) / name
        src = sqlite3.connect(source.resolve(strict=True).as_uri() + "?mode=ro", uri=True)
        dst = sqlite3.connect(temporary)
        try:
            src.backup(dst, pages=128)
            # Restoring an older snapshot must never revive revoked sessions.
            dst.execute("DROP TABLE IF EXISTS sessions")
            dst.commit()
            if dst.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise RuntimeError("SQLite integrity check failed")
            dst.execute("SELECT id, chips FROM players LIMIT 1")
        finally:
            dst.close()
            src.close()
        if group_read:
            temporary.chmod(0o640)
        temporary.replace(directory / name)
    for older in sorted(directory.glob("players-????????T????????????Z.sqlite3"))[:-keep]:
        if older.resolve() != source.resolve():
            older.unlink()
    print(name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("database", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--keep", type=int, default=28)
    parser.add_argument("--group-read", action="store_true")
    args = parser.parse_args()
    if args.keep < 1:
        parser.error("--keep must be positive")
    snapshot(args.database, args.destination, args.keep, args.group_read)
