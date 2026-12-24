"""Send only the most recent validated snapshot on stdout."""
from pathlib import Path
import shutil
import sys

latest = max(Path('/var/backups/hjxpj').glob('players-????????T????????????Z.sqlite3'))
if latest.is_symlink() or not latest.is_file():
    sys.exit(1)
with latest.open('rb') as stream:
    shutil.copyfileobj(stream, sys.stdout.buffer)
