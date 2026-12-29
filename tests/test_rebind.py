import stat
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import rebind


class RebindTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name, "keybinds.lua")

    @patch.dict("os.environ", {"HYPRLAND_INSTANCE_SIGNATURE": "test"})
    def test_optional_reload_failure(self):
        for error in (FileNotFoundError(), rebind.subprocess.TimeoutExpired("hyprctl", 5)):
            with self.subTest(error=error), patch("rebind.subprocess.run", side_effect=error):
                self.assertFalse(rebind.reload_hyprland())

    def test_serpantinum_mod_conflict(self):
        for fallback, mod in [('"SUPER"', "SUPER"), ("'Control'", "CTRL")]:
            with self.subTest(fallback=fallback):
                self.path.write_text(
                    f"local mainMod = _G.mainMod or {fallback}\n"
                    'hl.bind(mainMod .. " + Q", hl.dsp.window.close())\n'
                )
                _, _, error, action = rebind.update_lua(self.path, [mod], "Q", False)
                self.assertEqual((error, action), ("conflict", "hl.dsp.window.close()"))

    def test_bind_before_module_return_and_clear(self):
        prefix = 'local M = {}\nfunction M.get() return "return" end\n-- return nil\n'
        for tail in ["return M", "return {\n  M\n}\n-- end of file\n", ""]:
            with self.subTest(tail=tail):
                self.path.write_text(prefix + tail)
                _, updated, _, _ = rebind.update_lua(self.path, ["SUPER"], "T", False)
                self.assertTrue(updated.startswith(prefix + "hl.bind("))
                self.assertTrue(updated.endswith(rebind.LUA_MARKER + "\n" + tail))
                self.path.write_text(updated)
                _, cleared, _, _ = rebind.update_lua(self.path, [], "", False)
                self.assertEqual(cleared, prefix + tail)

    def test_plugin_backup_and_mode(self):
        manual = self.path.with_suffix(".lua.bak")
        manual.write_text("manual backup")
        backup = self.path.with_suffix(".lua.mrquster.live-translate.bak")
        backup.symlink_to(manual)
        self.path.write_bytes(b"return M\r\n")
        for mode in (0o600, 0o640):
            with self.subTest(mode=mode):
                self.path.chmod(mode)
                original = self.path.read_bytes()
                updated = f"-- mode {mode}\nreturn M\n"
                result = rebind.write_atomic_with_backup(str(self.path), updated)
                self.assertEqual(Path(result), backup)
                self.assertEqual(backup.read_bytes(), original)
                self.assertEqual(self.path.read_text(), updated)
                self.assertEqual(manual.read_text(), "manual backup")
                for path in (self.path, backup):
                    self.assertEqual(stat.S_IMODE(path.stat().st_mode), mode)

    def test_failed_backup_keeps_config_and_removes_temp_file(self):
        self.path.write_text("original")
        with patch("rebind.os.replace", side_effect=PermissionError):
            with self.assertRaises(PermissionError):
                rebind.write_atomic_with_backup(str(self.path), "new")
        self.assertEqual(self.path.read_text(), "original")
        self.assertEqual(list(self.path.parent.iterdir()), [self.path])
