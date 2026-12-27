#!/usr/bin/env python3
"""Safely bind/unbind the Live Translate IPC hotkey in Hyprland config."""
import json
import os
import re
import subprocess
import sys

PLUGIN_ID = "mrquster.live-translate"
IPC_CMD = f"serpantinum plugin ipc {PLUGIN_ID} toggle"
MARKER = PLUGIN_ID
MOD_ORDER = ["SUPER", "CTRL", "ALT", "SHIFT"]
MOD_ALIASES = {
    "SUPER": "SUPER", "META": "SUPER", "WIN": "SUPER", "LOGO": "SUPER", "MOD4": "SUPER",
    "CTRL": "CTRL", "CONTROL": "CTRL", "MOD2": "CTRL",
    "ALT": "ALT", "MOD1": "ALT",
    "SHIFT": "SHIFT",
}
VALID_KEY = re.compile(r"^[A-Za-z0-9_]+$")


def fail(msg, **extra):
    out = {"ok": False, "error": msg}
    out.update(extra)
    print(json.dumps(out, ensure_ascii=False))
    sys.exit(0)


def parse_combo(raw):
    parts = [p.strip() for p in re.split(r"[+\s,]+", raw.strip()) if p.strip()]
    if not parts:
        return [], ""
    mods = []
    key = ""
    for p in parts:
        up = p.upper()
        if up in MOD_ALIASES and key == "":
            norm = MOD_ALIASES[up]
            if norm not in mods:
                mods.append(norm)
        elif key == "" and VALID_KEY.match(p):
            key = p.upper() if len(p) == 1 or up.startswith("F") and up[1:].isdigit() else p
        else:
            fail(f"Invalid hotkey: {raw}")
    if not key:
        fail("Press a non-modifier key")
    mods.sort(key=lambda m: MOD_ORDER.index(m))
    return mods, key


def normalize_combo(raw, main_mod="SUPER"):
    s = raw.replace("$mainMod", main_mod).replace("mainMod", main_mod)
    s = s.replace("..", "+").replace('"', "").replace("'", "")
    try:
        parts = [p.strip() for p in re.split(r"[+\s,]+", s.strip()) if p.strip()]
        mods = []
        key = ""
        for p in parts:
            up = p.upper()
            if up in MOD_ALIASES and key == "":
                norm = MOD_ALIASES[up]
                if norm not in mods:
                    mods.append(norm)
            elif key == "":
                key = up
        if not key:
            return ""
        mods.sort(key=lambda m: MOD_ORDER.index(m))
        return " + ".join(mods + [key])
    except Exception:
        return ""


def detect_main_mod(text):
    m = re.search(r'(?m)^\s*(?:local\s+)?\$?mainMod\s*=\s*["\']?([A-Za-z0-9_]+)["\']?', text)
    if m:
        return MOD_ALIASES.get(m.group(1).upper(), m.group(1).upper())
    return "SUPER"


def write_atomic(path, content):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(content)
    os.replace(tmp, path)


def find_config():
    home = os.path.expanduser("~")
    candidates = [
        ("lua", os.path.join(home, ".config", "hypr", "config", "keybinds.lua")),
        ("conf", os.path.join(home, ".config", "hypr", "hyprland.conf")),
    ]
    for kind, path in candidates:
        if os.path.isfile(path):
            return kind, path
    return None, None


def update_lua(path, mods, key, replace_conflict):
    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    full_text = "".join(lines)
    main_mod = detect_main_mod(full_text)
    target_norm = " + ".join(mods + [key.upper()]) if key else ""
    new_lines = []
    bind_re = re.compile(r'^\s*hl\.bind\(\s*([^,]+?)\s*,\s*(.+?)\s*\)\s*(?:--.*)?$')

    for line in lines:
        if MARKER in line:
            continue
        if target_norm:
            m = bind_re.match(line.rstrip("\n"))
            if m:
                lhs_norm = normalize_combo(m.group(1), main_mod)
                if lhs_norm == target_norm:
                    if not replace_conflict:
                        return None, m.group(2).strip()
                    continue
        new_lines.append(line)

    if target_norm:
        combo_str = " + ".join(mods + [key])
        bind_line = f'hl.bind("{combo_str}", hl.dsp.exec_cmd("{IPC_CMD}"), {{ locked = true }}) -- {MARKER}\n'
        if new_lines and not new_lines[-1].endswith("\n"):
            new_lines[-1] += "\n"
        new_lines.append(bind_line)

    return "".join(new_lines), ""


def update_conf(path, mods, key, replace_conflict):
    with open(path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    full_text = "".join(lines)
    main_mod = detect_main_mod(full_text)
    target_norm = " + ".join(mods + [key.upper()]) if key else ""
    new_lines = []
    bind_re = re.compile(r'^\s*bind[a-z]*\s*=\s*([^,]*),\s*([^,]*),\s*(.+?)\s*(?:#.*)?$')

    for line in lines:
        if MARKER in line:
            continue
        if target_norm:
            m = bind_re.match(line.rstrip("\n"))
            if m:
                lhs_norm = normalize_combo(f"{m.group(1)} + {m.group(2)}", main_mod)
                if lhs_norm == target_norm:
                    if not replace_conflict:
                        return None, m.group(3).strip()
                    continue
        new_lines.append(line)

    if target_norm:
        mod_str = " ".join(mods)
        bind_line = f"bind = {mod_str}, {key}, exec, {IPC_CMD} # {MARKER}\n"
        if new_lines and not new_lines[-1].endswith("\n"):
            new_lines[-1] += "\n"
        new_lines.append(bind_line)

    return "".join(new_lines), ""


def reload_hyprland():
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return False
    res = subprocess.run(["hyprctl", "reload"], capture_output=True, text=True, timeout=5)
    return res.returncode == 0


def main():
    args = sys.argv[1:]
    replace_conflict = False
    clear = False
    combo_args = []

    for a in args:
        if a == "--replace":
            replace_conflict = True
        elif a == "--clear":
            clear = True
        else:
            combo_args.append(a)

    kind, path = find_config()
    if not path:
        fail("no_config", cmd=IPC_CMD)

    if clear:
        mods, key = [], ""
    else:
        raw = " ".join(combo_args).strip()
        if not raw:
            fail("Empty hotkey")
        mods, key = parse_combo(raw)

    updater = update_lua if kind == "lua" else update_conf
    updated, conflict = updater(path, mods, key, replace_conflict)
    if conflict:
        fail("conflict", conflict=conflict, combo=" + ".join(mods + [key]), file=path)

    write_atomic(path, updated)
    reloaded = reload_hyprland()
    print(json.dumps({
        "ok": True,
        "file": path,
        "combo": " + ".join(mods + [key]) if key else "",
        "reloaded": reloaded,
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
