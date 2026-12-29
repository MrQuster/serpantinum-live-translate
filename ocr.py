"""User-selected Wayland region to local text. No files, shell or clipboard."""
import ctypes
import json
import os
import re
import shutil
import signal
import struct
import subprocess
import sys


SOURCE_DATA = {
    "en": "eng", "ru": "rus", "uk": "ukr", "es": "spa", "de": "deu",
    "fr": "fra", "pt": "por", "pl": "pol", "it": "ita", "ja": "jpn",
    "ko": "kor", "zh-cn": "chi_sim", "zh-tw": "chi_tra", "tr": "tur", "ar": "ara",
    "az": "aze", "bg": "bul", "bn": "ben", "fa": "fas", "hi": "hin", "hr": "hrv",
    "hy": "hye", "id": "ind", "nl": "nld", "sr": "srp", "vi": "vie",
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


def phrases(tsv, geometry, png):
    """Map Tesseract word boxes back to the global logical slurp rectangle."""
    if len(png) < 24 or png[12:16] != b"IHDR":
        raise Failure("capture")
    width, height = struct.unpack(">II", png[16:24])
    if not width or not height:
        raise Failure("capture")
    x, y, w, h = map(int, re.split("[, x]", geometry))
    sx, sy = w / width, h / height
    lines = {}
    for row in tsv.splitlines():
        fields = row.split("\t", 11)
        if len(fields) != 12 or fields[0] != "5" or not fields[-1].strip():
            continue
        try:
            left, top, dx, dy = map(int, fields[6:10])
        except ValueError:
            continue
        if not (0 <= left < left + dx <= width and 0 <= top < top + dy <= height):
            continue
        key = tuple(fields[1:5])
        lines.setdefault(key, []).append((left, top, left + dx, top + dy, fields[-1].strip()))

    boxes = []

    def emit(words):
        left = min(word[0] for word in words)
        top = min(word[1] for word in words)
        right = max(word[2] for word in words)
        bottom = max(word[3] for word in words)
        text = " ".join(word[4] for word in words)
        # Tesseract emits individual ideographs as words in TSV output.
        cjk = r"[\u3040-\u30ff\u3400-\u9fff]"
        text = re.sub(f"({cjk}) (?={cjk})", r"\1", text)
        boxes.append(dict(x=x + left * sx, y=y + top * sy, w=(right - left) * sx,
                          h=(bottom - top) * sy, text=text))

    for line in lines.values():
        # Keep reading order (including RTL), splitting distant columns.
        group = []
        for word in line:
            if group:
                last = group[-1]
                gap = max(word[0] - last[2], last[0] - word[2])
                if gap > 3 * max(last[3] - last[1], word[3] - word[1]):
                    emit(group)
                    group = []
            group.append(word)
        emit(group)
    if not boxes:
        raise Failure("empty")
    if len(boxes) > 100:
        raise Failure("size")
    return {"boxes": boxes, "region": dict(x=x, y=y, w=w, h=h)}


def recognize(language, source="auto", screen=False):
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
    if not languages or any(x not in available or not re.fullmatch("[a-z]{3}(?:_sim|_tra)?", x)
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
    command = ["tesseract", "stdin", "stdout", "-l", "+".join(languages)]
    if screen:
        command.extend(["--psm", "11", "tsv"])
    result = run(command, data=shot.stdout, timeout=35)
    if result.returncode:
        raise Failure("recognize")
    text = result.stdout.decode(errors="replace").strip()
    if screen:
        return phrases(text, geometry, shot.stdout)
    if not text:
        raise Failure("empty")
    return text


if __name__ == "__main__":
    try:
        screen_mode = sys.argv[1:2] == ["--screen"]
        data = recognize(*sys.argv[2:], screen=True) if screen_mode else {"text": recognize(*sys.argv[1:])}
        print(json.dumps(data, ensure_ascii=False))
    except Failure as exc:
        print(json.dumps({"error": str(exc)}))
