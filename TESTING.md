# Verification for 1.3.0

Tests used the working tree based on 1.2.1 (`892e9e9`). The [README](README.md#tests) has the local test commands.

## Automated checks

| Check | Observed result |
| --- | --- |
| Python unittest | 19 passed, including five QuickShell storage tests, OCR, hotkeys, capture geometry and all 26 catalogues |
| Qt Quick Test | 39 passed, including suite setup/teardown, 0 failed or skipped |
| Qt 6 qmllint with the Serpantinum import path | No diagnostics |
| git diff --check | Clean |

The Qt tests cover provider size limits, paragraph boundaries, retries, stale replies, clipboard modes, inline IPC, screen cancellation and permissions, caching, history refresh, filtering, expiry and output boundaries. Provider failures are simulated.

## Review regression checks after e6cdd06

An isolated Serpantinum 2.8.3 host ran the plugin with temporary settings, history and Hyprland configs. The English preview is a capture of the editor at 160% output scale on a synthetic desktop.

| Palette | Favorite on surface0 | Active filter | Conflict text on base |
| --- | ---: | ---: | ---: |
| Latte | 3.18 | 3.71 | 4.80 |
| Mocha | 5.97 | 8.91 | 7.08 |
| Matugen light | 5.53 | 6.11 | 6.46 |
| Matugen dark | 9.66 | 10.91 | 11.35 |

Ratios use relative luminance of the theme colors in the resting state. Pixel samples verified the rendered star, filter and warning against those colors. Matugen used the installed template with seed `#3c58a0`. The host also exercised the liquid glass setting. The test host lacks a shell backdrop for verifying the final refraction effect.

- niri opened screen translation and history from the editor buttons. English OCR returned two phrases and their Russian translations. Tested the expanded card, review OCR, Escape cancellation, history search, copying, persistent favorites, the active filter and opt-out. Translating after opt-out left the empty file unchanged.
- The native hotkey control rejected an unmodified letter, accepted Ctrl+Space, Ctrl+Return, F7 and Ctrl+Shift+U, and supported Escape, replacing a Ctrl+K conflict, copying the command and clearing the binding.
- In nested Hyprland, recording F8 changed a symlinked Lua config. Hyprland registered the binding, and F8 opened and closed the editor. Clearing removed the binding and F8 stopped opening the editor. A selection across 1× and 2× outputs returned four correctly positioned phrases.
- SDK discovery recognized three required and four optional commands. With only the required dependencies available, discovery marked only the four optional commands missing.

## Review regression checks after ff93519

- niri rendered the toolbar, hovered and idle phrases, and the history hint using all 95 static palettes. In-memory pixel samples matched the theme fills and the hint’s antialiased text. Two more runs used light and dark colors generated from the Serpantinum Matugen template (one RGB level of tolerance for compositing).
- On nested Hyprland with 1× and 2× outputs, region OCR returned four labels. Checked the hover fill and expanded card with Mocha and Latte. Google requests failed during this run and MyMemory supplied the translations.
- In a disposable niri profile, cancelling the reset preserved a broken file byte for byte. Confirming wrote `[]` and allowed a new translation and favorite. Denying read access showed Retry. Restoring access and retrying reloaded the favorite. Denying write access prevented reset and preserved the file.
- The automated FileView tests include empty files, malformed JSON, a wrong root type and a mixture of valid and invalid records. They also check first use, favorites after reopening, disabling storage and failed writes.

## Initial 1.3.0 interactive checks

An isolated QuickShell test host used the installed Serpantinum 2.8.2 plugin manager, SDK, window host and IPC handler. Only Live Translate was linked into its test profile. Commands went through `serpantinum plugin ipc mrquster.live-translate`. Test surfaces displayed synthetic English text. Screen samples were inspected in memory.

| Environment | Observed result |
| --- | --- |
| niri 26.04, nested, 1280 × 800 | The editor screen button and IPC both started slurp. Tesseract found “Good morning” and “Open the window”. Google returned “Доброе утро” and “Откройте окно” in the corresponding boxes. Clicking a phrase revealed both texts. |
| Hyprland, nested, two virtual outputs | A selection spanning 1× and 2× outputs yielded four labels, two per output. The second output started at logical x = 616. A separate 1.5× run placed both labels on the second output with 125% requested text size and 94% background opacity. Disabling outside-click dismissal kept the overlay open. |
| niri, editor and lifecycle | Escape cancelled the selector. Review OCR produced an unsent draft. Enter translated it. Clipboard IPC reused a completed phrase. Escape closed the overlay, fast reopening cancelled a close, and a one-second timer closed the screen mode. Samples during entry and exit showed intermediate opacity. Reduced motion and delay were changed through the settings controls. |
| niri, history | Verified opt-in, individual screen phrases, search, target filter, favorites, persistence after restart, both clipboard buttons, refresh without a cache hit, individual deletion and confirmed clearing. Reducing retention to one day removed a two-day-old test record and kept a recent favorite. Disabling storage left an empty array. A subsequent translation did not change the file timestamp. |
| Translation services | Google and MyMemory returned real English-to-Russian translations. MyMemory translated “Have a nice day” to “Хорошего дня”. |
| Weston, headless | slurp reported missing zwlr_layer_shell_v1. Screen selection is unsupported there. |

These runs used virtual displays and a minimal shell host. Physical multi-monitor hotplug, other compositors, a live Dynamic Island session, a full marketplace install and native-speaker review of every locale were outside the verified setup. Only English OCR was exercised with live selections. QuickShell 0.3.2 reported a build/runtime Qt version mismatch (6.12.0 vs 6.12.1). The isolated host also warned about missing optional theme files and a notification service. No plugin load errors remained.

## Motion review

| Before | After | Why |
| --- | --- | --- |
| The editor animated its layout position and used cubic ease-in on exit. | `OverlayWindow.qml:75–88` uses a translation transform, opacity and scale with cubic ease-out. | The response starts immediately and the layout stays fixed. |
| During the first screen test the toolbar rendered but the labels stayed invisible. | `ScreenLayer.qml:37–64` keeps visibility separate from the animated opacity. Labels enter in 180 ms and exit in 125 ms. | A completed translation must become visible even when the item starts hidden. |

**Approve** for the tested overlay transitions. The close timer allows the exit to finish. Reopening interrupts it. The reduced-motion option keeps opacity changes and removes movement. A live niri sample on the first label passed through intermediate colors in both directions. Frame pacing on physical displays was not measured.
