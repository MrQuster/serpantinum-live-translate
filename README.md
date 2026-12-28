# Live Translate Overlay

Translate a screen region, pasted or typed text in a native [Serpantinum](https://github.com/ilyamiro/serpantinum) overlay.

- Opens an empty editor by default. Paste manually with Ctrl+V or enable auto-paste in settings.
- Uses Google Translate or MyMemory with automatic fallback and an in-memory cache of 32 completed translations
- Shows a scrollable plain-text result and updates progress after each request
- Keeps keyboard focus in your app until you edit text or choose languages
- Rebind the hotkey directly inside plugin settings (Hyprland `hyprland.lua` / `config/keybinds.lua` and `hyprland.conf`) with backup, symlink support, conflict detection, and no lock-screen trigger
- Optional Cyrillic-to-Latin transliteration
- English and Russian translations included

![Live Translate Overlay](preview.png)

## Using the overlay in Live Translate 1.2.1

- Open from the menu or shortcut and type or paste your text. **Auto-paste clipboard text** is off by default, including when upgrading. Enabling it reads the regular clipboard into the editor. It waits for **Enter** before sending. The explicit `clipboard` command still translates immediately.
- Click outside the card to dismiss it. The first outside press is consumed. Escape works when the editor or language picker has keyboard focus. Reopening during the exit animation cancels the close.
- Choose **Select area** in the menu or use the screen icon in an empty editor. Drag a rectangle and check the recognized text before pressing **Enter**. Escape cancels selection without opening an error card. With OCR language set to Auto, a specific source language takes priority. Choose an explicit OCR language to override it. With both options on Auto, recognition uses the available English, Russian, Ukrainian and German data together. Recognition runs locally using Python 3, slurp, grim and Tesseract with installed language data. The compositor must support region selection and capture. No screenshot is saved to disk or copied to the clipboard.
- Dynamic Island 0.2 can request a translation in its own panel. Text is only submitted when you choose Translate. The same language defaults, network permissions and fallback apply.


- Click the language pair (for example, **EN → RU**) to choose both languages. **Apply** translates the original text again. When editing, it keeps the draft until you press **Enter**. New drafts and clipboard translations use the defaults from Settings.
- Click the pencil to edit or paste text. **Shift+Enter** inserts a line break. Press it twice to start a new paragraph. **Enter** translates. The swap button translates the result back into the original language.
- If both services fail, **Retry** resumes at the first unfinished part. The overlay stays open until you retry, close it, or start another translation. Closing the overlay stops further requests.
- Hover to pause auto-hide. Once translation is complete, the copy button copies all paragraphs.

The plugin joins lines wrapped in PDFs, emails, or terminal output with a space. Blank lines separate paragraphs. Each request includes as many complete paragraphs as fit. A paragraph that exceeds the limit is split at a sentence or word boundary where possible.

Google requests allow up to 2,000 characters and a URL-encoded query of 6,000 characters. [MyMemory](https://mymemory.translated.net/doc/spec.php) requests allow up to 500 UTF-8 bytes. Switching services applies the new limit to the remaining text.

## Install

The marketplace installs the latest approved version. The GitHub command installs directly from this repository.

```sh
serpantinum plugin install mrquster.live-translate
```

Or directly from GitHub:

```sh
serpantinum plugin install MrQuster/serpantinum-live-translate@main
```

- Install `wl-clipboard` (`wl-paste` / `wl-copy`) for automatic clipboard access and copy translations.
- Setting or clearing a Hyprland hotkey from the plugin settings requires `python3` (standard library only).

## Commands

```sh
# Open the editor with the configured paste behavior, or close it
serpantinum plugin ipc mrquster.live-translate toggle

# Select a screen area and review the recognized text
serpantinum plugin ipc mrquster.live-translate ocr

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

- **Network (`network`)** sends text to the selected service (`translate.googleapis.com` or `api.mymemory.translated.net`). If a request fails, the other service may receive that part and the remaining text.
- **Clipboard (`clipboard`)** allows the plugin to read clipboard text when explicitly requested or when auto-paste is enabled. It also allows copying the result or IPC command.
- **Run commands (`exec`)** enables `wl-paste` with clipboard permission, OCR on request and the Hyprland hotkey helper in Settings.

## Tests

Run the Python tests with `python3 -B -m unittest discover -s tests`. The Qt Quick tests use Qt 6 and the Serpantinum SDK. Run them from the repository root with Qt 6’s `qmltestrunner` on your PATH.

```sh
imports=$(mktemp -d)
ln -s "$HOME/.local/share/serpantinum/current/src/quickshell" "$imports/qs"
QT_QPA_PLATFORM=offscreen qmltestrunner -import "$imports" -input tests
unlink "$imports/qs"
rmdir "$imports"
```
