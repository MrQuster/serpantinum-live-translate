"""User-selected Wayland region to local text. No files, shell or clipboard."""
import json
import os
import re
import shutil
import subprocess
import sys


class Failure(Exception):
    pass


def run(args, *, data=None, timeout=12):
    try:
        return subprocess.run(args, input=data, stdin=subprocess.DEVNULL if data is None else None,
                              stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, timeout=timeout, check=False,
                              env=dict(os.environ, OMP_THREAD_LIMIT="2"))
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Failure("timeout") from exc


def recognize(language):
    for tool in ("slurp", "grim", "tesseract"):
        if not shutil.which(tool):
            raise Failure(tool)
    listed = run(["tesseract", "--list-langs"])
    available = set(listed.stdout.decode(errors="replace").splitlines())
    if language == "auto":
        languages = [x for x in ("eng", "rus", "ukr", "deu") if x in available]
        if not languages:
            languages = sorted(x for x in available if re.fullmatch("[a-z]{3}", x)
                               and x not in ("osd", "equ"))[:1]
    else:
        languages = language.split("+")
    if not languages or any(x not in available or not re.fullmatch("[a-z]{3}", x)
                            for x in languages):
        raise Failure("language")
    region = run(["slurp", "-f", "%x,%y %wx%h"], timeout=90)
    if region.returncode:
        raise Failure("capture" if region.stderr.strip() else "cancel")
    geometry = region.stdout.decode("ascii", "replace").strip()
    match = re.fullmatch(r"-?\d+,-?\d+ (\d+)x(\d+)", geometry)
    if not match or not 0 < int(match[1]) * int(match[2]) <= 24000000:
        raise Failure("size")
    shot = run(["grim", "-g", geometry, "-"])
    if shot.returncode or not shot.stdout.startswith(b"\x89PNG\r\n\x1a\n"):
        raise Failure("capture")
    result = run(["tesseract", "stdin", "stdout", "-l", "+".join(languages)],
                 data=shot.stdout, timeout=35)
    if result.returncode:
        raise Failure("recognize")
    text = result.stdout.decode(errors="replace").strip()
    if not text:
        raise Failure("empty")
    return text


if __name__ == "__main__":
    try:
        print(json.dumps({"text": recognize(sys.argv[1])}, ensure_ascii=False))
    except Failure as exc:
        print(json.dumps({"error": str(exc)}))
