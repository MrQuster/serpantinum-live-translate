# Live Translate 1.3.0

## Translate on screen

- Select a region from the menu, the empty editor or the new `screen` IPC command. Local OCR identifies lines and separated phrases. The plugin translates them in order and displays each result at its source.
- Position results using the actual capture dimensions and logical Wayland output coordinates. Click a short or crowded label to read the full original and translation. Copy the entire result from the floating toolbar.
- Adjust background opacity, text size, outside-click dismissal and auto-hide independently of the editor. Choose reduced motion to keep fades without movement.
- Retry interrupted requests at the unfinished phrase or chunk. Use the existing `ocr` command to review the text before submitting it.

## History and favorites

- Search both texts, filter by source and target, show favorites, expand long entries, copy either text, translate again, delete one entry or clear all with confirmation.
- Local storage is off by default. Opt in from History or Settings. Choose 1–365 days. Turning it off clears the stored entries, including favorites.
- Each successful screen translation records its phrases separately. A repeated translation of the same original and language pair refreshes the record and keeps its star.

## Review fixes

- Removed outlines from the screen toolbar, full-text card and hovered labels. Hover uses the theme’s `surface0` fill.
- History actions show their hints in the page header using the current theme.
- A damaged history file pauses writes until recovery. Clearing requires confirmation. Access errors still offer Retry. Added recovery and expand/collapse text in all 26 languages.
- Favorites use the theme’s blue accent. The active filter shows a contrasting star, and hotkey conflicts use red. Cards now follow the shell’s glass setting.
- Switched hotkey capture to the native settings row and button. Kept conflict replacement, cancellation, removal and IPC copying.
- Listed command dependencies in the manifest and refreshed the English preview with the screen translation and history buttons.

## Compatibility

- Added all 26 Serpantinum interface languages and matching language options for translation and OCR. No new manifest permissions.
- Retained the editor, clipboard, language picker, managed hotkey, provider fallback, in-memory cache, existing IPC methods and inline integration.
- See [verification notes](TESTING.md) for the tested setup and remaining limits.
