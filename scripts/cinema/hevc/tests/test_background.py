"""Run without a device, Gradle daemon, signing material or real stage."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
import sys

SOURCE = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('hevc_background', SOURCE / 'background.py')
background = importlib.util.module_from_spec(spec)
spec.loader.exec_module(background)


class BackgroundExportTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.stage = Path(temp.name)
        self.props = self.stage / 'android/build/gradle.properties'
        self.props.parent.mkdir(parents=True)

    @unittest.skipUnless(sys.platform == "darwin", "macOS copy-on-write staging")
    def test_seed_is_isolated_and_selective(self):
        client = self.stage / "source"
        for name in ["assets/clip", "addons/file", ".godot/imported/file", "android/build/libs/file",
                     ".godot/export_credentials.cfg", "build/old.apk"]:
            f = client / name
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_bytes(b"fixture")
        background.seed_stage(client, self.stage)
        for name in ("assets/clip", "addons/file", ".godot/imported/file", "android/build/libs/file"):
            self.assertEqual((self.stage / name).read_bytes(), b"fixture")
        for name in (".godot/export_credentials.cfg", "build/old.apk"):
            self.assertFalse((self.stage / name).exists())
        (self.stage / "assets/clip").write_bytes(b"updated")
        background.seed_stage(client, self.stage)
        self.assertEqual((client / "assets/clip").read_bytes(), b"fixture")
        self.assertEqual((self.stage / "assets/clip").read_bytes(), b"updated")

    def test_isolated_settings(self):
        self.props.write_text('other=true\norg.gradle.jvmargs=-Dfile.encoding=UTF-8 -Xmx4536m '
                              '-XX:ActiveProcessorCount=12 -Dfoo=a\norg.gradle.workers.max=20\n')
        background.limit_gradle(self.stage)
        first = self.props.read_text()
        background.limit_gradle(self.stage)
        self.assertEqual(self.props.read_text(), first)
        for key in ('-Xmx', '-XX:ActiveProcessorCount=', 'org.gradle.workers.max='):
            self.assertEqual(first.count(key), 1)
        for flag in ('other=true', '-Dfile.encoding=UTF-8', '-Dfoo=a', '-Xmx1536m',
                     '-XX:ActiveProcessorCount=2', 'org.gradle.workers.max=2'):
            self.assertIn(flag, first)

    def test_empty_template(self):
        self.props.write_text('')
        background.limit_gradle(self.stage)
        self.assertIn('org.gradle.jvmargs=-Xmx1536m', self.props.read_text())

    def test_multiline_is_not_rewritten(self):
        source = 'org.gradle.jvmargs=-Xmx1g \\\n -Dfoo=a\n'
        self.props.write_text(source)
        with self.assertRaises(ValueError):
            background.limit_gradle(self.stage)
        self.assertEqual(self.props.read_text(), source)


if __name__ == '__main__':
    unittest.main()
