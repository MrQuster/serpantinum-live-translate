"""Exercise the real QuickShell FileView against disposable history files."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("quickshell"), "QuickShell is required for FileView tests")
class HistoryStoreTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in ("History.js", "HistoryStore.qml", "HistoryFile.qml"):
            shutil.copyfile(ROOT / name, self.root / name)
        shutil.copyfile(ROOT / "tests/HistoryProbe.qml", self.root / "shell.qml")
        self.file = self.root / "private/history.json"
        self.file.parent.mkdir(mode=0o700)

    def run_store(self, action="read"):
        env = dict(os.environ, HOME=str(self.root), XDG_RUNTIME_DIR=str(self.root),
                   XDG_DATA_HOME=str(self.root), XDG_CACHE_HOME=str(self.root / "cache"),
                   QT_QPA_PLATFORM="offscreen", HISTORY_TEST_ACTION=action,
                   HISTORY_TEST_ROOT=str(self.root))
        env.pop("WAYLAND_DISPLAY", None)
        run = subprocess.run(["quickshell", "-p", str(self.root / "shell.qml")],
                             env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, timeout=10)
        self.assertEqual(run.returncode, 0, run.stdout)
        result = run.stdout.partition("HISTORY_TEST_RESULT ")[2]
        self.assertTrue(result, run.stdout)
        return json.JSONDecoder().raw_decode(result)[0]

    def test_first_use_then_favorite(self):
        self.assertTrue(self.run_store()["usable"])
        self.assertFalse(self.file.exists())
        self.run_store("record")
        self.assertTrue(self.run_store()["entries"][0]["star"])

    def test_damage_blocks_writes_until_clear(self):
        self.run_store("record")
        mixed = json.loads(self.file.read_text()) + [None]
        for broken in ("", "[", "{}", "[null]", json.dumps(mixed)):
            with self.subTest(broken=broken):
                self.file.write_text(broken)
                result = self.run_store("record")
                self.assertEqual(result["error"], "historyDamaged")
                self.assertFalse(result["usable"])
                self.assertEqual(self.file.read_text(), broken)
        self.assertTrue(self.run_store("clear")["usable"])
        self.assertEqual(json.loads(self.file.read_text()), [])
        self.run_store("record")
        self.assertTrue(self.run_store()["entries"][0]["star"])

    def test_io_error_cannot_be_cleared_as_corruption(self):
        self.file.mkdir()
        result = self.run_store("clear")
        self.assertEqual(result["error"], "historyError")
        self.assertFalse(result["usable"])
        self.assertTrue(self.file.is_dir())

    def test_disable_removes_favorites_and_blocks_new_writes(self):
        self.run_store("record")
        self.assertFalse(self.run_store("disable")["usable"])
        self.assertEqual(json.loads(self.file.read_text()), [])

    @unittest.skipIf(os.geteuid() == 0, "root bypasses directory permissions")
    def test_failed_reset_preserves_file(self):
        self.file.write_text("[")
        self.file.chmod(0o400)
        self.file.parent.chmod(0o500)
        try:
            result = self.run_store("clear")
            self.assertEqual(result["error"], "historyError")
            self.assertFalse(result["usable"])
            self.assertEqual(self.file.read_text(), "[")
        finally:
            self.file.parent.chmod(0o700)
