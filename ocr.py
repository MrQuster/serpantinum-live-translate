"""User-selected Wayland region to local text. No files, shell or clipboard."""
import ctypes
import json
import os
import re
import shutil
import signal
import subprocess
import sys


SOURCE_DATA = {
    "en": "eng", "ru": "rus", "uk": "ukr", "es": "spa", "de": "deu",
    "fr": "fra", "pt": "por", "pl": "pol", "it": "ita", "ja": "jpn",
    "ko": "kor", "zh-cn": "chi_sim", "tr": "tur", "ar": "ara",
}


class Failure(Exception):
    pass


def stop_with_parent():
    # This helper is single-threaded. On Linux, tie every child to the
    # helper so unloading the plugin also releases slurp's pointer grab.
    parent = os.getpid()
    prctl = ctypes.CDLL(None).prctl
    pr_set_pdeathsig = 1

    def arm():
        if prctl(pr_set_pdeathsig, signal.SIGTERM, 0, 0, 0) != 0 or os.getppid() != parent:
            os._exit(1)  # The parent may have exited between fork and prctl.

    return arm


def run(args, *, data=None, timeout=12):
    try:
        return subprocess.run(args, input=data, stdin=subprocess.DEVNULL if data is None else None,
                              stdout=subprocess.PIPE, preexec_fn=stop_with_parent(),
                              stderr=subprocess.PIPE, timeout=timeout, check=False,
                              env=dict(os.environ, OMP_THREAD_LIMIT="2"))
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Failure("timeout") from exc


def recognize(language, source="auto"):
    for tool in ("slurp", "grim", "tesseract"):
        if not shutil.which(tool):
            raise Failure(tool)
    listed = run(["tesseract", "--list-langs"])
    available = set(listed.stdout.decode(errors="replace").splitlines())
    if language == "auto":
        language = SOURCE_DATA.get(source.lower(), "auto")
    if language == "auto":
        languages = [x for x in ("eng", "rus", "ukr", "deu") if x in available]
        if not languages:
            languages = sorted(x for x in available if re.fullmatch("[a-z]{3}", x)
                               and x not in ("osd", "equ"))[:1]
    else:
        languages = language.split("+")
    if not languages or any(x not in available or not re.fullmatch("[a-z]{3}(?:_sim)?", x)
                            for x in languages):
        raise Failure("language")
    region = run(["slurp", "-f", "%x,%y %wx%h"], timeout=90)
    if region.returncode:
        cancelled = re.search(rb"\bcancell?ed\b", region.stderr, re.IGNORECASE)
        raise Failure("cancel" if cancelled else "capture")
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
        print(json.dumps({"text": recognize(*sys.argv[1:])}, ensure_ascii=False))
    except Failure as exc:
        print(json.dumps({"error": str(exc)}))
