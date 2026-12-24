"""Create an offline restore candidate, applying deletions from the newest database."""
import argparse
import sqlite3
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("snapshot", type=Path)
parser.add_argument("latest", type=Path, help="Stopped live database or latest validated copy with deletion records")
parser.add_argument("output", type=Path, help="Must be a new path")
args = parser.parse_args()


def readonly(path):
    return sqlite3.connect(path.resolve(strict=True).as_uri() + "?mode=ro", uri=True)


with readonly(args.latest) as latest, readonly(args.snapshot) as old:
    removed = latest.execute("SELECT id FROM deleted_players").fetchall()
    # Reserve IDs allocated after the snapshot, including accounts lost in rollback.
    high = latest.execute("SELECT coalesce(max(id),0) FROM players").fetchone()[0]
    with args.output.open("xb") as file:
        args.output.chmod(0o600)
    try:
        with sqlite3.connect(args.output) as dest:
            old.backup(dest)
            dest.execute("PRAGMA secure_delete=ON")
            dest.execute("DROP TABLE IF EXISTS sessions")
            dest.execute("CREATE TABLE IF NOT EXISTS deleted_players(id INTEGER PRIMARY KEY)")
            dest.executemany("INSERT OR IGNORE INTO deleted_players VALUES(?)", removed)
            dest.execute("INSERT OR IGNORE INTO deleted_players SELECT ? WHERE ? > coalesce((SELECT max(id) FROM players),0)", (high, high))
            dest.execute("DELETE FROM recovery WHERE player IN (SELECT id FROM deleted_players)")
            dest.execute("DELETE FROM players WHERE id IN (SELECT id FROM deleted_players)")
            if dest.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise RuntimeError("SQLite integrity check failed")
    except Exception:
        args.output.unlink(missing_ok=True)
        raise
