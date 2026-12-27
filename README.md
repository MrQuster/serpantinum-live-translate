# Live Translate Overlay

Translate highlighted text, the clipboard, or a typed phrase in a native [Serpantinum](https://github.com/ilyamiro/serpantinum) overlay without alt-tabbing.

- Reads the Wayland primary selection first (configurable), falling back to the clipboard or an inline input box
- Translates via Google Translate with automatic MyMemory fallback (`Autodetect` + `responseStatus` checks) and a 32-entry LRU cache
- Uses Serpantinum's native glass overlay (`layer: "overlay"`) and theme colors — never steals keyboard focus unless typing (exclusive focus on Sway/Hyprland while editing)
- Renders text as plain text (`Text.PlainText`), scrolls long translations, and shows a notice when input is shortened
- Pause auto-hide on hover, copy translation, swap languages for the current phrase (keeping saved `auto` detection intact), or edit inline
- Rebind the hotkey directly inside plugin settings (Hyprland `hyprland.lua` / `config/keybinds.lua` and `hyprland.conf`) with backup, symlink support, conflict detection, and no lock-screen trigger
- Optional Cyrillic-to-Latin transliteration
- English and Russian translations included

Input is limited to 2,000 characters. The plugin caps Google's URL-encoded query at 6,000 characters. [MyMemory](https://mymemory.translated.net/doc/spec.php) accepts up to 500 UTF-8 bytes, including when used as a fallback. If the input exceeds a limit, the overlay shows the part that was translated and a notice.

![Live Translate Overlay](preview.png)

## Install

```sh
serpantinum plugin install mrquster.live-translate
```

Or directly from GitHub:

```sh
serpantinum plugin install MrQuster/serpantinum-live-translate
```

- Install `wl-clipboard` (`wl-paste` / `wl-copy`) to read the selection or clipboard and copy translations.
- Setting or clearing a Hyprland hotkey from the plugin settings requires `python3` (standard library only).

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

Note: The generated bind does not set `locked = true`, so it will not trigger on the lock screen or leak clipboard contents while locked.

## Removing the hotkey

Before uninstalling the plugin, click the clear button (`×`) next to the hotkey in plugin settings. You can also clear it from the terminal.

```sh
python3 ~/.local/share/serpantinum/plugins/mrquster.live-translate/rebind.py --clear
```

To remove the hotkey manually, delete the single line ending with `mrquster.live-translate:managed` from your Hyprland keybinds file.

Before each change, the helper saves a backup next to the resolved config file with the suffix `.mrquster.live-translate.bak`. Both files retain the original permissions. Existing `.bak` files are left untouched.

## Permissions

- **Network (`network`)**: Sends the text to be translated to `translate.googleapis.com` (and `api.mymemory.translated.net` as fallback) only when triggered.
- **Clipboard (`clipboard`)**: Required both to read the selection/clipboard (via `wl-paste`) and to copy the translated text or IPC command.
- **Run commands (`exec`)**: Runs `wl-paste --no-newline --type text` (and `--primary` when enabled) only when both `clipboard` and `exec` permissions are enabled, and runs `rebind.py` only when you explicitly change or clear the hotkey in Settings.

## Tests

Run the Python tests with `python3 -B -m unittest discover -s tests`. The Qt Quick tests use Qt 6 and the Serpantinum SDK. Run them from the repository root with Qt 6’s `qmltestrunner` on your PATH.

```sh
imports=$(mktemp -d)
ln -s "$HOME/.local/share/serpantinum/current/src/quickshell" "$imports/qs"
QT_QPA_PLATFORM=offscreen qmltestrunner -import "$imports" -input tests
unlink "$imports/qs"
rmdir "$imports"
```
