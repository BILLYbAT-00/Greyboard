# Greyboard — 2.17.38

Native macOS clipboard manager, symbol palette, and screen capture utility.

## Download
- [Greyboard 2.17.38 DMG (Apple Silicon)](https://github.com/BILLYbAT-00/Greyboard/releases/download/v2.17.38/Greyboard-2.17.38-macOS-arm64.dmg) — drag `Greyboard.app` to `Applications`.

## Functions
- **Clipboard Popover (`⌘J`):** Local history with search, pinning, bundle groups (including locked bundles), external drag-and-drop, and a 7-day bin with `⌘Z` restore.
- **Multi-Select & Batch Paste:** Extend selection with `⇧` + Arrow keys or `⌘`-click; paste selected items sequentially via context menu or `⌃V`.
- **Link Handling:** Single-clicking a URL opens it; double-clicking pastes it. Right-click a link row and choose **Open With** to set the browser and update the tile badge.
- **Typecase:** Unicode symbol palette inside the popover.
- **Screen Scan (`⌃⇧J`):** Frozen-screen capture helper with Live Text / Vision OCR, region selection, QR detection, and annotation.
- **Settings & Stay Mode:** Corner gear opens in-popover settings (**Scan Animation** and **Stay Open**). `Caps Lock` also toggles Stay Mode; the center dot reflects active state.
- **Local Storage:** History, bundles, and backups stay on disk under `~/Library/Application Support/`. No network sync or telemetry.

## Requirements
- Apple Silicon Mac (`arm64`) running macOS 15.0 or later

## Permissions
- **Accessibility:** Required for `⌘J`, `⌃⇧J`, and auto-paste.
- **Screen Recording:** Required for `⌃⇧J` capture and OCR.

## Contributors
- `BILLYbAT-00`
- `Gemini`

## License
MIT — see [LICENSE](LICENSE).
