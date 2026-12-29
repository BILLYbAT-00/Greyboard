# Greyboard (`<!-- AUTO-VERSION -->2.17.38<!-- /AUTO-VERSION -->`)

Native macOS clipboard manager, symbol palette, and screen capture utility written in Swift (`AppKit`).

## Download
- [Greyboard 2.17.38 DMG (arm64)](https://github.com/BILLYbAT-00/RASGULLA-1.0/releases/tag/v2.17.38) — drag `Greyboard.app` to `Applications`.

## Functions
- **Clipboard Popover (`⌘J`):** Stores clipboard history locally with search, pinning, bundle groups (including locked bundles), external drag-and-drop, and a 7-day bin with `⌘Z` restore.
- **Multi-Select & Batch Paste:** Extend selection with `⇧` + Arrow keys or `⌘`-click; paste selected items sequentially via context menu or `⌃V`.
- **Link Handling:** Single-clicking URL text opens the link; double-clicking the tile pastes the URL. Right-clicking a link row provides an **Open With** submenu to select the browser used for subsequent clicks and updates the tile's browser badge.
- **Typecase:** Unicode symbol palette accessible from the popover.
- **Screen Scan (`⌃⇧J`):** Launches `GreyboardScreenScanHelper` over a frozen display frame for text selection (Live Text / Vision OCR), region capture, QR code detection, and image annotation.
- **Settings & Stay Mode:** Corner gear opens in-popover settings (**Scan Animation** toggle for animated Metal edge vs. static rim, and **Stay Open** toggle). `Caps Lock` also toggles Stay Mode; active state is indicated by the gear center dot.
- **Local Storage:** History, bundles, and pre-update backups are stored on disk under `~/Library/Application Support/`. No network sync or telemetry.

## Requirements
- Apple Silicon (`arm64`) Mac running macOS 15.0 or later
- Xcode Command Line Tools (`swiftc`, `xcrun`)
- Python 3

## Permissions
- **Accessibility:** Required for global shortcuts (`⌘J`, `⌃⇧J`) and auto-pasting into the previous application. Without it, hotkeys and auto-paste do not operate.
- **Screen Recording:** Required for `GreyboardScreenScanHelper` (`⌃⇧J`). Without it, screen capture and OCR cannot read display contents.

## Build & Run
```bash
python3 build-greyboard-app.py
```

Compiles `Greyboard` and `GreyboardScreenScanHelper`, bundles `~/Applications/Greyboard.app`, signs using `GREYBOARD_SIGN_IDENTITY` (if set), `Greyboard Local` (if present in Keychain), or ad-hoc (`-`), and launches the app.

## Repository Layout
- `GreyboardInteraction.swift` — Core application, clipboard history, popover UI, settings, and helper launch logic.
- `GreyboardTypecaseModule.swift` — Symbol/glyph palette module.
- `Sources/` — Shared models, theme, and glass rim views.
- `HelperSources/` — Standalone `GreyboardScreenScanHelper` binary (ScreenCaptureKit, Vision/VisionKit OCR, annotator, edge shader).
- `build-greyboard-app.py` — Build entry point.
- `greyboard-update.py` — Compiler, bundler, codesigner, pre-update data backup, and release sync tool.
- `greyboard-agent.py` — `launchd` LaunchAgent helper for `local.greyboard.app`.
- `auto_version.py`, `version-targets.json`, `.version-state.json` — Build version tracking.
- `Greyboard.icns`, `GreyboardIcon.png` — Application icon assets.

## Contributors
- `BILLYbAT-00`
- `Gemini`

## License
MIT — see [LICENSE](LICENSE).
