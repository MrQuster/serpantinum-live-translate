import json
from pathlib import Path
import re
import unittest


class Catalogues(unittest.TestCase):
    def test_catalogues_and_placeholders(self):
        folder = Path(__file__).resolve().parents[1] / "i18n"
        codes = "ar az bg bn de en es fa fr hi hr hy id it ja ko nl pl pt ru sr tr ua vi zh zh_tw"
        self.assertEqual({f.stem for f in folder.glob("*.json")}, set(codes.split()))
        reference = json.loads((folder / "en.json").read_text())
        self.assertTrue({"historyDamaged", "historyError", "expand", "collapse"} <= reference.keys())
        for code in codes.split():
            data = json.loads((folder / (code + ".json")).read_text())
            self.assertEqual(set(data), set(reference), code)
            for key, expected in reference.items():
                with self.subTest(lang=code, key=key):
                    self.assertTrue(data[key].strip())
                    self.assertEqual(sorted(re.findall(r"{\w+}", expected)),
                                     sorted(re.findall(r"{\w+}", data[key])))
