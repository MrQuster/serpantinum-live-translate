#!/usr/bin/env python3
"""Safely bind/unbind the Live Translate IPC hotkey in Hyprland config."""
import glob
import json
import os
import re
import stat
import subprocess
import sys
import tempfile

PLUGIN_ID = "mrquster.live-translate"
IPC_CMD = f"serpantinum plugin ipc {PLUGIN_ID} toggle"
LUA_MARKER = f"-- {PLUGIN_ID}:managed"
CONF_MARKER = f"# {PLUGIN_ID}:managed"
MOD_ORDER = ["SUPER", "CTRL", "ALT", "SHIFT"]
NON_SHIFT_MODS = {"SUPER", "CTRL", "ALT"}
MOD_ALIASES = {
    "SUPER": "SUPER", "META": "SUPER", "WIN": "SUPER", "LOGO": "SUPER", "MOD4": "SUPER",
    "CTRL": "CTRL", "CONTROL": "CTRL", "MOD2": "CTRL",
    "ALT": "ALT", "MOD1": "ALT",
    "SHIFT": "SHIFT",
}
VALID_KEY = re.compile(r"^[A-Za-z0-9_]+$")
FKEY_RE = re.compile(r"^F([1-9]|1[0-2])$")


def fail(msg, **extra):
    out = {"ok": False, "error": msg}
    out.update(extra)
    print(json.dumps(out, ensure_ascii=False))
    sys.exit(0)


def parse_combo(raw):
    parts = [p.strip() for p in re.split(r"[+\s,_]+", raw.strip()) if p.strip()]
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
            key = p.upper() if len(p) == 1 or FKEY_RE.match(up) else p
        else:
            fail(f"Invalid hotkey: {raw}")
    if not key:
        fail("Press a non-modifier key")
    if not FKEY_RE.match(key.upper()) and not any(m in NON_SHIFT_MODS for m in mods):
        fail("need_modifier")
    mods.sort(key=lambda m: MOD_ORDER.index(m))
    return mods, key


def normalize_combo(raw, main_mod="SUPER"):
    s = raw.replace("$mainMod", main_mod).replace("mainMod", main_mod)
    s = s.replace("..", "+").replace('"', "").replace("'", "").replace("_", "+")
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


def detect_main_mod(text):
    m = re.search(
        r'(?m)^\s*(?:local\s+)?\$?mainMod\s*=\s*'
        r'(?:_G\.mainMod\s+or\b\s*)?["\']?([A-Za-z0-9_]+)\b(?!\.)', text,
    )
    if m:
        return MOD_ALIASES.get(m.group(1).upper(), m.group(1).upper())
    return "SUPER"


def lua_paren_delta(line):
    """Count '(' minus ')' outside Lua strings and single-line comments."""
    depth = 0
    i = 0
    n = len(line)
    in_str = None
    while i < n:
        ch = line[i]
        if in_str:
            if ch == "\\":
                i += 2
                continue
            if ch == in_str:
                in_str = None
        else:
            if ch == "-" and i + 1 < n and line[i + 1] == "-":
                break
            if ch in ("'", '"'):
                in_str = ch
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
        i += 1
    return depth


def is_managed_line(line, kind):
    marker = LUA_MARKER if kind == "lua" else CONF_MARKER
    return line.rstrip("\r\n").rstrip().endswith(" " + marker)


def collect_lua_files(entry_path):
    files = []
    seen = set()
    base_dir = os.path.dirname(entry_path)

    def walk(path):
        real = os.path.realpath(path)
        if real in seen or not os.path.isfile(real):
            return
        seen.add(real)
        files.append(path)
        try:
            with open(real, "r", encoding="utf-8") as f:
                text = f.read()
        except OSError:
            return
        for m in re.finditer(r'require\s*\(\s*["\']([^"\']+)["\']\s*\)', text):
            rel = m.group(1).replace(".", "/")
            if not rel.endswith(".lua"):
                rel += ".lua"
            walk(os.path.join(base_dir, rel))

    walk(entry_path)
    return files


def collect_conf_files(entry_path):
    files = []
    seen = set()

    def walk(path):
        real = os.path.realpath(path)
        if real in seen or not os.path.isfile(real):
            return
        seen.add(real)
        files.append(path)
        cur_dir = os.path.dirname(path)
        try:
            with open(real, "r", encoding="utf-8") as f:
                text = f.read()
        except OSError:
            return
        for m in re.finditer(r'(?m)^\s*source\s*=\s*(.+?)\s*$', text):
            raw = m.group(1).split("#", 1)[0].strip()
            raw = os.path.expandvars(os.path.expanduser(raw))
            if not os.path.isabs(raw):
                raw = os.path.join(cur_dir, raw)
            for match in sorted(glob.glob(raw)):
                walk(match)

    walk(entry_path)
    return files


