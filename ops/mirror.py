"""Local launch agent. Pull a consistent snapshot using the read-only SSH account."""
from datetime import datetime, timezone
from pathlib import Path
import os
import sqlite3
import subprocess
import tempfile

os.umask(0o077)
root = Path(__file__).resolve().parent
day = datetime.now(timezone.utc).strftime('%Y%m%d')
with tempfile.TemporaryDirectory(dir=root) as work:
    tmp = Path(work) / 'snapshot.db'
    with tmp.open('wb') as stream:
        subprocess.run(['/usr/bin/ssh', '-oBatchMode=yes', '-oStrictHostKeyChecking=yes',
                        '-oIdentitiesOnly=yes', '-oConnectTimeout=10', '-i', str(root/'reader'),
                        'hjsnapshot@10.0.0.70', 'latest'], stdout=stream, timeout=180, check=True)
    db = sqlite3.connect(tmp.as_uri()+'?mode=ro&immutable=1', uri=True)
    try:
        db.execute('pragma trusted_schema=off')
        if db.execute('pragma integrity_check').fetchall() != [('ok',)]:
            raise RuntimeError('invalid snapshot')
        db.execute('select id, chips from players limit 1')
    finally:
        db.close()
    tmp.replace(root / ('players-' + day + '.sqlite3'))
for older in sorted(root.glob('players-????????.sqlite3'))[:-28]:
    older.unlink()
