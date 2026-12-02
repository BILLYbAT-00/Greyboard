# Greyboard (`RASGULLA-1.0`)

A native macOS frosted-glass clipboard manager built in Swift (`AppKit` + WindowServer blur).

## Features
- **Global Summon (`⌘J`):** Opens the floating frosted-glass clipboard board over your active workspace.
- **Lossless Capture & Restore:** Preserves raw pasteboard representations, Finder file references, Quick Look thumbnails, and clickable URLs.
- **Media Cards:** Displays `IMAGE`, `PNG`, `JPG`/`JPEG`, and `MP4` items as square preview cards with hover lift and stack-order badges, while keeping documents and folders in compact horizontal rows.
- **Multi-Select & Batch Paste:** Extend selections with `⇧` + Arrow keys or `⌘`-click, then paste all selected items in sequence via **Paste All** or `⌃V`.
- **Stay Mode (`Stay` / `Caps Lock`):** Keeps Greyboard pinned open across multiple pastes and outside clicks until toggled off.
- **External Drag & Drop:** Drag media tiles directly out of Greyboard into browsers, chats, or Finder.
- **Clipboard Bin:** 7-day retention with `⌘Z` restore.

## Project Structure
- `GreyboardInteraction.swift` — Complete v1.0 application source.
- `build-greyboard-app.py` — Compiles and bundles `Greyboard.app`.
- `greyboard-update.py` — Applies incremental patches in `patches/`, verifies compilation, and relaunches `Greyboard.app`.
- `GREYBOARD-PROJECT-STATE.md` — v1.0 build state and active subsystems.
- `GREYBOARD-MASTER-NOTES.md` — Original product design notes.

## Build & Run
```bash
python3 build-greyboard-app.py
```