def find_config():
    hypr_dir = os.path.join(os.path.expanduser("~"), ".config", "hypr")
    entry_lua = os.path.join(hypr_dir, "hyprland.lua")
    standalone_lua = os.path.join(hypr_dir, "config", "keybinds.lua")
    entry_conf = os.path.join(hypr_dir, "hyprland.conf")

    if os.path.isfile(entry_lua):
        all_files = collect_lua_files(entry_lua)
        target = next(
            (p for p in all_files if "keybind" in os.path.basename(p).lower() or "bind" in os.path.basename(p).lower()),
            entry_lua,
        )
        return "lua", target, all_files
    if os.path.isfile(standalone_lua):
        return "lua", standalone_lua, [standalone_lua]
    if os.path.isfile(entry_conf):
        all_files = collect_conf_files(entry_conf)
        return "conf", entry_conf, all_files
    return None, None, []


def scan_external_conflict(files, target_path, kind, target_norm):
    target_real = os.path.realpath(target_path)
    if not target_norm:
        return None
    lua_bind_re = re.compile(r'^\s*hl\.bind\(\s*([^,]+?)\s*,\s*(.+?)\s*\)\s*(?:--.*)?$')
    conf_bind_re = re.compile(r'^\s*bind[a-z]*\s*=\s*([^,]*),\s*([^,]*),\s*(.+?)\s*(?:#.*)?$')

    for path in files:
        if os.path.realpath(path) == target_real:
            continue
        try:
            with open(os.path.realpath(path), "r", encoding="utf-8") as f:
                text = f.read()
        except OSError:
            continue
        main_mod = detect_main_mod(text)
        for line in text.splitlines():
            if is_managed_line(line, kind):
                continue
            if kind == "lua":
                if re.match(r'^\s*hl\.bind\(', line):
                    if lua_paren_delta(line) > 0:
                        lhs_m = re.match(r'^\s*hl\.bind\(\s*([^,]+)', line)
                        if lhs_m and normalize_combo(lhs_m.group(1), main_mod) == target_norm:
                            return (path, line.strip(), True)
                        continue
                    m = lua_bind_re.match(line)
                    if m and normalize_combo(m.group(1), main_mod) == target_norm:
                        return (path, m.group(2).strip(), False)
            else:
                stripped = line.rstrip()
                m = conf_bind_re.match(stripped)
                if m and normalize_combo(f"{m.group(1)} + {m.group(2)}", main_mod) == target_norm:
                    return (path, m.group(3).strip(), stripped.endswith("\\"))
    return None


def lua_bind_offset(source):
    """Insert before a module's final return, including multiline return values."""
    # Skip Lua comments and strings, then track blocks to ignore nested returns.
    tokens = re.compile(
        r'--\[(=*)\[.*?\]\1\]|--[^\n]*|\[(=*)\[.*?\]\2\]|'
        r'''"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|'''
        r'\b(?:if|function|do|repeat|end|until|return)\b',
        re.DOTALL,
    )
    depth = 0
    for token in tokens.finditer(source):
        word = token.group()
        if word in ("if", "function", "do", "repeat"):
            depth += 1
        elif word in ("end", "until"):
            depth -= 1
        elif word == "return" and depth == 0:
            start = source.rfind("\n", 0, token.start()) + 1
            return token.start() if source[start:token.start()].strip() else start
    return len(source)


