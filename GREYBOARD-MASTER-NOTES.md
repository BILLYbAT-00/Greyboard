GREYBOARD — MASTER PROJECT NOTES
Development checkpoint: RASGULLA-0.0

==================================================
0. NAME / IDENTITY
==================================================

Final user-facing product name: GREYBOARD

RASGULLA is ONLY a temporary/internal development name and folder name.
It is NOT the final product name.

The current development checkpoint is:
RASGULLA-0.0

Future checkpoints:
RASGULLA-0.1
RASGULLA-0.2
RASGULLA-1.0
RASGULLA-1.1
RASGULLA-1.2
etc.

Never overwrite an old checkpoint.

==================================================
1. WHAT GREYBOARD IS
==================================================

Greyboard is a native macOS clipboard-history enhancement.

It is intended to be shared with friends, family, and eventually other users.

It should behave like a natural macOS feature rather than looking like a separate third-party utility.

The earlier RASGULLA window was ONLY a build/environment proof-of-concept.
It is NOT the final Greyboard product.

The eventual product should NOT require the user to open a conventional
standalone application window.

Normal macOS clipboard behavior must remain intact.

Normal Cmd-C / Cmd-V must continue working.

Greyboard quietly adds clipboard history around the existing macOS clipboard.

No cloud synchronization.

Local/single-user design.

No unnecessary Windows clipboard extras such as GIF support.

==================================================
2. HOW THE USER SHOULD ACCESS GREYBOARD
==================================================

Desired access methods:

1. Global keyboard shortcut.
   - Opens Greyboard clipboard history.
   - Should appear near the relevant text field or in a sensible location.

2. Native macOS contextual-menu integration.
   Desired items:
   - Paste from Clipboard
   - Open Clipboard

The contextual menu should use genuine macOS mechanisms where publicly
supported.

Do NOT create a fake contextual menu that merely looks like Apple's menu.

Exact arbitrary insertion of custom submenus into every application's
contextual menu must be verified against Apple's public APIs before being
promised.

==================================================
3. UI DIRECTION
==================================================

Greyboard should use a compact native macOS transient popover.

Desired characteristics:

- native macOS typography
- native spacing
- native materials
- compact search
- Recent
- Pinned
- subtle scrollbar
- macOS blue selection
- small delete affordance
- semantic symbols for content types

Examples:

Large text:
    text symbol

Code:
    </> or equivalent code symbol

PDF:
    PDF symbol

DOCX:
    document symbol

XLSX:
    spreadsheet symbol

Large text/code should be bundled into compact rows instead of filling
the clipboard UI.

Example:
    WhatsApp · bundled 18 lines

Preview can later appear on:
- hover
- press-and-hold
- Space

Preview must preserve the content and formatting exactly.

Earlier HTML prototypes were ONLY UI experiments.
They are not the final implementation.

==================================================
4. HARD REQUIREMENT — ZERO CORRUPTION
==================================================

Clipboard content must be preserved losslessly.

A single missing character in copied code is unacceptable.

Do NOT convert everything into plain text.

For every pasteboard item:

- preserve all available representations
- preserve raw bytes
- preserve whitespace
- preserve tabs
- preserve indentation
- preserve newlines
- preserve Unicode
- preserve formatting
- preserve HTML
- preserve RTF
- preserve PDF
- preserve images
- preserve URLs
- preserve files
- preserve any other useful representation macOS provides

If macOS gives multiple representations for one item, Greyboard should
retain them rather than throwing representations away.

NSPasteboard is the source of truth.

Relevant APIs/concepts investigated:

NSPasteboard.general
NSPasteboard.changeCount
NSPasteboardItem
pasteboard item types
data(forType:)

==================================================
5. STORAGE / RELIABILITY
==================================================

Greyboard must eventually survive:

- application crashes
- interrupted writes
- power loss
- shutdown/restart
- hangs
- partial writes
- corrupted storage

Planned principles:

- immutable payloads where practical
- atomic writes
- transactional metadata/journaling
- SHA-256 or equivalent integrity fingerprints
- verify integrity before restoring/pasting
- refuse to silently paste corrupted data

The system cannot protect against a completely compromised operating
system, but Greyboard must be robust against its own normal failures.

==================================================
6. SCREENSHOT ARCHITECTURE — IMPORTANT DECISION
==================================================

Normal macOS screenshots do NOT automatically enter NSPasteboard.

The user's normal screenshot workflow:

