"""Remove unused, empty Godot privacy placeholders before building in Xcode."""
import plistlib
from pathlib import Path
import sys

path = Path(sys.argv[1])
info = plistlib.loads(path.read_bytes())
for name in ('Camera', 'Microphone', 'PhotoLibrary'):
    key = 'NS' + name + 'UsageDescription'
    if info.get(key) == '':
        del info[key]
path.write_bytes(plistlib.dumps(info, sort_keys=False))