def update_lua(real_path, mods, key, replace_conflict):
    with open(real_path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    original = "".join(lines)
    main_mod = detect_main_mod(original)
    target_norm = " + ".join(mods + [key.upper()]) if key else ""
    bind_re = re.compile(r'^\s*hl\.bind\(\s*([^,]+?)\s*,\s*(.+?)\s*\)\s*(?:--.*)?$')
    new_lines = []
    call_depth = 0

    for line in lines:
        if call_depth > 0:
            call_depth = max(0, call_depth + lua_paren_delta(line))
            new_lines.append(line)
            continue

        if is_managed_line(line, "lua"):
            continue

        if target_norm and re.match(r'^\s*hl\.bind\(', line):
            delta = lua_paren_delta(line)
            if delta > 0:
                lhs_m = re.match(r'^\s*hl\.bind\(\s*([^,]+)', line)
                if lhs_m and normalize_combo(lhs_m.group(1), main_mod) == target_norm:
                    return None, None, "multiline_conflict", line.strip()
                call_depth = delta
                new_lines.append(line)
                continue
            m = bind_re.match(line.rstrip("\r\n"))
            if m and normalize_combo(m.group(1), main_mod) == target_norm:
                if not replace_conflict:
                    return None, None, "conflict", m.group(2).strip()
                continue

        new_lines.append(line)

    updated = "".join(new_lines)
    if target_norm:
        combo_str = " + ".join(mods + [key])
        bind_line = f'hl.bind("{combo_str}", hl.dsp.exec_cmd("{IPC_CMD}")) {LUA_MARKER}\n'
        offset = lua_bind_offset(updated)
        if offset and updated[offset - 1] != "\n":
            bind_line = "\n" + bind_line
        updated = updated[:offset] + bind_line + updated[offset:]

    return original, updated, "", ""


def update_conf(real_path, mods, key, replace_conflict):
    with open(real_path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    original = "".join(lines)
    main_mod = detect_main_mod(original)
    target_norm = " + ".join(mods + [key.upper()]) if key else ""
    bind_re = re.compile(r'^\s*bind[a-z]*\s*=\s*([^,]*),\s*([^,]*),\s*(.+?)\s*(?:#.*)?$')
    new_lines = []
    continued = False

    for line in lines:
        raw = line.rstrip("\r\n")
        ends_cont = raw.rstrip().endswith("\\") and not raw.rstrip().endswith("\\\\")

        if continued:
            continued = ends_cont
            new_lines.append(line)
            continue

        if is_managed_line(line, "conf"):
            continued = ends_cont
            continue

        if target_norm:
            m = bind_re.match(raw)
            if m and normalize_combo(f"{m.group(1)} + {m.group(2)}", main_mod) == target_norm:
                if ends_cont:
                    return None, None, "multiline_conflict", raw.strip()
                if not replace_conflict:
                    return None, None, "conflict", m.group(3).strip()
                continue

        continued = ends_cont
        new_lines.append(line)

    if target_norm:
        mod_str = " ".join(mods)
        bind_line = f"bind = {mod_str}, {key}, exec, {IPC_CMD} {CONF_MARKER}\n"
        if new_lines and not new_lines[-1].endswith("\n"):
            new_lines[-1] += "\n"
        new_lines.append(bind_line)

    return original, "".join(new_lines), "", ""


def atomic_write(path, data, mode):
    fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fchmod(f.fileno(), mode)
        os.replace(tmp_path, path)
    except OSError:
        os.unlink(tmp_path)
        raise


def write_atomic_with_backup(real_path, content):
    if not os.access(real_path, os.W_OK):
        raise PermissionError("file is read-only")
    backup_path = real_path + f".{PLUGIN_ID}.bak"
    with open(real_path, "rb") as f:
        mode = stat.S_IMODE(os.fstat(f.fileno()).st_mode)
        atomic_write(backup_path, f.read(), mode)
    atomic_write(real_path, content.encode("utf-8"), mode)
    return backup_path


def reload_hyprland():
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return False
    try:
        res = subprocess.run(["hyprctl", "reload"], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        # The binding is already on disk even when the optional reload fails.
        return False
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

    kind, path, all_files = find_config()
    if not path:
        fail("no_config", cmd=IPC_CMD)

    real_path = os.path.realpath(path)
    if clear:
        mods, key = [], ""
    else:
        raw = " ".join(combo_args).strip()
        if not raw:
            fail("Empty hotkey")
        mods, key = parse_combo(raw)

    target_norm = " + ".join(mods + [key.upper()]) if key else ""
    ext = scan_external_conflict(all_files, path, kind, target_norm)
    if ext:
        ext_path, ext_desc, is_multi = ext
        fail(
            "multiline_conflict" if is_multi else "external_conflict",
            conflict=ext_desc,
            conflict_file=ext_path,
            combo=target_norm,
            file=real_path,
        )

    updater = update_lua if kind == "lua" else update_conf
    original, updated, err_kind, conflict = updater(real_path, mods, key, replace_conflict)
    if err_kind:
        fail(err_kind, conflict=conflict, combo=target_norm, file=real_path)

    backup_path = ""
    if updated != original:
        try:
            backup_path = write_atomic_with_backup(real_path, updated)
        except OSError as exc:
            fail("readonly", detail=str(exc), cmd=IPC_CMD, file=real_path)

    reloaded = reload_hyprland() if updated != original else False
    print(json.dumps({
        "ok": True,
        "file": real_path,
        "backup": backup_path,
        "combo": " + ".join(mods + [key]) if key else "",
        "reloaded": reloaded,
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