- Cmd-Shift-S is used for screenshot capture in the user's setup.
- Cmd-S is used for full-screen screenshot in the user's setup.
- macOS displays a floating screenshot thumbnail at the bottom-right.
- If the thumbnail is left alone, macOS saves the screenshot to the
  configured screenshot location.
- The thumbnail can be dragged to another destination.
- The thumbnail has a contextual menu including:
    Save to Clipboard
    Save to Desktop
    Save to Documents
    Open in Mail
    Open in Preview
    Open in Photos
    Show in Finder
    Delete
    Markup
    Close

IMPORTANT USER REQUIREMENT:

The user does NOT want to click "Save to Clipboard" every time.

Greyboard should automatically recognize normal screenshots.

Therefore:

Greyboard should watch the user's configured macOS screenshot folder.

It should NOT generate another screenshot.

It should NOT copy every screenshot into Greyboard's own heavy storage.

It should create only lightweight metadata and a thumbnail.

When the user actually wants to paste the screenshot:

- Greyboard locates the original PNG.
- Greyboard reads the original PNG.
- Greyboard places it onto NSPasteboard.
- The destination application can then use normal Cmd-V.

Concept:

    macOS Screenshot
          |
          v
    configured screenshot folder
          |
          v
    Greyboard detects new PNG
          |
          +---- metadata
          |
          +---- SHA-256 identity
          |
          +---- lightweight thumbnail
          |
          v
    Greyboard UI
          |
          v
    User selects screenshot
          |
          v
    Greyboard reads ORIGINAL PNG
          |
          v
    NSPasteboard
          |
          v
    normal paste

The original screenshot remains outside Greyboard.

This avoids unnecessary duplication of heavy screenshot files.

==================================================
7. SCREENSHOT FOLDER LOCATION
==================================================

Initial screenshot location:

    ~/Documents/screenshorts

During testing the folder was moved to:

    ~/Documents/GreyboardScreenshots

The macOS screenshot setting was then updated successfully.

Current configured screenshot location:

    ~/Documents/GreyboardScreenshots

The command:

    defaults read com.apple.screencapture location

returned:

    ~/Documents/screenshorts

before the change.

After changing the setting with:

    defaults write com.apple.screencapture location ~/Documents/GreyboardScreenshots

and restarting SystemUIServer, a new screenshot appeared successfully
in:

    ~/Documents/GreyboardScreenshots

Therefore:

DO NOT hard-code ~/Documents/screenshorts.

Greyboard must read the user's configured screenshot location.

==================================================
8. SCREENSHOT DRAGGING
==================================================

Dragging the floating screenshot thumbnail directly into another
application is a separate drag-and-drop path.

During testing:

Screenshot thumbnail
    ->
dragged directly into another destination
    ->
Greyboard did NOT receive a new public.png clipboard event.

Therefore Greyboard should NOT assume that every screenshot thumbnail
drag is a clipboard event.

Treat screenshot drag/drop separately from clipboard capture.

==================================================
9. SCREENSHOT TEST RESULTS
==================================================

Normal screenshot:

- created PNG file in configured screenshot folder
- file appeared while floating thumbnail was present in tested workflow

Save to Clipboard:

- produced a pasteboard item with:
    public.png

Greyboard successfully observed the clipboard event.

A controlled watcher captured raw PNG bytes immediately when the
pasteboard changed.

Example:
    Bytes: 237246
    SHA-256:
    ad7d9f76f79cb0433916c03673ef279a1641474424859ffecb2ef793980eb4bf

A later controlled capture also demonstrated:
    public.png
    raw PNG bytes available at clipboard-change time

Separate programs run later sometimes found the screenshot PNG absent
from the clipboard because the clipboard had subsequently changed.
Therefore screenshot data should be captured at the moment of the
pasteboard change if Greyboard is observing clipboard events.

==================================================
10. SCREENSHOT FILE VS CLIPBOARD PNG
==================================================

A saved screenshot and the PNG placed onto NSPasteboard were found to
have the same pixel dimensions in testing but different SHA-256 hashes.

Therefore Greyboard must NOT assume:

saved screenshot PNG == clipboard PNG byte-for-byte

They may be separately encoded representations.

For normal screenshots, Greyboard's preferred source is the actual
screenshot file in the configured screenshot folder.

For "Save to Clipboard", Greyboard can capture the actual pasteboard
representation.

Do not compare them merely by filename or assume byte identity.

==================================================
11. RETINA SCREENSHOT DIMENSIONS
==================================================

A screenshot was reported by sips as:

    pixelWidth: 2560
    pixelHeight: 1664

AppKit NSImage reported its logical/display size as:

    1280 x 832

This is expected for a Retina relationship.

