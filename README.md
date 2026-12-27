# Live Translate Overlay

Translate highlighted text, the clipboard, or a typed phrase in a native [Serpantinum](https://github.com/ilyamiro/serpantinum) overlay without alt-tabbing.

- Reads the Wayland primary selection first (configurable), falling back to the clipboard or an inline input box
- Translates via Google Translate with automatic MyMemory fallback and a 32-entry LRU cache
- Uses Serpantinum's native glass overlay (`layer: "overlay"`) and theme colors — never steals keyboard focus unless typing
- Pause auto-hide on hover, copy translation, swap languages, or edit inline
- Optional Cyrillic-to-Latin transliteration
- Rebind the hotkey directly inside plugin settings (Hyprland Lua and `.conf` configs)
- English and Russian translations included

![Live Translate Overlay](preview.png)

## Install

```sh
serpantinum plugin install mrquster.live-translate
```

Or directly from GitHub:

```sh
serpantinum plugin install MrQuster/serpantinum-live-translate
```

Requires `wl-clipboard` (`wl-paste` / `wl-copy`) for reading the selection/clipboard and copying translations.

## Commands

```sh
# Toggle overlay: translate selection/clipboard, or close if open
serpantinum plugin ipc mrquster.live-translate toggle

# Translate text directly
serpantinum plugin ipc mrquster.live-translate translate "Hello world"

# Translate strictly from clipboard
serpantinum plugin ipc mrquster.live-translate clipboard

# Open inline input / close / swap languages / inspect state
serpantinum plugin ipc mrquster.live-translate open
serpantinum plugin ipc mrquster.live-translate close
serpantinum plugin ipc mrquster.live-translate swap
serpantinum plugin ipc mrquster.live-translate status
```

Example Hyprland bind (`keybinds.conf`):

```ini
bind = SUPER, T, exec, serpantinum plugin ipc mrquster.live-translate toggle
```

## Permissions

- **Network (`network`)**: Sends the text to be translated to `translate.googleapis.com` (and `api.mymemory.translated.net` as fallback).
- **Clipboard (`clipboard`)**: Copies the translated text when clicking the copy button.
- **Run commands (`exec`)**: Runs `wl-paste --no-newline --type text` (and `--primary` when enabled) to read the current selection or clipboard on demand, and runs `rebind.py` only when you change the hotkey in Settings (updates the Hyprland keybind line marked with `mrquster.live-translate` and runs `hyprctl reload`).
