# Live Translate Overlay

Translate a screen region, pasted or typed text in a native [Serpantinum](https://github.com/ilyamiro/serpantinum) overlay.

- Opens an empty editor by default. Paste manually with Ctrl+V or enable auto-paste in settings.
- Uses Google Translate or MyMemory with automatic fallback and an in-memory cache of 32 completed translations
- Shows a scrollable plain-text result and updates progress after each request
- Keeps keyboard focus in your app until you edit text or choose languages
- Rebind the hotkey directly inside plugin settings (Hyprland `hyprland.lua` / `config/keybinds.lua` and `hyprland.conf`) with backup, symlink support, conflict detection, and no lock-screen trigger
- Optional Cyrillic-to-Latin transliteration
- Interface translations for all 26 Serpantinum languages
- On-screen translation and optional local history with favorites

![Live Translate Overlay](preview.png)

## Live Translate 1.3.0

See the [changelog](CHANGELOG.md) and [verification notes](TESTING.md).

### Translate on screen

Choose **Translate on screen** from the menu or click the monitor in the empty editor. The editor uses the current language pair. The menu and IPC use the defaults. **Completing the selection submits the recognized phrases to the translation service immediately.** Use **Select area** for a draft you can review first. Escape cancels selection.

The plugin takes one capture after you select a region. There is no background capture. The image goes from grim to Tesseract in memory. Only text is sent to the translation services. The plugin never writes a screenshot or places one on the clipboard.

Translations appear progressively over the original lines. A phrase across a monitor boundary appears once, on the output with the largest overlap. The labels use logical coordinates, adjust font size and wrap. Click a label to see the full text if it cannot fit. Results stay at the captured positions until dismissed. If the underlying window moves, select the area again. Choose a smaller area for more than 100 phrases or 24 million logical pixels.

Copy the complete translation from the floating toolbar. Press Escape, use the close button or click outside to dismiss. In Settings adjust background opacity (30–100%), text size (70–180%), outside-click dismissal and the independent timeout (0–120 seconds, off by default). Reduce motion keeps fades while removing movement and scaling.

### History and favorites

Open **Translation history** from the menu or the clock button. Saving is **off by default**. To opt in, choose **Save history locally** on the page or in Settings. Search the original or translation, filter either language and use the star in the toolbar to show favorites. Each row shows the language pair, local date and time, original and result. The row controls star, copy the original, copy the translation, retranslate without using the cache, or delete the entry. Expand long entries with the arrow. The broom clears all entries after confirmation.

With saving enabled, completed translations from all entry points are stored as plain text in a private directory at `$XDG_DATA_HOME/serpantinum/plugin-data/mrquster.live-translate/private/history.json` (normally under `~/.local/share`). Screen phrases are separate entries. No drafts, screenshots, coordinates or incomplete jobs are stored in history. The file is local and unencrypted. Identical sources with the same requested pair keep their star and update the date and translation.

If the file is damaged, saving pauses. You can back up the file, repair it and reload the plugin. To start over, choose **Clear history** and confirm. This erases the unreadable history, including favorites. For access errors, restore the file permissions or the plugin's Run commands permission and choose **Retry**.

Retention defaults to 30 days, adjustable from 1 to 365. Expiry runs on load, when opening history, on changes and once a minute while active. The newest 300 entries are kept within a combined budget of one million UTF-16 units of source and result. These limits also apply to favorites. Turning off saving clears the file contents, including favorites, and stops new history writes. The original 32-result in-memory translation cache is independent of history.

### Editor and review OCR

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

- For either OCR mode install Python 3, slurp, grim, Tesseract and the language data you need. The compositor must support layer shell and region capture.
- Install `wl-clipboard` (`wl-paste` / `wl-copy`) for automatic clipboard access and copy translations.
- Setting or clearing a Hyprland hotkey requires `python3` (standard library only). The optional `hyprctl` command reloads Hyprland after a change. If it is unavailable, the binding is still saved.
- Local history uses `mkdir` to prepare the private folder after opt-in. Serpantinum lists command availability in the plugin details.

## Commands

```sh
# Open the editor with the configured paste behavior, or close it
serpantinum plugin ipc mrquster.live-translate toggle

# Select a screen area and review the recognized text
serpantinum plugin ipc mrquster.live-translate ocr

# Translate the selected area in place, without a review step
serpantinum plugin ipc mrquster.live-translate screen

# Search translations and manage favorites
serpantinum plugin ipc mrquster.live-translate history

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
- **Run commands (`exec`)** enables `wl-paste` with clipboard permission, OCR on request, creation of the private history folder with `mkdir` after opt-in, and the Hyprland hotkey helper in Settings.

## Tests

Run the Python tests with `python3 -B -m unittest discover -s tests`. File storage tests run with QuickShell in a temporary profile and are skipped if QuickShell is unavailable. The Qt Quick tests use Qt 6 and the Serpantinum SDK. Run them from the repository root with Qt 6’s `qmltestrunner` on your PATH.

```sh
# Arch Linux may put Qt 5 tools first.
if [ -x /usr/lib/qt6/bin/qmltestrunner ]; then
    export PATH="/usr/lib/qt6/bin:$PATH"
fi
imports=$(mktemp -d)
ln -s "$HOME/.local/share/serpantinum/current/src/quickshell" "$imports/qs"
QT_QPA_PLATFORM=offscreen qmltestrunner -import "$imports" -input tests
qmllint -I "$imports" *.qml
unlink "$imports/qs"
rmdir "$imports"
```