Do not interpret the logical/display size as a loss of pixels.

Original image data must remain untouched.

==================================================
12. SCREENSHOT IDENTITY
==================================================

SHA-256 can be used as an identity/integrity fingerprint.

A tested screenshot had:

    SHA-256:
    17cc10714cf2a68105e41eea1b1dab2660232f3ebebd988a3511e88c89321f9a

A moved screenshot had:

    SHA-256:
    9637b3233722e44520c8ef1888d9c6c4a4760a5159f410ce7ef3ed39181fb462

Moving the PNG did not alter its hash.

Therefore:

Screenshot identity:
    hash / content fingerprint

Screenshot location:
    current filesystem path

Do NOT use absolute path as permanent identity.

==================================================
13. SCREENSHOT THUMBNAILS
==================================================

Greyboard should NOT store a second heavy copy of every screenshot.

Original:

    stays in user's screenshot folder

Thumbnail:

    derived/cached representation for Greyboard UI

A test successfully generated:

    Original logical size:
    1280 x 832

    Thumbnail:
    320 x 208

PNG thumbnail size:
    approximately 79.9 KB

JPEG thumbnail at compression factor 0.6:
    approximately 22.5 KB

JPEG thumbnail generation worked successfully.

Preferred approach:

    ORIGINAL PNG
         |
         +---- stays untouched
         |
         +---- lightweight thumbnail
                    |
                    v
                 Greyboard UI

When user pastes:

    use ORIGINAL PNG

Never paste the thumbnail.

Preserve aspect ratio.

Do not crop or distort the original.

Extreme aspect ratios should receive sensible visual bounds in the UI
without changing the source data.

==================================================
14. SCREENSHOT DELETION / MOVEMENT
==================================================

If the original screenshot is deleted:

Greyboard should show something like:

    Original unavailable

It must NOT pretend the item is still pasteable.

Greyboard should NOT keep a heavy backup solely to protect against
the user deleting the original screenshot.

If an individual screenshot moves:

- current path changes
- content identity remains
- hash remains unchanged
- Greyboard should attempt to reconnect safely

If the entire screenshot folder moves:

- folder location is configuration
- folder path must not be treated as identity
- Greyboard should support reconnecting to the new location

The user tested moving the folder:

    ~/Documents/screenshorts

to:

    ~/Documents/GreyboardScreenshots

The existing PNGs remained intact.

A new screenshot was successfully created in the new location after the
macOS screenshot setting was changed.

==================================================
15. OTHER CLIPBOARD TESTS
==================================================

Plain text was observed.

Unicode text was tested, including:

    α β γ Δ Ω
    ∫₀∞ e⁻ˣ dx = 1
    λ = h/p
    ℃ ± × ÷ ≈ ≤ ≥
    emoji

Whitespace and indentation were tested.

Code was tested with Swift code containing:

- braces
- indentation
- comments
- quotation marks
- backslashes
- numbers
- operators
- newlines

Chrome/web content demonstrated multiple pasteboard representations.

Observed representations included:

    public.html
    public.utf8-plain-text
    org.chromium.internal.source-rfh-token
    org.chromium.source-url

This proves Greyboard must not reduce web content to a single string.

URL copying also produced Chrome-specific source metadata.

==================================================
16. IMAGE UI
==================================================

Images should receive a more visual treatment than ordinary rows.

Desired:

- larger image tiles/cards
- Samsung-inspired visual treatment where appropriate
- consecutive images can appear side-by-side
- newest/latest image on the left
- tiles can shrink somewhat when several images appear
- preserve aspect ratio
- subtle privacy-bar/overlay if appropriate
- lightweight thumbnails
- original image remains untouched

==================================================
17. MULTI-SELECTION
==================================================

Desired:

- Finder-like selection rectangle
- Cmd-click selection
- Shift selection
- multiple images selected together
- multi-item paste
- multi-item drag and drop

==================================================
18. DRAG / REORDER / DELETE
==================================================

Desired:

- drag to reorder
- smooth reorder animation
- leaving Greyboard during reordering must NOT accidentally paste
- drag selected items to trash/bin
- small per-item delete affordance
- Cmd-Delete
- Clear All

Destructive actions should be safe and should not silently destroy pinned
or important content.

==================================================
19. DEVELOPMENT ENVIRONMENT
==================================================

Machine:

    Apple Silicon / arm64

Operating system:

    macOS 15.7.4
    Build 24G517

Swift:

    Apple Swift 6.2.3

Compiler target:

    arm64-apple-macosx15.0

Command Line Tools:

    installed

Full Xcode:

    not installed

