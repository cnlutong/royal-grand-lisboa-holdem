"""Limit concurrent local Mac HEVC test exports. Only edit the disposable stage."""
import re
import subprocess
from pathlib import Path


def limit_gradle(stage: Path) -> None:
    props = stage / 'android/build/gradle.properties'
    text = props.read_text()
    # Keep unrelated JVM flags (e.g. encoding, proxy and trust settings).
    key = 'org.gradle.jvmargs'
    match = re.search(r'(?m)^org\.gradle\.jvmargs[ \t]*=(.*)$', text)
    flags = match.group(1) if match else ''
    if flags.rstrip().endswith('\\'):
        raise ValueError('Unexpected multiline org.gradle.jvmargs in stage')
    flags = re.sub(r'(?<!\S)(?:-Xmx\S+|-XX:ActiveProcessorCount=\d+)(?!\S)', '', flags).strip()
    if match:
        text = text[:match.start()] + text[match.end():]
    text = re.sub(r'(?m)^org\.gradle\.workers\.max[ \t]*=.*$', '', text)
    args = f'{flags} -Xmx1536m -XX:ActiveProcessorCount=2'.strip()
    props.write_text(text.rstrip()+f'\n{key}={args}\norg.gradle.workers.max=2\n')


def seed_stage(client: Path, stage: Path) -> None:
    """Seed large, immutable inputs by copy-on-write before rsync on macOS."""
    # Do not clone the project root (build/ contains stage, .godot/ may
    # include credentials). Never hard-link mutable files into the stage.
    for rel in ('assets', 'addons', '.godot/imported', 'android/build/libs'):
        source, target = client / rel, stage / rel
        if not source.is_dir() or source.is_symlink() or target.exists() or target.is_symlink():
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        # cp -c falls back to copying on non-APFS volumes. A failed seed
        # is harmless: the regular sync always reconciles files afterwards.
        subprocess.run(['/bin/cp', '-cRp', source, target], check=False)
