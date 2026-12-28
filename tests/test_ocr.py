"""Exercise local OCR without touching a display or the clipboard."""
import subprocess
import unittest
from unittest.mock import patch

import ocr


def result(data=b"", code=0, error=b""):
    return subprocess.CompletedProcess([], code, data, error)


@patch("ocr.shutil.which", return_value="/tool")
@patch("ocr.subprocess.run")
class ScreenText(unittest.TestCase):
    def test_region_and_review(self, run, which):
        png = b"\x89PNG\r\n\x1a\n..."
        run.side_effect = [result(b"eng\nrus\n"), result(b"-80,13 20x45\n"), result(png),
                           result(" Пример\n".encode())]
        self.assertEqual(ocr.recognize("auto"), "Пример")
        calls = run.call_args_list
        self.assertEqual(calls[1].kwargs["stdin"], subprocess.DEVNULL)
        self.assertEqual(calls[2].args[0], ["grim", "-g", "-80,13 20x45", "-"])
        self.assertEqual(calls[3].kwargs["input"], png)
        self.assertEqual(calls[3].args[0][-1], "eng+rus")

    def test_no_shot_on_cancel_or_invalid_selection(self, run, which):
        for selection, error in [
                (result(code=1, error=b"selection cancelled\n"), "cancel"),
                (result(code=1, error=b"can't connect to Wayland"), "capture"),
                (result(code=1), "capture"), (result(b"0,0 9000x9000"), "size"),
                                 (result(b"unexpected"), "size")]:
            run.side_effect = [result(b"eng"), selection]
            with self.assertRaisesRegex(ocr.Failure, error):
                ocr.recognize("eng")

    def test_missing_language(self, run, which):
        run.return_value = result(b"eng")
        with self.assertRaisesRegex(ocr.Failure, "language"):
            ocr.recognize("rus")
        self.assertEqual(run.call_count, 1)

    def test_auto_uses_source_unless_overridden(self, run, which):
        languages = result(b"eng\nrus\ndeu\nchi_sim")
        for language, source, expected in (("auto", "de", "deu"), ("auto", "zh-CN", "chi_sim"),
                                           ("eng+rus", "de", "eng+rus")):
            run.side_effect = [languages, result(b"1,1 45x60"), result(b"\x89PNG\r\n\x1a\n"), result(b"im")]
            self.assertEqual(ocr.recognize(language, source), "im")
            self.assertEqual(run.call_args.args[0][-1], expected)

    def test_missing_source_does_not_guess_another_script(self, run, which):
        run.return_value = result(b"eng")
        with self.assertRaisesRegex(ocr.Failure, "language"):
            ocr.recognize("auto", "ru")
        self.assertEqual(run.call_count, 1)