xcrun SDK path:

    /Library/Developer/CommandLineTools/SDKs/MacOSX26.2.sdk

Important:

The installed SDK is macOS 26.2 while the compiler target is macOS 15.0.

Greyboard must explicitly target macOS 15 and must not accidentally
depend on macOS 26-only APIs.

The native AppKit proof-of-concept compiled successfully using:

    swiftc RASGULLA.swift \
      -o RASGULLA \
      -target arm64-apple-macosx15.0

A native AppKit window successfully appeared.

This proved:

    Swift
      ->
    AppKit
      ->
    arm64 executable
      ->
    macOS 15 target

works on this machine.

==================================================
20. CURRENT EXPERIMENTAL FILES
==================================================

These were created during investigation:

    RASGULLA.swift
    RASGULLA

    Greyboard.swift
    Greyboard

    HashClipboard.swift
    HashClipboard

    WatchClipboard.swift
    WatchClipboard

    DumpClipboardPNG.swift
    DumpClipboardPNG

    CaptureClipboardPNG.swift
    CaptureClipboardPNG

    WatchScreenshots.swift
    WatchScreenshots

    MakeThumbnail.swift
    MakeThumbnail

These are diagnostic/experimental files.

They are NOT the final Greyboard architecture.

They should be cleaned up only after this master note has been verified.

Temporary files were also created under /tmp, including:

    /tmp/greyboard-thumbnail.png
    /tmp/greyboard-thumbnail.jpg
    /tmp/greyboard-captured.png

==================================================
21. VERSIONING / VERIFICATION
==================================================

Every meaningful project checkpoint must remain separate.

Never overwrite previous checkpoints.

Future build metadata should include:

- product version
- build ID
- source commit
- build timestamp
- compiler
- SDK
- architecture
- dependencies
- configuration
- signing identity
- artifact hash
- tests executed
- test results
- known issues

Future Greyboard diagnostic information may look like:

    Greyboard 0.2
    Build 00017
    Commit a81f42c
    Integrity: VERIFIED

==================================================
22. SOFTWARE BOX BOUNDARY
==================================================

Greyboard is distributable software.

Software Box / Software Control Room is strictly private infrastructure
for the developer's own software ecosystem.

Greyboard MUST function independently of Software Box.

Greyboard must not contain:

- personal machine-management logic
- personal credentials
- private Control Room functionality
- developer-specific paths
- assumptions about the developer's computers

Greyboard may eventually provide a clean project manifest/contract that
Software Box can understand, but the two systems remain separate.

==================================================
23. THINGS GREYBOARD MUST NOT BECOME
==================================================

Greyboard must NOT become:

- an HTML/web application
- a browser wrapper
- a fake macOS contextual menu
- a giant permanent window
- a replacement for the macOS clipboard
- a screenshot duplication engine
- a cloud clipboard by default
- dependent on Software Box
- dependent on the developer's personal machine
- dependent on hard-coded personal paths
- a privileged system component without a genuine requirement

==================================================
24. CURRENT ARCHITECTURAL PRINCIPLE
==================================================

The central principle is:

GREYBOARD INDEXES AND PRESENTS.
IT DOES NOT NEEDLESSLY OWN OR DUPLICATE USER DATA.

For ordinary clipboard content:

    NSPasteboard
        ->
    Greyboard captures raw representations
        ->
    reliable local storage
        ->
    Greyboard UI
        ->
    restore original representations
        ->
    NSPasteboard
        ->
    normal paste

For screenshots:

    macOS Screenshot
        ->
    user's configured screenshot folder
        ->
    Greyboard indexes file
        ->
    metadata + hash + thumbnail
        ->
    Greyboard UI
        ->
    when selected:
        read original PNG
        ->
        NSPasteboard
        ->
        normal paste

The UI should be lightweight.

The original data should remain authoritative.

==================================================
25. NEXT IMPLEMENTATION TARGET
==================================================

Build the real Greyboard Screenshot Indexer.

It should:

1. Read the configured macOS screenshot location.
2. Watch that folder.
3. Detect new screenshot PNGs.
4. Record metadata.
5. Calculate/store identity/integrity hash.
6. Generate lightweight thumbnails.
7. Never duplicate/store the original PNG unnecessarily.
8. Detect deletion.
9. Detect movement where possible.
10. Detect original unavailability.
11. Handle screenshot-folder relocation/reconfiguration.
12. Preserve original screenshot data untouched.

After this, integrate the screenshot indexer with the broader
lossless clipboard engine.

==================================================
END OF MASTER NOTES
==================================================
