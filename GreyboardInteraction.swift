import Cocoa
import CoreGraphics
import QuickLookUI
import QuickLookThumbnailing
import CryptoKit
import Carbon.HIToolbox

// ============================================================
// GREYBOARD — INTERACTION FOUNDATION
// ============================================================

// MARK: - Models


private func greyboardLiveFilePath(
    from pasteboard: NSPasteboard
) -> String? {

    let objects =
        pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [
                .urlReadingFileURLsOnly: true
            ]
        )

    guard let url =
        objects?.compactMap({ $0 as? URL }).first
    else {
        return nil
    }

    guard url.isFileURL else {
        return nil
    }

    let path = url.path

    guard !path.isEmpty,
          FileManager.default.fileExists(atPath: path)
    else {
        return nil
    }

    return path
}

struct ClipboardRepresentation: Codable {
    let type: String
    let fileName: String
    let byteCount: Int
    let sha256: String
}

struct ClipboardItemRecord: Codable {
    let itemIndex: Int
    let representations: [ClipboardRepresentation]
}

struct ClipboardRecord: Codable {
    let id: String
    let changeCount: Int
    let itemCount: Int
    let items: [ClipboardItemRecord]
    let capturedAt: Date
}

struct ClipboardBinEntry: Codable {
    let id: String
    let binnedAt: Date
}

struct ClipboardHistoryEntry: Codable {
    let id: String
    let capturedAt: Date
    let itemCount: Int
    let representationCount: Int
    let primaryTypes: [String]
    var pinned: Bool

    // nil = normal clipboard record
    // SCREENSHOT = original PNG lives outside Clipboard/
    var sourceKind: String?
    var sourcePath: String?
}

struct DisplayEntry {
    var history: ClipboardHistoryEntry
    var preview: String
    var image: NSImage?
    var symbol: String
}

// MARK: - Paths

let greyboardFolder =
    FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(
            "Library/Application Support/Greyboard"
        )

let clipboardFolder =
    greyboardFolder
        .appendingPathComponent("Clipboard")

let screenshotFolder =
    FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(
            "Documents/GreyboardScreenshots"
        )

let historyURL =
    greyboardFolder
        .appendingPathComponent(
            "clipboard-history.json"
        )

let clipboardBinURL =
    greyboardFolder
        .appendingPathComponent("clipboard-bin.json")

let clipboardBinRetention: TimeInterval =
    7 * 24 * 60 * 60


var greyboardQuickLookItems: [QLPreviewItem] = []

// MARK: - Custom Window


final class GreyboardQuickLookItem: NSObject, QLPreviewItem {

    let previewItemURL: URL
    let previewItemTitle: String?

    init(
        url: URL,
        title: String? = nil
    ) {
        self.previewItemURL = url
        self.previewItemTitle = title
    }
}

final class GreyboardWindow:
    NSPanel,
    QLPreviewPanelDataSource,
    QLPreviewPanelDelegate {

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }

    var commandDeleteHandler: (() -> Void)?
    var undoHandler: (() -> Void)?

    override func keyDown(
        with event: NSEvent
    ) {

        if event.modifierFlags.contains(.command),
           event.keyCode == 51 {

            commandDeleteHandler?()
            return
        }

        super.keyDown(with: event)
    }

    override func acceptsPreviewPanelControl(
        _ panel: QLPreviewPanel
    ) -> Bool {

        return true
    }

    override func beginPreviewPanelControl(
        _ panel: QLPreviewPanel
    ) {

        panel.dataSource =
            self

        panel.delegate =
            self

        print(
            "[Greyboard] Quick Look controller acquired."
        )
    }

    override func endPreviewPanelControl(
        _ panel: QLPreviewPanel
    ) {

        panel.dataSource =
            nil

        panel.delegate =
            nil

        print(
            "[Greyboard] Quick Look controller released."
        )
    }

    func numberOfPreviewItems(
        in panel: QLPreviewPanel
    ) -> Int {
        greyboardQuickLookItems.count
    }

    func previewPanel(
        _ panel: QLPreviewPanel,
        previewItemAt index: Int
    ) -> QLPreviewItem {
        greyboardQuickLookItems[index]
    }
}


final class GreyboardTableView: NSTableView {

    var doubleClickHandler: (() -> Void)?
    var spaceHandler: (() -> Void)?

    override func mouseDown(
        with event: NSEvent
    ) {

        super.mouseDown(
            with: event
        )

        if event.clickCount == 2 {
            doubleClickHandler?()
        }
    }

    override func keyDown(
        with event: NSEvent
    ) {

        // Space = Quick Look.
        if event.keyCode == 49 {

            spaceHandler?()

            return
        }

        super.keyDown(
            with: event
        )
    }
}

// MARK: - Global shortcut event tap (Control + Option + Z)

// The C callback cannot capture context, so the tap reference
// (needed to re-enable it if macOS disables it) lives at file level.
// MARK: - Persistent log, crash detection, single instance

private let greyboardLogLock = NSLock()

private let greyboardLogDirectory: URL = {
    let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Greyboard", isDirectory: true)
    try? FileManager.default.createDirectory(
        at: url,
        withIntermediateDirectories: true
    )
    return url
}()

private let greyboardLogURL =
    greyboardLogDirectory.appendingPathComponent("greyboard.log")

private let greyboardRunMarkerURL =
    greyboardLogDirectory.appendingPathComponent("running.marker")

nonisolated(unsafe) private var greyboardOwnsRunMarker = false
nonisolated(unsafe) private var greyboardActivityToken: NSObjectProtocol?

private func greyboardFormattedNow(_ format: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter.string(from: Date())
}

// One line per event: date, time, timezone, level, process id, message.
private func greyboardLog(_ level: String, _ message: String) {
    greyboardLogLock.lock()
    defer { greyboardLogLock.unlock() }

    let fm = FileManager.default
    let path = greyboardLogURL.path

    // Rotate at about 2 MB. The old log is kept, never deleted.
    if let attributes = try? fm.attributesOfItem(atPath: path),
       let size = attributes[.size] as? NSNumber,
       size.intValue > 2_000_000 {
        let stamp = greyboardFormattedNow("yyyyMMdd-HHmmss")
        let rotated = greyboardLogDirectory
            .appendingPathComponent("greyboard-" + stamp + ".log")
        try? fm.moveItem(at: greyboardLogURL, to: rotated)
    }

    let when = greyboardFormattedNow("yyyy-MM-dd HH:mm:ss.SSS xxx")
    let pid = ProcessInfo.processInfo.processIdentifier
    let line = "\(when) [\(level)] [pid \(pid)] \(message)\n"
    guard let data = line.data(using: .utf8) else { return }

    if let handle = FileHandle(forWritingAtPath: path) {
        handle.seekToEndOfFile()
        handle.write(data)
        handle.closeFile()
    } else {
        fm.createFile(atPath: path, contents: data)
    }
}

// A marker file says "running". It is refreshed every 15 seconds and removed
// on a normal quit. If it is still there at the next start, the last run
// ended unexpectedly, and the marker holds the last time it was alive.
private func greyboardTouchRunMarker() {
    try? greyboardFormattedNow("yyyy-MM-dd HH:mm:ss xxx").write(
        to: greyboardRunMarkerURL,
        atomically: true,
        encoding: .utf8
    )
}

private func greyboardClearRunMarker() {
    try? FileManager.default.removeItem(at: greyboardRunMarkerURL)
}

private func greyboardReportsSince(_ date: Date) -> [String] {
    let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(
            "Library/Logs/DiagnosticReports",
            isDirectory: true
        )
    guard let files = try? FileManager.default.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: [.contentModificationDateKey],
        options: [.skipsHiddenFiles]
    ) else { return [] }

    var found: [String] = []
    for url in files where url.lastPathComponent.hasPrefix("Greyboard") {
        let values = try? url.resourceValues(
            forKeys: [.contentModificationDateKey]
        )
        if let modified = values?.contentModificationDate,
           modified >= date {
            found.append(url.path)
        }
    }
    return found.sorted()
}

private func greyboardCheckPreviousRun() {
    if let text = try? String(
        contentsOf: greyboardRunMarkerURL,
        encoding: .utf8
    ) {
        let last = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let attributes = try? FileManager.default.attributesOfItem(
            atPath: greyboardRunMarkerURL.path
        )
        let markerDate =
            (attributes?[.modificationDate] as? Date) ?? Date.distantPast
        let reports = greyboardReportsSince(markerDate)
        let reportText = reports.isEmpty
            ? "No macOS crash report was found, so it was probably a forced quit, power loss or shutdown."
            : "macOS crash report(s) written since then: " + reports.joined(separator: ", ")
        greyboardLog(
            "WARN",
            "PREVIOUS RUN ENDED UNEXPECTEDLY. Last sign of life: \(last). \(reportText)"
        )
    }
    greyboardTouchRunMarker()
}

// Two copies would capture every copy twice and make the shortcut open and
// instantly close the window. The OLDER copy always survives, so two copies
// starting at the same moment can never both quit.
private func greyboardEnforceSingleInstance() -> Bool {
    guard let bundleID = Bundle.main.bundleIdentifier else { return true }
    let me = ProcessInfo.processInfo.processIdentifier
    let older = NSRunningApplication
        .runningApplications(withBundleIdentifier: bundleID)
        .filter { $0.processIdentifier < me }
    if older.isEmpty { return true }
    greyboardLog(
        "WARN",
        "Another Greyboard is already running (pid \(older[0].processIdentifier)). This extra copy is quitting."
    )
    return false
}

// Stops macOS from slowing a windowless app that has been idle for hours.
private func greyboardPreventAppNap() {
    greyboardActivityToken = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiatedAllowingIdleSystemSleep],
        reason: "Greyboard clipboard monitoring and global shortcut"
    )
    ProcessInfo.processInfo.disableAutomaticTermination(
        "Greyboard must keep running"
    )
}

// Logs uncaught Objective-C errors with their full stack. (Fatal signals are
// not caught here; macOS writes its own crash report for those, and the next
// start logs where to find it.)
private func greyboardInstallCrashLogging() {
    NSSetUncaughtExceptionHandler { exception in
        let reason = exception.reason ?? "no reason given"
        let stack = exception.callStackSymbols.joined(separator: "\n")
        greyboardLog(
            "FATAL",
            "UNCAUGHT EXCEPTION: \(exception.name.rawValue): \(reason)\n\(stack)"
        )
    }
}

private func greyboardHotkeyStatus(_ message: String) {
    greyboardLog("INFO", message)
    let line = "\(Date()) \(message)\n"
    let path = "/tmp/greyboard-hotkey-status.txt"
    guard let data = line.data(using: .utf8) else { return }
    if let handle = FileHandle(forWritingAtPath: path) {
        handle.seekToEndOfFile()
        handle.write(data)
        handle.closeFile()
    } else {
        FileManager.default.createFile(atPath: path, contents: data)
    }
}

nonisolated(unsafe) private var greyboardEventTapRef: CFMachPort?

private func greyboardEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {

    // macOS disables a tap that is slow or interrupted. Turn it back on.
    if type == .tapDisabledByTimeout
        || type == .tapDisabledByUserInput {
        greyboardHotkeyStatus("TAP DISABLED by macOS; re-enabling")
        print("[Greyboard] Event tap was disabled by macOS; re-enabling.")
        if let tap = greyboardEventTapRef {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    guard type == .keyDown else {
        return Unmanaged.passUnretained(event)
    }

    // J = key code 38.
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    guard keyCode == 38 else {
        return Unmanaged.passUnretained(event)
    }
    greyboardHotkeyStatus("J pressed, flags=\(event.flags.rawValue)")

    // Command only. No Control, no Option, no Shift.
    let flags = event.flags
    guard
        flags.contains(.maskCommand),
        !flags.contains(.maskControl),
        !flags.contains(.maskAlternate),
        !flags.contains(.maskShift)
    else {
        return Unmanaged.passUnretained(event)
    }

    // Held-down key: swallow repeats so the popover does not flicker.
    let isRepeat =
        event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    if isRepeat {
        return nil
    }

    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }

    let appDelegate = Unmanaged<GreyboardAppDelegate>
        .fromOpaque(refcon)
        .takeUnretainedValue()

    greyboardHotkeyStatus("COMMAND+J MATCHED; toggling popover")
    print("[Greyboard] EVENT TAP: Command + J received.")
    DispatchQueue.main.async {
        appDelegate.toggleClipboardPopover()
    }

    // Consume the keystroke so no other app receives it.
    return nil
}

// MARK: - App Delegate

final class GreyboardAppDelegate:
    NSObject,
    NSApplicationDelegate,
    NSTableViewDataSource,
    NSTableViewDelegate,
    NSSearchFieldDelegate,
    NSMenuDelegate {

    var greyboardPasteTargetPID: pid_t?
    var greyboardPasteTargetBundleID: String?

    var window: GreyboardWindow!
    var tableView: NSTableView!
    var searchField: NSSearchField!

    var entries: [DisplayEntry] = []
    var filteredEntries: [DisplayEntry] = []

    var showingPinned = false

    // Clipboard Bin
    var clipboardBin: [ClipboardBinEntry] = []


    // Live clipboard watcher
    var lastChangeCount = NSPasteboard.general.changeCount
    var clipboardTimer: Timer?
    var screenshotTimer: Timer?
    var quickLookThumbnailRequests:
        Set<String> = []

    // Hard boundary: screenshots created before this launch
    // can never become Greyboard screenshot history.
    let greyboardLaunchDate = Date()

    // Screenshot keys explicitly removed by Clear All.
    // These prevent the unchanged source PNG from being
    // re-imported after its history entry is deleted.
    var clearedScreenshotKeys: Set<String> = []

    let clearedScreenshotKeysURL =
        greyboardFolder.appendingPathComponent(
            "cleared-screenshot-keys-v1.json"
        )

    // Screenshots already present when Greyboard launches are ignored.
    // Only screenshots appearing after launch can enter Greyboard.
    var screenshotBaseline: Set<String> = []

    // One-time migration marker for screenshots accidentally indexed
    // by the earlier prototype.
    let screenshotMigrationURL =
        greyboardFolder.appendingPathComponent(
            "screenshot-history-migration-v1.done"
        )

    var greyboardQuickLookKeyboardMonitor: Any?

    func startPasteTargetTracking() {

        let workspace =
            NSWorkspace.shared

        workspace.notificationCenter.addObserver(
            forName:
                NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in

            guard
                let self,
                let application =
                    notification.userInfo?[
                        NSWorkspace.applicationUserInfoKey
                    ] as? NSRunningApplication
            else {
                return
            }

            guard
                application.processIdentifier !=
                    ProcessInfo.processInfo.processIdentifier
            else {
                return
            }

            self.greyboardPasteTargetPID =
                application.processIdentifier

            self.greyboardPasteTargetBundleID =
                application.bundleIdentifier

            print(
                "[Greyboard] Paste target: \(application.localizedName ?? "Unknown")"
            )
        }

        // Capture whatever was active before Greyboard
        // became active.
        if let application =
            workspace.frontmostApplication,
           application.processIdentifier !=
                ProcessInfo.processInfo.processIdentifier {

            greyboardPasteTargetPID =
                application.processIdentifier

            greyboardPasteTargetBundleID =
                application.bundleIdentifier

            print(
                "[Greyboard] Initial paste target: \(application.localizedName ?? "Unknown")"
            )
        }
    }

    private static var greyboardStayPinned = false
    private static var greyboardLastCapsLock = NSEvent.modifierFlags.contains(.capsLock)
    private weak var greyboardStayButtonRef: NSButton?
    private var greyboardAllowForceHide = false

    private func greyboardIsStayActive() -> Bool {
        return Self.greyboardStayPinned || NSEvent.modifierFlags.contains(.capsLock)
    }

    private func greyboardSyncStayButton() {
        let active = greyboardIsStayActive()
        if let btn = greyboardStayButtonRef {
            btn.title = active ? "Stay ●" : "Stay"
            btn.layer?.backgroundColor = (
                active
                ? NSColor.white.withAlphaComponent(0.26)
                : NSColor(calibratedWhite: 0.10, alpha: 0.95)
            ).cgColor
            btn.layer?.borderColor = (
                active
                ? NSColor.white.withAlphaComponent(0.75)
                : NSColor.white.withAlphaComponent(0.24)
            ).cgColor
        }
    }

    private func greyboardHandleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        let capsNow = flags.contains(.capsLock)
        if capsNow != Self.greyboardLastCapsLock {
            Self.greyboardLastCapsLock = capsNow
            if capsNow {
                Self.greyboardStayPinned = true
            } else {
                Self.greyboardStayPinned = false
            }
        }
        greyboardSyncStayButton()
        if !greyboardIsStayActive(), let w = window, w.isVisible, !w.isKeyWindow {
            greyboardAllowForceHide = true
            w.orderOut(nil)
            greyboardAllowForceHide = false
        }
    }

    @objc private func greyboardToggleStay(_ sender: NSButton) {
        Self.greyboardStayPinned.toggle()
        Self.greyboardLastCapsLock = NSEvent.modifierFlags.contains(.capsLock)
        greyboardSyncStayButton()
        if !greyboardIsStayActive(), let w = window, w.isVisible, !w.isKeyWindow {
            greyboardAllowForceHide = true
            w.orderOut(nil)
            greyboardAllowForceHide = false
        }
    }

    private func greyboardWriteTempDropFile(image: NSImage, preferredName: String) -> URL? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        let clean = preferredName.replacingOccurrences(of: "/", with: "_")
        let filename = clean.lowercased().hasSuffix(".png") ? clean : "\(clean).png"
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("GreyboardDrops", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent(filename)
        do {
            try pngData.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    func greyboardBeginExternalDrag(row: Int, event: NSEvent, sourceView: NSView) -> Bool {
        guard row >= 0, row < filteredEntries.count else { return false }
        let entry = filteredEntries[row]
        let pbItem = NSPasteboardItem()
        if !entry.preview.isEmpty {
            pbItem.setString(entry.preview, forType: .string)
        }
        if let img = entry.image {
            if let tiff = img.tiffRepresentation {
                pbItem.setData(tiff, forType: .tiff)
            }
            if let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                pbItem.setData(png, forType: .png)
            }
            if let url = greyboardWriteTempDropFile(image: img, preferredName: "greyboard-\(row + 1)") {
                pbItem.setString(url.absoluteString, forType: .fileURL)
            }
        }
        guard let dragSource = sourceView as? NSDraggingSource else { return false }
        let dragItem = NSDraggingItem(pasteboardWriter: pbItem)
        let rect = sourceView.bounds
        let snap: NSImage = {
            if let rep = sourceView.bitmapImageRepForCachingDisplay(in: rect) {
                sourceView.cacheDisplay(in: rect, to: rep)
                let img = NSImage(size: rect.size)
                img.addRepresentation(rep)
                return img
            }
            return entry.image ?? NSImage(size: rect.size)
        }()
        dragItem.setDraggingFrame(rect, contents: snap)
        sourceView.beginDraggingSession(with: [dragItem], event: event, source: dragSource)
        return true
    }

    func pasteIntoPreviousApplication() {

        guard
            let pid =
                greyboardPasteTargetPID
        else {

            print(
                "[Greyboard] No paste target application."
            )

            return
        }

        guard
            let application =
                NSRunningApplication(
                    processIdentifier: pid
                )
        else {

            print(
                "[Greyboard] Paste target is no longer running."
            )

            return
        }

        // Hide Greyboard first.
        window.orderOut(nil)

        application.activate(
            options: [
                .activateIgnoringOtherApps
            ]
        )

        DispatchQueue.main.asyncAfter(
            deadline:
                .now() + 0.12
        ) {

            guard
                let source =
                    CGEventSource(
                        stateID:
                            .combinedSessionState
                    )
            else {
                print(
                    "[Greyboard] Could not create CGEvent source."
                )
                return
            }

            guard
                let keyDown =
                    CGEvent(
                        keyboardEventSource:
                            source,
                        virtualKey:
                            9,
                        keyDown:
                            true
                    ),
                let keyUp =
                    CGEvent(
                        keyboardEventSource:
                            source,
                        virtualKey:
                            9,
                        keyDown:
                            false
                    )
            else {
                print(
                    "[Greyboard] Could not create paste events."
                )
                return
            }

            keyDown.flags =
                .maskCommand

            keyUp.flags =
                .maskCommand

            keyDown.post(
                tap:
                    .cghidEventTap
            )

            keyUp.post(
                tap:
                    .cghidEventTap
            )

            print(
                "[Greyboard] PASTED INTO PREVIOUS APPLICATION."
            )
        }
    }

    // --------------------------------------------------------
    // Launch
    // --------------------------------------------------------

    func applicationDidFinishLaunching(
        _ notification: Notification
    ) {

        greyboardInstallCrashLogging()
        if !greyboardEnforceSingleInstance() {
            NSApplication.shared.terminate(nil)
            return
        }
        greyboardOwnsRunMarker = true
        greyboardCheckPreviousRun()
        greyboardPreventAppNap()
        let greyboardRelease =
            Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "dev"
        let greyboardOS = ProcessInfo.processInfo.operatingSystemVersionString
        greyboardLog(
            "INFO",
            "Greyboard starting. Release \(greyboardRelease). macOS \(greyboardOS)."
        )
        greyboardHotkeyStatus("launch: begin")
        loadClipboardBin()
        purgeExpiredClipboardBin()
        loadHistory()
        greyboardHotkeyStatus("launch: history loaded")
        startPasteTargetTracking()
        greyboardHotkeyStatus("launch: paste tracking started")
        buildUI()
        greyboardHotkeyStatus("launch: buildUI returned")
        installKeyboardMonitor()
        greyboardHotkeyStatus("launch: installKeyboardMonitor returned")
        startClipboardWatcher()
        startScreenshotWatcher()
        greyboardHotkeyStatus("launch: complete")
        startGreyboardWatchdog()

        print(
            "[Greyboard] Interaction UI loaded: \(entries.count) entries."
        )
    }

    // --------------------------------------------------------
    // History
    // --------------------------------------------------------

    // --------------------------------------------------------
    // Clipboard Bin
    // --------------------------------------------------------

    func loadClipboardBin() {
        guard
            let data = try? Data(contentsOf: clipboardBinURL)
        else {
            clipboardBin = []
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard
            let bin = try? decoder.decode(
                [ClipboardBinEntry].self,
                from: data
            )
        else {
            print("[Greyboard] Clipboard Bin decode failed.")
            clipboardBin = []
            return
        }

        clipboardBin = bin
    }

    func saveClipboardBin() {
        let encoder = JSONEncoder()
        encoder.outputFormatting =
            [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard
            let data = try? encoder.encode(clipboardBin)
        else {
            return
        }

        try? data.write(
            to: clipboardBinURL,
            options: [.atomic]
        )
    }

    func purgeExpiredClipboardBin() {
        let now = Date()

        let expired =
            clipboardBin.filter {
                now.timeIntervalSince($0.binnedAt)
                    >= clipboardBinRetention
            }

        guard !expired.isEmpty else {
            return
        }

        let expiredIDs =
            Set(expired.map { $0.id })

        clipboardBin.removeAll {
            expiredIDs.contains($0.id)
        }

        // These records are now permanently deleted.
        for id in expiredIDs {
            let folder =
                clipboardFolder
                    .appendingPathComponent(id)

            try? FileManager.default.removeItem(
                at: folder
            )
        }

        saveClipboardBin()

        print(
            "[Greyboard] Permanently deleted \(expired.count) expired Bin item(s)."
        )
    }

    func binEntries(
        _ historyEntries: [ClipboardHistoryEntry]
    ) {
        guard !historyEntries.isEmpty else {
            return
        }

        let existing =
            Set(clipboardBin.map { $0.id })

        let now = Date()

        for entry in historyEntries {
            guard !existing.contains(entry.id) else {
                continue
            }

            clipboardBin.insert(
                ClipboardBinEntry(
                    id: entry.id,
                    binnedAt: now
                ),
                at: 0
            )
        }

        saveClipboardBin()
    }

    @objc
    func undoLastBinItem() {
        guard let last = clipboardBin.first else {
            print("[Greyboard] UNDO — Bin is empty.")
            return
        }

        guard
            let historyEntry =
                loadHistoryEntryFromDisk(id: last.id)
        else {
            print(
                "[Greyboard] UNDO FAILED — record missing: \(last.id)"
            )

            clipboardBin.removeFirst()
            saveClipboardBin()
            return
        }

        entries.removeAll {
            $0.history.id == historyEntry.id
        }

        entries.insert(
            makeDisplayEntry(historyEntry),
            at: 0
        )

        clipboardBin.removeFirst()
        saveClipboardBin()

        applyFilter()

        print(
            "[Greyboard] UNDO — restored \(historyEntry.id)"
        )
    }

    func loadHistoryEntryFromDisk(
        id: String
    ) -> ClipboardHistoryEntry? {

        let recordURL =
            clipboardFolder
                .appendingPathComponent(id)
                .appendingPathComponent("record.json")

        guard
            let data = try? Data(contentsOf: recordURL)
        else {
            return nil
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard
            let record =
                try? decoder.decode(
                    ClipboardRecord.self,
                    from: data
                )
        else {
            return nil
        }

        var classifications: [String] = []
        var representationCount = 0

        for item in record.items {
            for representation in item.representations {
                let category =
                    classifyType(representation.type)

                if !classifications.contains(category) {
                    classifications.append(category)
                }

                representationCount += 1
            }
        }

        return ClipboardHistoryEntry(
            id: record.id,
            capturedAt: record.capturedAt,
            itemCount: record.itemCount,
            representationCount: representationCount,
            primaryTypes: classifications,
            pinned: false,
            sourceKind: "CLIPBOARD",
            sourcePath: nil
        )
    }

    func loadHistory() {

        guard
            let data = try? Data(contentsOf: historyURL)
        else {
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard
            var history = try? decoder.decode(
                [ClipboardHistoryEntry].self,
                from: data
            )
        else {
            print("[Greyboard] History decode failed:")
            print("[Greyboard] Decode error: \\(error)")
            return
        }

        // Screenshot files are NOT ordinary clipboard history.
        // Any screenshot record already stored by an older prototype
        // is removed from Greyboard history on startup.
        let before = history.count

        history.removeAll {
            $0.sourceKind == "SCREENSHOT" ||
            $0.id.hasPrefix("SCREENSHOT-")
        }

        let removed = before - history.count

        if removed > 0 {
            print(
                "[Greyboard] Removed \(removed) stale screenshot history entries."
            )

            if let cleaned =
                try? JSONEncoder().encode(history) {
                try? cleaned.write(
                    to: historyURL,
                    options: [.atomic]
                )
            }
        }

        entries =
            history.map { original in

                let display =
                    makeDisplayEntry(
                        original
                    )

                guard
                    greyboardWebURL(
                        from: display.preview
                    ) != nil,
                    !original.primaryTypes.contains(
                        "URL"
                    )
                else {
                    return display
                }

                let normalized =
                    ClipboardHistoryEntry(
                        id: original.id,
                        capturedAt: original.capturedAt,
                        itemCount: original.itemCount,
                        representationCount:
                            original.representationCount,
                        primaryTypes: ["URL"],
                        pinned: original.pinned,
                        sourceKind: original.sourceKind,
                        sourcePath: original.sourcePath
                    )

                var updated =
                    display

                updated.history =
                    normalized

                updated.symbol =
                    "↗"

                return updated
            }

        applyFilter()

        print(
            "[Greyboard] Interaction UI loaded: \(entries.count) entries."
        )
    }

    func saveHistory() {

        let history =
            entries.map {
                $0.history
            }

        let encoder = JSONEncoder()
        encoder.outputFormatting =
            [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard
            let data =
                try? encoder.encode(history)
        else {
            return
        }

        try? data.write(
            to: historyURL,
            options: [.atomic]
        )
    }

    // --------------------------------------------------------
    // FINDER FILE / QUICK LOOK
    // --------------------------------------------------------

    func liveFinderFileURL(
        from pasteboard: NSPasteboard
    ) -> URL? {

        let objects =
            pasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [
                    .urlReadingFileURLsOnly: true
                ]
            )

        guard
            let url =
                objects?
                    .compactMap({ $0 as? URL })
                    .first
        else {
            return nil
        }

        guard url.isFileURL else {
            return nil
        }

        return url
    }

    func requestQuickLookThumbnail(
        for entry: ClipboardHistoryEntry,
        url: URL
    ) {

        guard
            !quickLookThumbnailRequests.contains(entry.id)
        else {
            return
        }

        quickLookThumbnailRequests.insert(entry.id)

        let request =
            QLThumbnailGenerator.Request(
                fileAt: url,
                size:
                    CGSize(
                        width: 96,
                        height: 96
                    ),
                scale:
                    NSScreen.main?
                        .backingScaleFactor
                        ?? 2.0,
                representationTypes: .all
            )

        QLThumbnailGenerator.shared
            .generateBestRepresentation(
                for: request
            ) { [weak self] thumbnail, error in

                DispatchQueue.main.async {

                    guard let self else {
                        return
                    }

                    self.quickLookThumbnailRequests
                        .remove(entry.id)

                    guard
                        let thumbnail,
                        error == nil
                    else {
                        return
                    }

                    let image =
                        thumbnail.nsImage

                    guard
                        let index =
                            self.entries.firstIndex(
                                where: {
                                    $0.history.id == entry.id
                                }
                            )
                    else {
                        return
                    }

                    self.entries[index].image = image
                    self.entries[index].preview =
                        url.lastPathComponent
                    self.entries[index].symbol =
                        url.pathExtension
                            .uppercased()

                    self.applyFilter()
                }
            }
    }

    // --------------------------------------------------------
    // Display data
    // --------------------------------------------------------

    // --------------------------------------------------------
    // FINDER FILE THUMBNAIL
    // --------------------------------------------------------

    func fileURLFromClipboardRecord(
        _ record: ClipboardRecord,
        folder: URL
    ) -> URL? {

        print(
            "[Greyboard] Resolver received \(record.items.count) item(s)."
        )

        for (itemIndex, item) in record.items.enumerated() {

            print(
                "[Greyboard]   ITEM \(itemIndex): \(item.representations.count) representation(s)"
            )

            for rep in item.representations {

                print(
                    "[Greyboard]     TYPE: \(rep.type)"
                )

                guard
                    rep.type.lowercased() == "public.file-url"
                else {
                    continue
                }

                print(
                    "[Greyboard]     FOUND public.file-url"
                )

                let rawFile =
                    folder.appendingPathComponent(
                        rep.fileName
                    )

                print(
                    "[Greyboard]     RAW FILE: \(rawFile.path)"
                )

                guard
                    let data =
                        try? Data(contentsOf: rawFile)
                else {
                    print(
                        "[Greyboard]     FAILED reading raw file."
                    )
                    continue
                }

                guard
                    let rawString =
                        String(
                            data: data,
                            encoding: .utf8
                        )?
                        .trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ),
                    let referenceURL =
                        URL(string: rawString)
                else {
                    print(
                        "[Greyboard]     FAILED decoding Finder URL."
                    )
                    continue
                }

                print(
                    "[Greyboard]     RAW URL: \(rawString)"
                )

                guard referenceURL.isFileURL else {
                    print(
                        "[Greyboard]     Not a file URL."
                    )
                    continue
                }

                let nsURL =
                    referenceURL as NSURL

                guard
                    let pathURL =
                        nsURL.filePathURL
                else {
                    print(
                        "[Greyboard]     filePathURL failed."
                    )
                    continue
                }

                print(
                    "[Greyboard]     RESOLVED: \(pathURL.path)"
                )

                print(
                    "[Greyboard]     EXISTS: \(FileManager.default.fileExists(atPath: pathURL.path))"
                )

                return pathURL
            }
        }

        print(
            "[Greyboard] Resolver found no public.file-url."
        )

        return nil
    }

    func finderThumbnail(
        for url: URL,
        size: CGFloat = 48
    ) -> NSImage? {

        let request =
            QLThumbnailGenerator.Request(
                fileAt: url,
                size:
                    CGSize(
                        width: size,
                        height: size
                    ),
                scale:
                    NSScreen.main?.backingScaleFactor ?? 2,
                representationTypes: .thumbnail
            )

        let semaphore =
            DispatchSemaphore(value: 0)

        var result: NSImage?

        QLThumbnailGenerator.shared.generateBestRepresentation(
            for: request
        ) { representation, error in

            if let representation {

                result =
                    NSImage(
                        cgImage:
                            representation.cgImage,
                        size:
                            CGSize(
                                width: size,
                                height: size
                            )
                    )
            }

            semaphore.signal()
        }

        _ =
            semaphore.wait(
                timeout:
                    .now() + 3.0
            )

        if let result {
            return result
        }

        // Finder icon fallback.
        return
            NSWorkspace.shared.icon(
                forFile:
                    url.path
            )
    }

    func finderFilePreview(
        for url: URL
    ) -> String {

        url.lastPathComponent
    }

    func makeDisplayEntry(
        _ entry: ClipboardHistoryEntry
    ) -> DisplayEntry {

        // Screenshots use their original PNG as the source of truth.
        if entry.sourceKind == "SCREENSHOT",
           let sourcePath = entry.sourcePath {

            let url =
                URL(fileURLWithPath: sourcePath)

            if let image =
                NSImage(contentsOf: url) {

                return DisplayEntry(
                    history: entry,
                    preview: "Screenshot",
                    image: image,
                    symbol: "▧"
                )
            }

            return DisplayEntry(
                history: entry,
                preview: "Screenshot unavailable",
                image: nil,
                symbol: "▧"
            )
        }

        let folder =
            clipboardFolder
                .appendingPathComponent(entry.id)

        let recordURL =
            folder
                .appendingPathComponent("record.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard
            let data =
                try? Data(contentsOf: recordURL),
            let record =
                try? decoder.decode(
                    ClipboardRecord.self,
                    from: data
                )
        else {
            return DisplayEntry(
                history: entry,
                preview: "Clipboard item",
                image: nil,
                symbol: symbolFor(entry)
            )
        }

        // --------------------------------------------------------
        // Finder file reference
        // --------------------------------------------------------
        //
        // Finder copies a public.file-url reference, not the
        // image bytes themselves.
        //
        // Resolve that original reference and give the ORIGINAL
        // external file directly to Quick Look.
        //
        // Greyboard never copies the external file into storage.

        if entry.sourceKind == "CLIPBOARD" {

            print(
                "[Greyboard] Resolving Finder file reference for \(entry.id)..."
            )

            if let fileURL =
                fileURLFromClipboardRecord(
                    record,
                    folder: folder
                ) {

                print(
                    "[Greyboard] Resolved Finder path: \(fileURL.path)"
                )

                print(
                    "[Greyboard] File exists: \(FileManager.default.fileExists(atPath: fileURL.path))"
                )

                requestQuickLookThumbnail(
                    for: entry,
                    url: fileURL
                )

                let filename =
                    fileURL.lastPathComponent

                let extensionName =
                    fileURL.pathExtension
                        .uppercased()

                let symbol =
                    extensionName.isEmpty
                    ? "FILE"
                    : extensionName

                // Show the normal macOS file icon immediately.
                // Quick Look replaces it asynchronously.
                let icon =
                    NSWorkspace.shared.icon(
                        forFile: fileURL.path
                    )

                return DisplayEntry(
                    history: entry,
                    preview:
                        filename.isEmpty
                        ? "File"
                        : filename,
                    image: icon,
                    symbol: symbol
                )
            }

            print(
                "[Greyboard] No Finder file reference resolved."
            )
        }

        // Image preview

        for item in record.items {
            for rep in item.representations {

                let type =
                    rep.type.lowercased()

                guard
                    type == "public.png" ||
                    type == "public.tiff" ||
                    type == "public.jpeg"
                else {
                    continue
                }

                let file =
                    folder
                        .appendingPathComponent(
                            rep.fileName
                        )

                if let data =
                    try? Data(contentsOf: file),
                   let image =
                    NSImage(data: data) {

                    return DisplayEntry(
                        history: entry,
                        preview: "Image",
                        image: image,
                        symbol: "▧"
                    )
                }
            }
        }

        // Text preview

        for item in record.items {
            for rep in item.representations {

                let type =
                    rep.type.lowercased()

                guard
                    type.contains("utf8") ||
                    type.contains("utf16")
                else {
                    continue
                }

                let file =
                    folder
                        .appendingPathComponent(
                            rep.fileName
                        )

                guard
                    let data =
                        try? Data(contentsOf: file)
                else {
                    continue
                }

                let text: String?

                if type.contains("utf8") {
                    text =
                        String(
                            data: data,
                            encoding: .utf8
                        )
                } else {
                    text =
                        String(
                            data: data,
                            encoding: .utf16
                        )
                }

                if let text {
                    return DisplayEntry(
                        history: entry,
                        preview:
                            makePreview(text),
                        image: nil,
                        symbol:
                            symbolFor(entry)
                    )
                }
            }
        }

        return DisplayEntry(
            history: entry,
            preview: fallbackPreview(entry),
            image: nil,
            symbol: symbolFor(entry)
        )
    }

    func greyboardWebURL(
        from text: String
    ) -> URL? {

        let cleaned =
            text.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

        guard
            let url = URL(string: cleaned),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            url.host != nil
        else {
            return nil
        }

        return url
    }

    func makePreview(
        _ text: String
    ) -> String {

        let cleaned =
            text
                .replacingOccurrences(
                    of: "\r\n",
                    with: "\n"
                )
                .replacingOccurrences(
                    of: "\r",
                    with: "\n"
                )
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

        if cleaned.isEmpty {
            return "Empty text"
        }

        let lines =
            cleaned
                .components(separatedBy: "\n")
                .prefix(3)
                .joined(separator: "  ")

        if cleaned.count > 180 {
            return String(
                lines.prefix(177)
            ) + "…"
        }

        return lines
    }

    func semanticLabel(
        _ type: String
    ) -> String {

        switch type.uppercased() {

        case "IPYNB":
            return "Jupyter Notebook"

        case "PY":
            return "Python"

        case "SWIFT":
            return "Swift"

        case "JS":
            return "JavaScript"

        case "TS":
            return "TypeScript"

        case "HTML":
            return "HTML"

        case "CSS":
            return "CSS"

        case "JSON":
            return "JSON"

        case "CSV":
            return "CSV"

        case "TXT":
            return "Text file"

        case "PDF":
            return "PDF document"

        case "DOC":
            return "Word document"

        case "XLS":
            return "Excel spreadsheet"

        case "FILE":
            return "File"

        case "IMAGE":
            return "Image"

        case "URL":
            return "Web address"

        case "TEXT":
            return "Text"

        default:
            return type
        }
    }

    func semanticSymbol(
        _ type: String
    ) -> String {

        switch type.uppercased() {

        case "IMAGE":
            return "▧"

        case "PDF":
            return "PDF"

        case "DOC":
            return "DOC"

        case "XLS":
            return "XLS"

        case "HTML":
            return "</>"

        case "IPYNB":
            return "IPYNB"

        case "PY":
            return "PY"

        case "SWIFT":
            return "SWIFT"

        case "JS":
            return "JS"

        case "TS":
            return "TS"

        case "CSS":
            return "CSS"

        case "JSON":
            return "{}"

        case "CSV":
            return "CSV"

        case "TXT":
            return "TXT"

        case "URL":
            return "↗"

        case "FILE":
            return "FILE"

        default:
            return type
        }
    }

    func fallbackPreview(
        _ entry: ClipboardHistoryEntry
    ) -> String {

        if let type =
            entry.primaryTypes.first(where: {
                $0 != "OTHER"
            }) {

            return semanticLabel(type)
        }

        return "Clipboard item"
    }

    func symbolFor(
        _ entry: ClipboardHistoryEntry
    ) -> String {

        if let type =
            entry.primaryTypes.first(where: {
                $0 != "OTHER"
            }) {

            return semanticSymbol(type)
        }

        return "T"
    }

    // --------------------------------------------------------
    // UI
    // --------------------------------------------------------


@_silgen_name("CGSDefaultConnectionForThread")
private func greyboardCGSDefaultConnectionForThread() -> UInt32

@_silgen_name("CGSSetWindowBackgroundBlurRadius")
@discardableResult
private func greyboardCGSSetWindowBackgroundBlurRadius(
    _ connection: UInt32,
    _ windowNumber: Int,
    _ radius: Int
) -> OSStatus

private func greyboardApplyWindowFrostBlur(_ window: NSWindow, radius: Int = 30) {
    let conn = greyboardCGSDefaultConnectionForThread()
    guard conn != 0 else { return }
    greyboardCGSSetWindowBackgroundBlurRadius(conn, window.windowNumber, radius)
}

private func greyboardMakeGlassLatch(frame: NSRect) -> NSView {
    let latch = NSView(frame: frame)
    latch.wantsLayer = true
    latch.layer?.shadowColor = NSColor.black.cgColor
    latch.layer?.shadowOpacity = 0.42
    latch.layer?.shadowRadius = 6
    latch.layer?.shadowOffset = CGSize(width: 0, height: -3)

    // Top bail (bottom-up NSView coordinates: y=0 is bottom, y=36 is top)
    let bail = CAShapeLayer()
    let bailPath = CGMutablePath()
    bailPath.move(to: CGPoint(x: 47, y: 20))
    bailPath.addLine(to: CGPoint(x: 47, y: 26))
    bailPath.addArc(tangent1End: CGPoint(x: 47, y: 34), tangent2End: CGPoint(x: 57, y: 34), radius: 8)
    bailPath.addLine(to: CGPoint(x: 75, y: 34))
    bailPath.addArc(tangent1End: CGPoint(x: 85, y: 34), tangent2End: CGPoint(x: 85, y: 26), radius: 8)
    bailPath.addLine(to: CGPoint(x: 85, y: 20))
    bail.path = bailPath
    bail.fillColor = NSColor.clear.cgColor
    bail.strokeColor = NSColor(calibratedWhite: 0.86, alpha: 0.85).cgColor
    bail.lineWidth = 3.0
    bail.lineCap = .round
    latch.layer?.addSublayer(bail)

    // Solid dark carbon backing plate so latch reads cleanly on white and dark surfaces
    let plateBack = CAShapeLayer()
    let plateRect = NSRect(x: 18, y: 4, width: 96, height: 22)
    plateBack.path = CGPath(roundedRect: plateRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    plateBack.fillColor = NSColor(calibratedWhite: 0.08, alpha: 0.96).cgColor
    plateBack.strokeColor = NSColor.white.withAlphaComponent(0.28).cgColor
    plateBack.lineWidth = 1.0
    latch.layer?.addSublayer(plateBack)

    // Sculpted clamp plate
    let bodyPath = CGMutablePath()
    bodyPath.move(to: CGPoint(x: 20, y: 20))
    bodyPath.addQuadCurve(to: CGPoint(x: 24, y: 24), control: CGPoint(x: 20, y: 24))
    bodyPath.addLine(to: CGPoint(x: 108, y: 24))
    bodyPath.addQuadCurve(to: CGPoint(x: 112, y: 20), control: CGPoint(x: 112, y: 24))
    bodyPath.addLine(to: CGPoint(x: 124, y: 6))
    bodyPath.addQuadCurve(to: CGPoint(x: 121.8, y: 3), control: CGPoint(x: 125.2, y: 4))
    bodyPath.addLine(to: CGPoint(x: 10.2, y: 3))
    bodyPath.addQuadCurve(to: CGPoint(x: 8, y: 6), control: CGPoint(x: 6.8, y: 4))
    bodyPath.closeSubpath()

    let grad = CAGradientLayer()
    grad.frame = latch.bounds
    grad.colors = [
        NSColor(calibratedWhite: 0.90, alpha: 0.84).cgColor,
        NSColor(calibratedWhite: 0.72, alpha: 0.70).cgColor,
        NSColor(calibratedWhite: 0.54, alpha: 0.64).cgColor,
        NSColor(calibratedWhite: 0.82, alpha: 0.80).cgColor
    ]
    let mask = CAShapeLayer()
    mask.path = bodyPath
    grad.mask = mask
    latch.layer?.addSublayer(grad)

    let stroke = CAShapeLayer()
    stroke.path = bodyPath
    stroke.fillColor = NSColor.clear.cgColor
    stroke.strokeColor = NSColor.white.withAlphaComponent(0.30).cgColor
    stroke.lineWidth = 0.8
    latch.layer?.addSublayer(stroke)

    let hinge = CAShapeLayer()
    hinge.path = CGPath(roundedRect: CGRect(x: 22, y: 14.5, width: 88, height: 3.0), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
    hinge.fillColor = NSColor.black.withAlphaComponent(0.32).cgColor
    latch.layer?.addSublayer(hinge)

    for rx in [30.0, 102.0] {
        let rivet = CAShapeLayer()
        rivet.path = CGPath(ellipseIn: CGRect(x: rx - 2.0, y: 9.0 - 2.0, width: 4.0, height: 4.0), transform: nil)
        rivet.fillColor = NSColor.white.withAlphaComponent(0.88).cgColor
        latch.layer?.addSublayer(rivet)
    }

    return latch
}

private final class GreyboardCleanRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        let rect = bounds.insetBy(dx: 3, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        NSColor.white.withAlphaComponent(0.14).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.32).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }

    override var isEmphasized: Bool {
        get { false }
        set {}
    }
}

private final class GreyboardLassoOverlayView: NSView {
    var lassoRect: NSRect? {
        didSet { needsDisplay = true }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let r = lassoRect, r.width > 1 || r.height > 1 else { return }
        let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        NSColor.white.withAlphaComponent(0.14).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }
}

private final class GreyboardImageCardView: NSView, NSDraggingSource {
    let orderPill = NSView(frame: .zero)
    private var isPinnedCard = false
    private var isSelectedCard = false
    private var dragStartPt: NSPoint? = nil
    private var didStartExternalDrag = false
    var targetRow: Int = -1
    var onSelect: ((Int, NSEvent) -> Void)?
    var onDoubleClick: ((Int) -> Void)?
    var onBeginExternalDrag: ((Int, NSEvent, NSView) -> Bool)?

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return context == .outsideApplication ? [.copy, .generic] : [.move, .copy]
    }

    func setSelectedState(_ selected: Bool) {
        self.isSelectedCard = selected
        wantsLayer = true
        layer?.masksToBounds = false
        if selected {
            layer?.borderWidth = 1.5
            layer?.borderColor = NSColor(calibratedWhite: 0.92, alpha: 0.82).cgColor
            layer?.shadowColor = NSColor.white.cgColor
            layer?.shadowOpacity = 0.24
            layer?.shadowRadius = 6
            layer?.shadowOffset = CGSize(width: 0, height: 0)
        } else {
            layer?.borderWidth = 0.75
            layer?.borderColor = (
                isPinnedCard
                ? NSColor.white.withAlphaComponent(0.36)
                : NSColor.white.withAlphaComponent(0.18)
            ).cgColor
            layer?.shadowOpacity = 0.0
        }
    }

    func configureLift(orderText: String, isPinned: Bool) {
        self.isPinnedCard = isPinned
        orderPill.translatesAutoresizingMaskIntoConstraints = false
        orderPill.wantsLayer = true
        orderPill.layer?.cornerRadius = 6
        orderPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        orderPill.layer?.borderWidth = 0.5
        orderPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.28).cgColor
        orderPill.alphaValue = 0.0

        let lbl = NSTextField(labelWithString: orderText)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold)
        lbl.textColor = NSColor.white
        orderPill.addSubview(lbl)
        addSubview(orderPill)

        NSLayoutConstraint.activate([
            orderPill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            orderPill.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            lbl.leadingAnchor.constraint(equalTo: orderPill.leadingAnchor, constant: 6),
            lbl.trailingAnchor.constraint(equalTo: orderPill.trailingAnchor, constant: -6),
            lbl.topAnchor.constraint(equalTo: orderPill.topAnchor, constant: 2),
            lbl.bottomAnchor.constraint(equalTo: orderPill.bottomAnchor, constant: -2)
        ])
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseDown(with event: NSEvent) {
        dragStartPt = convert(event.locationInWindow, from: nil)
        didStartExternalDrag = false
        if event.clickCount >= 2 {
            onDoubleClick?(targetRow)
        } else {
            onSelect?(targetRow, event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartExternalDrag, let start = dragStartPt else { return }
        let cur = convert(event.locationInWindow, from: nil)
        let dist = hypot(cur.x - start.x, cur.y - start.y)
        if dist >= 4.0 {
            didStartExternalDrag = true
            _ = onBeginExternalDrag?(targetRow, event, self)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 1.0
        }
        layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        layer?.transform = CATransform3DMakeTranslation(0, 2, 0)
    }

    override func mouseExited(with event: NSEvent) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            orderPill.animator().alphaValue = 0.0
        }
        setSelectedState(isSelectedCard)
        layer?.transform = CATransform3DIdentity
    }
}

private final class GreyboardGradientTileView: NSView {
    private let gradientLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 2.5
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        gradientLayer.cornerRadius = 10
        gradientLayer.masksToBounds = true
        gradientLayer.colors = [
            NSColor(calibratedWhite: 0.09, alpha: 0.90).cgColor,
            NSColor(calibratedWhite: 0.065, alpha: 0.94).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        gradientLayer.borderWidth = 0.5
        layer?.addSublayer(gradientLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(isPinned: Bool) {
        gradientLayer.borderColor = (
            isPinned
            ? NSColor.white.withAlphaComponent(0.34)
            : NSColor.white.withAlphaComponent(0.15)
        ).cgColor
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }
}

private func greyboardSymbolName(for hint: String) -> String {
    let s = hint.lowercased()
    if s.contains("html") || s.contains("xml") { return "chevron.left.forwardslash.chevron.right" }
    if s.contains("code") || s.contains("json") || s.contains("swift") || s.contains("python") || s.contains("shell") || s.contains("</>") { return "curlybraces" }
    if s.contains("url") || s.contains("link") || s.contains("http") || s.contains("↗") { return "link" }
    if s.contains("image") || s.contains("png") || s.contains("jpg") || s.contains("photo") { return "photo" }
    if s.contains("pdf") { return "doc.richtext" }
    if s.contains("doc") || s.contains("word") || s.contains("rtf") { return "doc.text" }
    if s.contains("xls") || s.contains("csv") || s.contains("sheet") { return "tablecells" }
    if s.contains("mail") || s.contains("email") { return "envelope" }
    if s.contains("file") || s.contains("folder") { return "folder" }
    if s.contains("text") || s.contains("markdown") || s == "t" { return "text.alignleft" }
    return "doc.on.clipboard"
}

private func greyboardStyleTileCell(_ cell: NSTableCellView, isPinned: Bool) {
    let backId = NSUserInterfaceItemIdentifier("GreyboardTileBack")
    let iconId = NSUserInterfaceItemIdentifier("GreyboardTileIcon")
    for sub in cell.subviews where sub.identifier == backId || sub.identifier == iconId {
        sub.removeFromSuperview()
    }

    let backView = GreyboardGradientTileView(frame: .zero)
    backView.identifier = backId
    backView.translatesAutoresizingMaskIntoConstraints = false
    backView.configure(isPinned: isPinned)

    if let firstSub = cell.subviews.first {
        cell.addSubview(backView, positioned: .below, relativeTo: firstSub)
    } else {
        cell.addSubview(backView)
    }

    NSLayoutConstraint.activate([
        backView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 52),
        backView.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
        backView.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),
        backView.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -2)
    ])

    var symbolField: NSTextField?
    var typeHints: [String] = []
    var hasLinkButton = false

    for sub in cell.subviews {
        if let field = sub as? NSTextField {
            field.alphaValue = 1.0
            if field.alignment == .center {
                symbolField = field
                typeHints.append(field.stringValue)
            } else if field.font?.pointSize ?? 12 >= 11 {
                field.textColor = NSColor.white
            } else {
                field.textColor = NSColor(calibratedWhite: 0.78, alpha: 1.0)
                if field.stringValue != "●" {
                    typeHints.append(field.stringValue)
                }
            }
        } else if let btn = sub as? NSButton {
            btn.alphaValue = 1.0
            hasLinkButton = true
        }
    }

    if let sym = symbolField {
        sym.isHidden = true
        if hasLinkButton { typeHints.insert("url", at: 0) }
        let symbolName = greyboardSymbolName(for: typeHints.joined(separator: " "))

        // Render Finder thumbnails/icons freely at 46x46 without a restricting box;
        // keep the detached carbon-glass tile for non-Finder SF Symbols.
        let finderThumbId = NSUserInterfaceItemIdentifier("GreyboardFinderThumb")
        if let finderImg = (cell.subviews.first(where: { $0.identifier == finderThumbId }) as? NSImageView)?.image {
            let iv = NSImageView(frame: NSRect(x: 2, y: 7, width: 46, height: 46))
            iv.identifier = iconId
            iv.image = finderImg
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true
            iv.layer?.cornerRadius = 7
            iv.layer?.masksToBounds = true
            cell.addSubview(iv)
        } else {
            let iconTile = GreyboardGradientTileView(frame: NSRect(x: 4, y: 10, width: 42, height: 42))
            iconTile.identifier = iconId
            iconTile.configure(isPinned: isPinned)

            let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            let img = (NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: nil))?
                .withSymbolConfiguration(cfg)

            let iv = NSImageView(frame: NSRect(x: 10, y: 10, width: 22, height: 22))
            iv.image = img
            iv.imageScaling = .scaleProportionallyDown
            iv.contentTintColor = .white
            iconTile.addSubview(iv)

            cell.addSubview(iconTile)
        }
    }
}

private func greyboardStyleGlassButton(_ button: NSButton) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.borderWidth = 0.75
    button.layer?.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 0.85).cgColor
    button.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    button.contentTintColor = .white
}

    private func greyboardIsMediaTile(_ entry: DisplayEntry) -> Bool {
        guard entry.image != nil else { return false }
        let mediaTypes: Set<String> = ["IMAGE", "PNG", "JPG", "JPEG", "MP4"]
        for t in entry.history.primaryTypes {
            if mediaTypes.contains(t.uppercased()) { return true }
        }
        let p = entry.preview.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return p.hasSuffix(".png") || p.hasSuffix(".jpg") || p.hasSuffix(".jpeg") || p.hasSuffix(".mp4")
    }

    private func greyboardImageRunOffset(at row: Int) -> Int? {
        guard row >= 0, row < filteredEntries.count, greyboardIsMediaTile(filteredEntries[row]) else { return nil }
        var offset = 0
        var idx = row - 1
        while idx >= 0, greyboardIsMediaTile(filteredEntries[idx]) {
            offset += 1
            idx -= 1
        }
        return offset
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        return GreyboardCleanRowView()
    }

    private func greyboardHandleSquareSelect(row: Int, event: NSEvent) {
        guard row >= 0, row < filteredEntries.count else { return }
        if event.modifierFlags.contains(.command) {
            if tableView.selectedRowIndexes.contains(row) {
                tableView.deselectRow(row)
            } else {
                tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: true)
            }
        } else if event.modifierFlags.contains(.shift), tableView.selectedRow >= 0 {
            let lo = min(tableView.selectedRow, row)
            let hi = max(tableView.selectedRow, row)
            tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: true)
        } else {
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        tableView.reloadData()
    }

    private func greyboardHandleSquareDoubleClick(row: Int) {
        guard row >= 0, row < filteredEntries.count else { return }
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        restore(filteredEntries[row].history)
        pasteIntoPreviousApplication()
    }

    @objc private func greyboardPasteSelectedItems() {
        let rows = tableView.selectedRowIndexes.sorted().filter { $0 >= 0 && $0 < filteredEntries.count }
        guard !rows.isEmpty else { return }
        let itemsToPaste = rows.map { filteredEntries[$0].history }
        tableView.deselectAll(nil)

        if itemsToPaste.count == 1 {
            restore(itemsToPaste[0])
            pasteIntoPreviousApplication()
            return
        }
        for (i, historyItem) in itemsToPaste.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) { [weak self] in
                guard let self = self else { return }
                self.restore(historyItem)
                self.pasteIntoPreviousApplication()
            }
        }
    }

    @objc private func greyboardClearSelectedItems() {
        deleteSelected()
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row >= 0 && row < filteredEntries.count else { return 62 }
        if let offset = greyboardImageRunOffset(at: row) {
            return (offset % 2 == 1) ? 0.001 : 168
        }
        return 62
    }

    func buildUI() {

        let width: CGFloat = 390
        let height: CGFloat = 500

        window =
            GreyboardWindow(
                contentRect:
                    NSRect(
                        x: (
                            NSScreen.main?.visibleFrame.maxX
                            ?? NSScreen.screens.first?.visibleFrame.maxX
                            ?? 1440
                        ) - width - 24,
                        y: (
                            NSScreen.main?.visibleFrame.maxY
                            ?? NSScreen.screens.first?.visibleFrame.maxY
                            ?? 900
                        ) - height - 24,
                        width: width,
                        height: height
                    ),
                styleMask: [
                    .borderless,
                    .nonactivatingPanel
                ],
                backing: .buffered,
                defer: false
            )

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.worksWhenModal = true

        // Make the utility panel eligible to appear in the
        // currently active full-screen app/Space.
        window.collectionBehavior = [
            .canJoinAllApplications,
            .canJoinAllSpaces,
            .fullScreenAuxiliary
        ]

        window.commandDeleteHandler = {
            self.deleteSelected()
        }

        window.undoHandler = {
            self.undoLastBinItem()
        }

        let surfaceHost = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        surfaceHost.wantsLayer = true
        surfaceHost.layer?.cornerRadius = 16
        surfaceHost.layer?.masksToBounds = true
        surfaceHost.layer?.borderWidth = 0.5
        surfaceHost.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor

        let background =
            NSVisualEffectView(
                frame:
                    NSRect(
                        x: 0,
                        y: 0,
                        width: width,
                        height: height
                    )
            )

        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 0.72
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        background.isHidden = true
        surfaceHost.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        surfaceHost.addSubview(background)
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor.white.withAlphaComponent(0.0001)
        greyboardApplyWindowFrostBlur(window, radius: 30)

        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .regular
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.14)
            surfaceHost.addSubview(nativeGlass)
        }

        // Pulled-down top latch so the full arch stays completely unclipped
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: (width - 132) / 2, y: height - 38, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DMakeScale(0.86, 0.86, 1.0)
        surfaceHost.addSubview(topLatch)

        window.contentView = surfaceHost

        // Title

        let title =
            NSTextField(
                labelWithString: "Clipboard"
            )

        title.frame =
            NSRect(
                x: 17,
                y: height - 38,
                width: 160,
                height: 22
            )

        title.font =
            NSFont.systemFont(
                ofSize: 15,
                weight: .semibold
            )
        title.isHidden = true

        // Search

        searchField =
            NSSearchField(
                frame:
                    NSRect(
                        x: 14,
                        y: height - 66,
                        width: width - 28,
                        height: 27
                    )
            )

        searchField.placeholderString =
            "Search Clipboard"

        searchField.delegate = self
        searchField.wantsLayer = true
        searchField.layer?.cornerRadius = 8
        searchField.layer?.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 0.85).cgColor
        searchField.layer?.borderWidth = 0.75
        searchField.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

        surfaceHost.addSubview(searchField)

        // Recent

        let recent =
            makeButton(
                title: "Recent",
                action: #selector(showRecent)
            )

        recent.frame =
            NSRect(
                x: 14,
                y: height - 94,
                width: 72,
                height: 23
            )

        greyboardStyleGlassButton(recent)
        surfaceHost.addSubview(recent)

        // Pinned

        let pinned =
            makeButton(
                title: "Pinned",
                action: #selector(showPinned)
            )

        pinned.frame =
            NSRect(
                x: 90,
                y: height - 94,
                width: 72,
                height: 23
            )

        greyboardStyleGlassButton(pinned)
        surfaceHost.addSubview(pinned)

        // Clear All

        let stayBtn =
            makeButton(
                title: "Stay",
                action: #selector(greyboardToggleStay(_:))
            )
        stayBtn.identifier = NSUserInterfaceItemIdentifier("GreyboardStayBtn")
        stayBtn.frame =
            NSRect(
                x: width - 68,
                y: height - 30,
                width: 54,
                height: 20
            )
        greyboardStyleGlassButton(stayBtn)
        surfaceHost.addSubview(stayBtn)
        greyboardStayButtonRef = stayBtn
        greyboardSyncStayButton()

        greyboardSyncStayButton()

        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.greyboardHandleFlagsChanged(event.modifierFlags)
            return event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            DispatchQueue.main.async {
                self?.greyboardHandleFlagsChanged(flags)
            }
        }

        var shiftAnchor: Int? = nil
        var shiftCursor: Int? = nil
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self,
                  self.window?.isVisible == true,
                  self.filteredEntries.count > 0 else {
                return event
            }
            let delta: Int
            switch event.keyCode {
            case 125: delta = 1   // Down Arrow
            case 126: delta = -1  // Up Arrow
            case 124: delta = 1   // Right Arrow
            case 123: delta = -1  // Left Arrow
            default:
                return event
            }
            if !event.modifierFlags.contains(.shift) {
                shiftAnchor = nil
                shiftCursor = nil
                return event
            }
            if shiftAnchor == nil || self.tableView.selectedRowIndexes.count <= 1 {
                let base = self.tableView.selectedRow >= 0 ? self.tableView.selectedRow : 0
                shiftAnchor = base
                shiftCursor = base
            }
            let anchor = shiftAnchor ?? 0
            let nextRow = max(0, min(self.filteredEntries.count - 1, (shiftCursor ?? anchor) + delta))
            shiftCursor = nextRow
            let lo = min(anchor, nextRow)
            let hi = max(anchor, nextRow)
            self.tableView.selectRowIndexes(IndexSet(integersIn: lo...hi), byExtendingSelection: false)
            self.tableView.scrollRowToVisible(nextRow)
            return nil
        }

        let clear =
            makeButton(
                title: "Clear All",
                action: #selector(clearAll)
            )

        clear.frame =
            NSRect(
                x: width - 82,
                y: height - 94,
                width: 68,
                height: 23
            )

        greyboardStyleGlassButton(clear)
        surfaceHost.addSubview(clear)

        // Table

        let scroll =
            NSScrollView(
                frame:
                    NSRect(
                        x: 8,
                        y: 8,
                        width: width - 16,
                        height: height - 106
                    )
            )

        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        tableView =
            GreyboardTableView(
                frame: scroll.bounds
            )

        tableView.headerView = nil
        tableView.rowHeight = 64

        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true

        // Top-bar Paste All button beside Clear All (visible only when 2+ items are selected)
        let pasteAllTopBtn = makeButton(title: "Paste All", action: #selector(greyboardPasteSelectedItems))
        pasteAllTopBtn.frame = NSRect(x: width - 170, y: height - 94, width: 84, height: 23)
        greyboardStyleGlassButton(pasteAllTopBtn)
        pasteAllTopBtn.isHidden = true
        surfaceHost.addSubview(pasteAllTopBtn)

        NotificationCenter.default.addObserver(
            forName: NSTableView.selectionDidChangeNotification,
            object: tableView,
            queue: .main
        ) { [weak self, weak pasteAllTopBtn] _ in
            guard let self = self else { return }
            let selected = self.tableView.selectedRowIndexes
            let count = selected.count
            pasteAllTopBtn?.isHidden = (count < 2)
            if count >= 2 {
                pasteAllTopBtn?.title = "Paste All (\(count))"
            }
            self.tableView.enumerateAvailableRowViews { rowView, _ in
                for col in 0..<rowView.numberOfColumns {
                    if let cell = rowView.view(atColumn: col) as? NSTableCellView {
                        for sub in cell.subviews {
                            if let card = sub as? GreyboardImageCardView {
                                card.setSelectedState(selected.contains(card.targetRow))
                            }
                        }
                    }
                }
            }
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self,
                  event.modifierFlags.contains(.control),
                  event.charactersIgnoringModifiers?.lowercased() == "v",
                  !self.tableView.selectedRowIndexes.isEmpty else {
                return event
            }
            self.greyboardPasteSelectedItems()
            return nil
        }

        tableView.selectionHighlightStyle = .regular
        tableView.backgroundColor = .clear

        tableView.dataSource = self
        tableView.delegate = self

        if let greyboardTable =
            tableView as? GreyboardTableView {

            greyboardTable.doubleClickHandler = {
                [weak self] in

                self?.handleDoubleClick()
            }

            greyboardTable.spaceHandler = {
                [weak self] in

                self?.showGreyboardQuickLookForSelected()
            }
        }


        // Double-click = paste.
        // Single click = selection only.
        tableView.target = self
        tableView.doubleAction =
            #selector(doubleClickedClipboardItem)

        // Dragging

        tableView.registerForDraggedTypes(
            [.string]
        )

        tableView.setDraggingSourceOperationMask(
            .move,
            forLocal: true
        )

        // Context menu

        let menu =
            NSMenu()

        menu.delegate = self

        menu.addItem(
            NSMenuItem(
                title: "Pin",
                action: #selector(contextPin),
                keyEquivalent: ""
            )
        )

        menu.addItem(
            NSMenuItem.separator()
        )

        let openClipboardItem =
            NSMenuItem(
                title: "Open Clipboard",
                action: nil,
                keyEquivalent: ""
            )

        let clipboardSubmenu = NSMenu()

        clipboardSubmenu.addItem(
            NSMenuItem(
                title: "Open",
                action: #selector(contextOpenClipboard),
                keyEquivalent: ""
            )
        )

        clipboardSubmenu.addItem(
            NSMenuItem(
                title: "Paste Selected",
                action: #selector(contextPasteSelected),
                keyEquivalent: ""
            )
        )

        openClipboardItem.submenu =
            clipboardSubmenu

        menu.addItem(openClipboardItem)

        menu.addItem(
            NSMenuItem.separator()
        )

        menu.addItem(
            NSMenuItem(
                title: "Delete",
                action: #selector(contextDelete),
                keyEquivalent: ""
            )
        )

        tableView.menu = menu

        let column =
            NSTableColumn(
                identifier:
                    NSUserInterfaceItemIdentifier(
                        "Clipboard"
                    )
            )

        column.width =
            width - 16

        tableView.addTableColumn(column)

        scroll.documentView =
            tableView

        surfaceHost.addSubview(scroll)

        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.scrollerStyle = .overlay
        if let vScroller = scroll.verticalScroller {
            vScroller.controlSize = .mini
        }

        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scroll.contentView,
            queue: .main
        ) { [weak clipView = scroll.contentView] _ in
            guard let cv = clipView else { return }
            if cv.bounds.origin.x < 0 {
                var fixed = cv.bounds
                fixed.origin.x = 0
                cv.bounds = fixed
            }
        }

        // Greyboard stays hidden after launch.
        // The Clipboard is summoned by the global shortcut.
        window.orderOut(nil)
    }

    func makeButton(
        title: String,
        action: Selector
    ) -> NSButton {

        let button =
            NSButton(
                title: title,
                target: self,
                action: action
            )

        button.bezelStyle =
            .texturedRounded

        button.font =
            NSFont.systemFont(
                ofSize: 10,
                weight: .medium
            )

        return button
    }

    // --------------------------------------------------------
    // Search
    // --------------------------------------------------------

    func controlTextDidChange(
        _ notification: Notification
    ) {

        applyFilter()
    }

    func applyFilter() {

        let query =
            searchField?.stringValue
                .lowercased()
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                ?? ""

        filteredEntries =
            entries.filter { entry in

                let tabMatch =
                    !showingPinned ||
                    entry.history.pinned

                let searchMatch =
                    query.isEmpty ||
                    entry.preview
                        .lowercased()
                        .contains(query) ||
                    entry.history.id
                        .lowercased()
                        .contains(query) ||
                    entry.history.primaryTypes
                        .joined(separator: " ")
                        .lowercased()
                        .contains(query)

                return tabMatch && searchMatch
            }

        tableView?.reloadData()
    }

    @objc
    func showRecent() {

        showingPinned = false
        applyFilter()
    }

    @objc
    func showPinned() {

        showingPinned = true
        applyFilter()
    }

    // --------------------------------------------------------
    // LIVE CLIPBOARD WATCHER
    // --------------------------------------------------------

    func startClipboardWatcher() {

        clipboardTimer =
            Timer.scheduledTimer(
                withTimeInterval: 0.25,
                repeats: true
            ) { [weak self] _ in

                self?.pollClipboard()
            }

        print(
            "[Greyboard] Live clipboard watcher started."
        )
    }

    func pollClipboard() {

        let pasteboard =
            NSPasteboard.general

        let current =
            pasteboard.changeCount

        guard current != lastChangeCount else {
            return
        }

        lastChangeCount =
            current

        captureClipboard(
            changeCount: current
        )
    }

    func captureClipboard(
        changeCount: Int
    ) {

        let pasteboard =
            NSPasteboard.general

        guard
            let pasteboardItems =
                pasteboard.pasteboardItems,
            !pasteboardItems.isEmpty
        else {
            return
        }

        let id =
            UUID().uuidString

        let folder =
            clipboardFolder
                .appendingPathComponent(id)

        do {

            try FileManager.default.createDirectory(
                at: folder,
                withIntermediateDirectories: true
            )

            var storedItems:
                [ClipboardItemRecord] = []

            var classifications:
                [String] = []

            var totalRepresentations = 0

            for (
                itemIndex,
                pasteboardItem
            ) in pasteboardItems.enumerated() {

                var storedRepresentations:
                    [ClipboardRepresentation] = []

                for type in pasteboardItem.types {

                    guard
                        let data =
                            pasteboardItem.data(
                                forType: type
                            )
                    else {
                        continue
                    }

                    let hash =
                        SHA256.hash(data: data)
                            .map {
                                String(
                                    format: "%02x",
                                    $0
                                )
                            }
                            .joined()

                    let fileName =
                        String(
                            format: "%03d-%@.bin",
                            totalRepresentations,
                            hash
                        )

                    let file =
                        folder
                            .appendingPathComponent(
                                fileName
                            )

                    try data.write(
                        to: file,
                        options: [.atomic]
                    )

                    storedRepresentations.append(
                        ClipboardRepresentation(
                            type: type.rawValue,
                            fileName: fileName,
                            byteCount: data.count,
                            sha256: hash
                        )
                    )

                    // Classification is intentionally deferred.
                    // One clipboard object can expose many representations.
                    // The final classification is based on the object itself.

                    totalRepresentations += 1
                }

                storedItems.append(
                    ClipboardItemRecord(
                        itemIndex: itemIndex,
                        representations:
                            storedRepresentations
                    )
                )
            }

            let record =
                ClipboardRecord(
                    id: id,
                    changeCount: changeCount,
                    itemCount: storedItems.count,
                    items: storedItems,
                    capturedAt: Date()
                )

            let encoder =
                JSONEncoder()

            encoder.outputFormatting =
                [.prettyPrinted, .sortedKeys]

            encoder.dateEncodingStrategy =
                .iso8601

            let recordData =
                try encoder.encode(record)

            try recordData.write(
                to:
                    folder.appendingPathComponent(
                        "record.json"
                    ),
                options: [.atomic]
            )

            var finalClassifications =
                classifications

            if
                let firstItem =
                    pasteboardItems.first,

                let textType =
                    firstItem.types.first(
                        where: {
                            let lower =
                                $0.rawValue.lowercased()

                            return
                                lower.contains("utf8") ||
                                lower.contains("utf16") ||
                                lower == "public.plain-text"
                        }
                    ),

                let text =
                    firstItem.string(
                        forType: textType
                    ),

                greyboardWebURL(
                    from: text
                ) != nil
            {
                finalClassifications.removeAll {
                    $0 == "TEXT"
                }

                if !finalClassifications.contains(
                    "URL"
                ) {
                    finalClassifications.append(
                        "URL"
                    )
                }
            }

            let historyEntry =
                ClipboardHistoryEntry(
                    id: id,
                    capturedAt: record.capturedAt,
                    itemCount: record.itemCount,
                    representationCount:
                        totalRepresentations,
                    primaryTypes:
                        storedItems
                            .prefix(8)
                            .map {
                                classifyClipboardItem(
                                    $0.representations,
                                    folder: folder
                                )
                            },
                    pinned: false,
                    sourceKind: "CLIPBOARD",
                    sourcePath: nil
                )

            let display =
                makeDisplayEntry(
                    historyEntry
                )

            entries.insert(
                display,
                at: 0
            )

            applyFilter()

            saveHistory()

            print("")
            print(
                "[Greyboard] NEW CLIPBOARD ITEM"
            )
            print(
                "  \(id)"
            )
            print(
                "  \(totalRepresentations) representations"
            )
            print(
                "  \(classifications.joined(separator: ", "))"
            )
            print("")

        } catch {

            print(
                "[Greyboard] Clipboard capture failed:"
            )

            print(error)

            try? FileManager.default.removeItem(
                at: folder
            )
        }
    }

    // --------------------------------------------------------
    // Clipboard object classification
    // --------------------------------------------------------

    func fileExtensionFromFileURLData(_ data: Data) -> String? {

        guard let raw = String(
            data: data,
            encoding: .utf8
        ) else {
            return nil
        }

        let cleaned =
            raw
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

        guard
            let url = URL(string: cleaned)
        else {
            return nil
        }

        let filename =
            url
                .lastPathComponent
                .removingPercentEncoding
                ?? url.lastPathComponent

        guard
            let dot = filename.lastIndex(of: "."),
            dot < filename.index(before: filename.endIndex)
        else {
            return nil
        }

        let extensionName =
            String(
                filename[
                    filename.index(after: dot)...
                ]
            )
            .uppercased()

        guard !extensionName.isEmpty else {
            return nil
        }

        return extensionName
    }

    func filenameFromFileURLData(_ data: Data) -> String? {

        guard let raw = String(
            data: data,
            encoding: .utf8
        ) else {
            return nil
        }

        let cleaned =
            raw
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

        guard
            let url = URL(string: cleaned)
        else {
            return nil
        }

        return
            url
                .lastPathComponent
                .removingPercentEncoding
                ?? url.lastPathComponent
    }

    func classifyClipboardItem(
        _ representations: [ClipboardRepresentation],
        folder: URL
    ) -> String {

        // A file reference is the object itself.
        // Do this BEFORE looking at its text representation.
        if let fileRepresentation =
            representations.first(where: {
                $0.type.lowercased() == "public.file-url"
            }) {

            let fileURL =
                folder.appendingPathComponent(
                    fileRepresentation.fileName
                )

            if let data =
                try? Data(contentsOf: fileURL),
               let extensionName =
                fileExtensionFromFileURLData(data) {

                return extensionName
            }

            return "FILE"
        }

        // Actual image data.
        if representations.contains(where: {
            let type = $0.type.lowercased()
            return type == "public.png" ||
                   type == "public.tiff" ||
                   type == "public.jpeg" ||
                   type.contains("image")
        }) {
            return "IMAGE"
        }

        // Actual PDF representation.
        if representations.contains(where: {
            $0.type.lowercased().contains("pdf")
        }) {
            return "PDF"
        }

        // Explicit document/spreadsheet formats.
        if representations.contains(where: {
            let type = $0.type.lowercased()
            return type.contains("docx") ||
                   type.contains("word")
        }) {
            return "DOCX"
        }

        if representations.contains(where: {
            let type = $0.type.lowercased()
            return type.contains("xlsx") ||
                   type.contains("spreadsheet")
        }) {
            return "XLSX"
        }

        if representations.contains(where: {
            $0.type.lowercased().contains("html")
        }) {
            return "HTML"
        }

        if representations.contains(where: {
            let type = $0.type.lowercased()
            return type.contains("utf8") ||
                   type.contains("utf16") ||
                   type == "public.rtf" ||
                   type == "com.apple.flat-rtfd"
        }) {
            return "TEXT"
        }

        if representations.contains(where: {
            $0.type.lowercased().contains("url")
        }) {
            return "URL"
        }

        return "OTHER"
    }

    func classifyType(
        _ type: String
    ) -> String {

        let lower =
            type.lowercased()

        if lower.contains("png") ||
           lower.contains("tiff") ||
           lower.contains("jpeg") ||
           lower.contains("image") {
            return "IMAGE"
        }

        if lower.contains("pdf") {
            return "PDF"
        }

        if lower.contains("docx") ||
           lower.contains("word") {
            return "DOCX"
        }

        if lower.contains("xlsx") ||
           lower.contains("spreadsheet") {
            return "XLSX"
        }

        if lower.contains("file-url") {
            return "FILE"
        }

        if lower.contains("url") {
            return "URL"
        }

        if lower.contains("html") {
            return "HTML"
        }

        if lower.contains("utf8") ||
           lower.contains("utf16") ||
           lower == "public.rtf" ||
           lower == "com.apple.flat-rtfd" {
            return "TEXT"
        }

        return "OTHER"
    }

    var greyboardQuickLookTemporaryURLs: [URL] = []

    func greyboardQuickLookURL(
        for entry: ClipboardHistoryEntry
    ) -> URL? {

        // Screenshots use the original PNG.
        if entry.sourceKind == "SCREENSHOT",
           let sourcePath = entry.sourcePath {

            return URL(
                fileURLWithPath: sourcePath
            )
        }

        let folder =
            clipboardFolder
                .appendingPathComponent(
                    entry.id
                )

        let recordURL =
            folder.appendingPathComponent(
                "record.json"
            )

        let decoder =
            JSONDecoder()

        decoder.dateDecodingStrategy =
            .iso8601

        guard
            let recordData =
                try? Data(
                    contentsOf: recordURL
                ),

            let record =
                try? decoder.decode(
                    ClipboardRecord.self,
                    from: recordData
                )
        else {
            return nil
        }

        for item in record.items {

            for rep in item.representations {

                let rawType =
                    rep.type.lowercased()

                let rawFile =
                    folder.appendingPathComponent(
                        rep.fileName
                    )

                guard
                    let data =
                        try? Data(
                            contentsOf: rawFile
                        )
                else {
                    continue
                }

                // Finder file reference.
                // Resolve it back to the ORIGINAL file.
                if rawType == "public.file-url" {

                    let pasteboard =
                        NSPasteboard.withUniqueName()

                    defer {
                        pasteboard.releaseGlobally()
                    }

                    pasteboard.clearContents()

                    guard
                        pasteboard.setData(
                            data,
                            forType: .fileURL
                        ),

                        let nsURL =
                            NSURL(
                                from: pasteboard
                            ),

                        let fileURL =
                            nsURL.filePathURL,

                        FileManager.default.fileExists(
                            atPath: fileURL.path
                        )
                    else {
                        continue
                    }

                    return fileURL
                }

                let extensionName: String?

                switch rawType {

                case "public.png":
                    extensionName = "png"

                case "public.jpeg",
                     "public.jpg":
                    extensionName = "jpg"

                case "public.tiff":
                    extensionName = "tiff"

                case "public.pdf",
                     "com.adobe.pdf":
                    extensionName = "pdf"

                default:

                    if
                        rawType.contains("utf8") ||
                        rawType.contains("utf16") ||
                        rawType == "public.plain-text"
                    {
                        extensionName = "txt"
                    } else {
                        extensionName = nil
                    }
                }

                guard
                    let extensionName
                else {
                    continue
                }

                let tempFolder =
                    FileManager.default
                        .temporaryDirectory
                        .appendingPathComponent(
                            "GreyboardQuickLook",
                            isDirectory: true
                        )

                try? FileManager.default
                    .createDirectory(
                        at: tempFolder,
                        withIntermediateDirectories: true
                    )

                let tempURL =
                    tempFolder.appendingPathComponent(
                        "\(entry.id).\(extensionName)"
                    )

                try? FileManager.default
                    .removeItem(
                        at: tempURL
                    )

                do {

                    try data.write(
                        to: tempURL,
                        options: [.atomic]
                    )

                    greyboardQuickLookTemporaryURLs
                        .append(
                            tempURL
                        )

                    return tempURL

                } catch {
                    continue
                }
            }
        }

        return nil
    }

    func showGreyboardQuickLookForSelected() {

        let row =
            tableView.selectedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {

            NSSound.beep()

            print(
                "[Greyboard] Quick Look: no selected item."
            )

            return
        }

        let entry =
            filteredEntries[row]

        guard
            let url =
                greyboardQuickLookURL(
                    for:
                        entry.history
                )
        else {

            NSSound.beep()

            print(
                "[Greyboard] Quick Look: no previewable file."
            )

            return
        }

        greyboardQuickLookItems = [
            GreyboardQuickLookItem(
                url:
                    url,
                title:
                    url.lastPathComponent
            )
        ]

        guard
            let panel =
                QLPreviewPanel.shared()
        else {

            NSSound.beep()

            print(
                "[Greyboard] Quick Look panel unavailable."
            )

            return
        }

        // Make Greyboard's window the responder-chain
        // controller of the shared Quick Look panel.
        window.makeFirstResponder(
            tableView
        )

        panel.updateController()

        guard
            panel.currentController != nil
        else {

            NSSound.beep()

            print(
                "[Greyboard] Greyboard did not acquire Quick Look control."
            )

            return
        }

        panel.reloadData()

        panel.makeKeyAndOrderFront(
            nil
        )

        print(
            "[Greyboard] Quick Look opened: \(url.path)"
        )
    }

    // --------------------------------------------------------
    // SCREENSHOT WATCHER
    // --------------------------------------------------------

    func startScreenshotWatcher() {
        loadClearedScreenshotKeys()

        screenshotTimer = Timer.scheduledTimer(
            withTimeInterval: 0.75,
            repeats: true
        ) { [weak self] _ in
            self?.scanScreenshots()
        }

        print("[Greyboard] Screenshot watcher started.")
        print("[Greyboard] Screenshot folder: \(screenshotFolder.path)")
        print("[Greyboard] Screenshot boundary: \(greyboardLaunchDate)")
    }

    func loadClearedScreenshotKeys() {
        guard
            let data = try? Data(contentsOf: clearedScreenshotKeysURL),
            let keys = try? JSONDecoder().decode(
                [String].self,
                from: data
            )
        else {
            return
        }

        clearedScreenshotKeys = Set(keys)
    }

    func saveClearedScreenshotKeys() {
        let keys =
            Array(clearedScreenshotKeys).sorted()

        guard
            let data = try? JSONEncoder().encode(keys)
        else {
            return
        }

        try? data.write(
            to: clearedScreenshotKeysURL,
            options: [.atomic]
        )
    }

    func screenshotContentHash(_ data: Data) -> String {
        SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    func screenshotDimensions(_ data: Data) -> (width: Int, height: Int) {
        guard let rep = NSBitmapImageRep(data: data) else {
            return (0, 0)
        }

        return (
            rep.pixelsWide,
            rep.pixelsHigh
        )
    }

    func screenshotKey(
        url: URL,
        data: Data,
        creationDate: Date,
        modificationDate: Date
    ) -> String {

        let dimensions = screenshotDimensions(data)
        let contentHash = screenshotContentHash(data)

        let canonical =
            """
            GB-SCREENSHOT-V1
            creation=\(creationDate.timeIntervalSince1970)
            modification=\(modificationDate.timeIntervalSince1970)
            filename=\(url.lastPathComponent)
            size=\(data.count)
            width=\(dimensions.width)
            height=\(dimensions.height)
            sha256=\(contentHash)
            """

        return SHA256.hash(data: Data(canonical.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

        func scanScreenshots() {

        let fm = FileManager.default

        guard
            let files = try? fm.contentsOfDirectory(
                at: screenshotFolder,
                includingPropertiesForKeys: [
                    .isRegularFileKey,
                    .creationDateKey,
                    .contentModificationDateKey,
                    .fileSizeKey
                ],
                options: [.skipsHiddenFiles]
            )
        else {
            return
        }

        for url in files
        where url.pathExtension.lowercased() == "png" {

            guard
                let values = try? url.resourceValues(
                    forKeys: [
                        .isRegularFileKey,
                        .creationDateKey,
                        .contentModificationDateKey
                    ]
                ),
                values.isRegularFile == true,
                let creationDate = values.creationDate
            else {
                continue
            }

            // HARD RULE:
            // anything created before Greyboard launched is old.
            if creationDate <= greyboardLaunchDate {
                continue
            }

            guard let data = try? Data(contentsOf: url) else {
                continue
            }

            let modificationDate =
                values.contentModificationDate ?? creationDate

            let key = screenshotKey(
                url: url,
                data: data,
                creationDate: creationDate,
                modificationDate: modificationDate
            )

            let id = "SCREENSHOT-\(key)"

            // Clear All explicitly removed this screenshot.
            // Do not resurrect it just because its source PNG
            // is still present in the screenshot folder.
            if clearedScreenshotKeys.contains(key) {
                continue
            }

            // One identity. No duplicate screenshot entries.
            if entries.contains(where: {
                $0.history.id == id
            }) {
                continue
            }

            let entry =
                ClipboardHistoryEntry(
                    id: id,
                    capturedAt: creationDate,
                    itemCount: 1,
                    representationCount: 1,
                    primaryTypes: ["IMAGE"],
                    pinned: false,
                    sourceKind: "SCREENSHOT",
                    sourcePath: url.path
                )

            entries.insert(
                makeDisplayEntry(entry),
                at: 0
            )

            print("")
            print("[Greyboard] SCREENSHOT INDEXED")
            print("  \(url.lastPathComponent)")
            print("  KEY: \(key)")
            print("")

            saveHistory()
            applyFilter()
        }
    }

    // --------------------------------------------------------
    // KEYBOARD MONITOR
    // --------------------------------------------------------

    var keyboardMonitor: Any?
    var globalClipboardShortcutMonitor: Any?
    var greyboardCarbonHotKey: EventHotKeyRef?
    var greyboardCarbonEventHandler: EventHandlerRef?
    var greyboardEventTap: CFMachPort?
    var greyboardEventTapSource: CFRunLoopSource?
    var clipboardDismissMouseMonitor: Any?

    func installCarbonClipboardShortcut() {
        // Remove any earlier registration owned by this delegate.
        if let hotKey = greyboardCarbonHotKey {
            UnregisterEventHotKey(hotKey)
            greyboardCarbonHotKey = nil
        }
        if let handler = greyboardCarbonEventHandler {
            RemoveEventHandler(handler)
            greyboardCarbonEventHandler = nil
        }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }

                var pressedID = EventHotKeyID()
                let readStatus = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &pressedID
                )

                guard readStatus == noErr else {
                    return readStatus
                }

                guard
                    pressedID.signature == OSType(0x47524244),
                    pressedID.id == 1
                else {
                    return OSStatus(eventNotHandledErr)
                }

                let delegate = Unmanaged<GreyboardAppDelegate>
                    .fromOpaque(userData)
                    .takeUnretainedValue()

                print("[Greyboard] CARBON CALLBACK RECEIVED.")
                DispatchQueue.main.async {
                    print("[Greyboard] Calling popover toggle on main thread.")
                    delegate.toggleClipboardPopover()
                }
                return noErr
            },
            1,
            &eventType,
            UnsafeMutableRawPointer(
                Unmanaged.passUnretained(self).toOpaque()
            ),
            &greyboardCarbonEventHandler
        )

        guard handlerStatus == noErr else {
            print("[Greyboard] Carbon handler failed: \(handlerStatus)")
            return
        }

        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x47524244)
        hotKeyID.id = 1

        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_Z),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &greyboardCarbonHotKey
        )

        if status == noErr {
            print("[Greyboard] Global shortcut registered: Control + Option + Z")
        } else {
            print("[Greyboard] Carbon hotkey registration failed: \(status)")
        }
    }

    func installGreyboardEventTapShortcut() {
        greyboardHotkeyStatus("installGreyboardEventTapShortcut ENTERED pid=\(ProcessInfo.processInfo.processIdentifier) AXIsProcessTrusted=\(AXIsProcessTrusted()) ListenAccess=\(CGPreflightListenEventAccess())")

        // Install once only.
        if greyboardEventTap != nil {
            print("[Greyboard] Event tap already installed; not duplicating.")
            return
        }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: greyboardEventTapCallback,
            userInfo: UnsafeMutableRawPointer(
                Unmanaged.passUnretained(self).toOpaque()
            )
        ) else {
            greyboardHotkeyStatus("TAP CREATION FAILED (requesting Accessibility prompt)")
            _ = AXIsProcessTrustedWithOptions(
                [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            )
            print("[Greyboard] EVENT TAP CREATION FAILED.")
            print("[Greyboard] Grant Accessibility permission, then relaunch.")
            return
        }

        guard let source = CFMachPortCreateRunLoopSource(
            kCFAllocatorDefault,
            tap,
            0
        ) else {
            print("[Greyboard] EVENT TAP: run loop source creation failed.")
            return
        }

        greyboardEventTap = tap
        greyboardEventTapSource = source
        greyboardEventTapRef = tap

        CFRunLoopAddSource(
            CFRunLoopGetCurrent(),
            source,
            .commonModes
        )
        CGEvent.tapEnable(tap: tap, enable: true)

        print(
            "[Greyboard] EVENT TAP INSTALLED. enabled=\(CGEvent.tapIsEnabled(tap: tap))"
        )
        greyboardHotkeyStatus("TAP INSTALLED enabled=\(CGEvent.tapIsEnabled(tap: tap))")
        print("[Greyboard] Global shortcut: Command + J")
    }

    var greyboardWatchdogTimer: Timer?
    var greyboardLastTrusted: Bool?

    func applicationWillTerminate(_ notification: Notification) {
        greyboardLog("INFO", "Greyboard is quitting normally.")
        if greyboardOwnsRunMarker {
            greyboardClearRunMarker()
        }
    }

    // Keeps the shortcut alive: every 15 seconds and after sleep or wake it
    // checks the shortcut tap and the Accessibility permission.
    func startGreyboardWatchdog() {
        greyboardWatchdogTimer?.invalidate()
        greyboardWatchdogTimer = Timer.scheduledTimer(
            withTimeInterval: 15,
            repeats: true
        ) { [weak self] _ in
            greyboardTouchRunMarker()
            self?.greyboardWatchdogTick(reason: "timer")
        }

        let names: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in names {
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                greyboardLog(
                    "INFO",
                    "System event: \(notification.name.rawValue). Checking the shortcut."
                )
                self?.greyboardWatchdogTick(
                    reason: notification.name.rawValue
                )
            }
        }

        greyboardLog(
            "INFO",
            "Watchdog started (checks every 15 seconds and after sleep or wake)."
        )
        greyboardWatchdogTick(reason: "startup")
    }

    func greyboardWatchdogTick(reason: String) {
        let trusted = AXIsProcessTrusted()
        if greyboardLastTrusted != trusted {
            if trusted {
                greyboardLog("INFO", "Accessibility permission is granted.")
            } else {
                greyboardLog(
                    "ERROR",
                    "Accessibility permission is MISSING. Grant it in System Settings > Privacy & Security > Accessibility."
                )
            }
            greyboardLastTrusted = trusted
        }

        // Without permission a new tap cannot be made, and retrying would
        // only pop up the permission dialog again and again.
        guard trusted else { return }

        if let tap = greyboardEventTap {
            if CGEvent.tapIsEnabled(tap: tap) { return }
            greyboardLog(
                "WARN",
                "Shortcut tap was switched off (\(reason)). Re-enabling."
            )
            CGEvent.tapEnable(tap: tap, enable: true)
            if CGEvent.tapIsEnabled(tap: tap) {
                greyboardLog("INFO", "Shortcut tap re-enabled.")
                return
            }
            greyboardLog("WARN", "Re-enable failed. Rebuilding the shortcut tap.")
            greyboardRemoveEventTap()
        }

        greyboardLog("INFO", "Installing the shortcut tap (\(reason)).")
        installGreyboardEventTapShortcut()
    }

    func greyboardRemoveEventTap() {
        if let source = greyboardEventTapSource {
            CFRunLoopRemoveSource(
                CFRunLoopGetCurrent(),
                source,
                .commonModes
            )
        }
        if let tap = greyboardEventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        greyboardEventTap = nil
        greyboardEventTapSource = nil
        greyboardEventTapRef = nil
    }

    func installKeyboardMonitor() {
        greyboardHotkeyStatus("installKeyboardMonitor ENTERED")

        if let monitor = keyboardMonitor {
            NSEvent.removeMonitor(monitor)
            keyboardMonitor = nil
        }

        if let monitor = globalClipboardShortcutMonitor {
            NSEvent.removeMonitor(monitor)
            globalClipboardShortcutMonitor = nil
        }

        if let monitor = clipboardDismissMouseMonitor {
            NSEvent.removeMonitor(monitor)
            clipboardDismissMouseMonitor = nil
        }

        // Greyboard-local editing shortcuts.
        keyboardMonitor =
            NSEvent.addLocalMonitorForEvents(
                matching: .keyDown
            ) { [weak self] event in

                guard
                    let self,
                    event.modifierFlags.contains(.command)
                else {
                    return event
                }

                // Command-Z
                if event.keyCode == 6 {

                    print("[Greyboard] CMD-Z detected.")
                    self.undoLastBinItem()
                    return nil
                }

                // Command-Delete
                if event.keyCode == 51 {

                    print("[Greyboard] CMD-DELETE detected.")
                    self.deleteSelected()
                    return nil
                }

                // Escape closes the Clipboard popover.
                if event.keyCode == 53 {

                    self.hideClipboardPopover()
                    return nil
                }

                return event
            }

        // Register the system-wide shortcut through Carbon.
        // Register the system-wide shortcut through a CGEvent tap.
        installGreyboardEventTapShortcut()

        // Clicking anywhere outside the Clipboard dismisses it.
        clipboardDismissMouseMonitor =
            NSEvent.addGlobalMonitorForEvents(
                matching: .leftMouseDown
            ) { [weak self] event in

                guard
                    let self,
                    let window = self.window,
                    window.isVisible
                else {
                    return
                }

                let point = NSEvent.mouseLocation

                if !window.frame.contains(point) {
                    DispatchQueue.main.async {
                        self.hideClipboardPopover()
                    }
                }
            }

        print("[Greyboard] Keyboard monitor installed.")
        print("[Greyboard] Clipboard shortcut: Command + J")
    }

    // --------------------------------------------------------
    // CLIPBOARD POPOVER
    // --------------------------------------------------------

    func toggleClipboardPopover() {

        greyboardHotkeyStatus("toggle entered: windowVisible=\(String(describing: window?.isVisible)) appActive=\(NSApp.isActive)")
        print("[Greyboard] TOGGLE FUNCTION ENTERED.")

        guard let window else {
            print("[Greyboard] ERROR: Popover window is nil.")
            return
        }

        print("[Greyboard] Window exists; visible=\\(window.isVisible).")

        if window.isVisible {
            hideClipboardPopover()
        } else {
            showClipboardPopover()
        }
    }

    func showClipboardPopover() {

        guard let window else {
            return
        }

        let width = window.frame.width
        let height = window.frame.height

        // Use the current pointer position as the natural anchor
        // for the keyboard-opened Clipboard popover.
        let mouse = NSEvent.mouseLocation

        guard
            let screen =
                NSScreen.screens.first(where: {
                    $0.frame.contains(mouse)
                })
                ?? NSScreen.main
        else {
            window.orderFrontRegardless()
            window.makeKey()
            window.makeFirstResponder(tableView)
            return
        }

        let visible = screen.visibleFrame
        let gap: CGFloat = 10

        // Prefer opening to the right of the pointer.
        var x = mouse.x + gap

        if x + width > visible.maxX {
            // Not enough room on the right:
            // naturally flip to the left.
            x = mouse.x - width - gap
        }

        x = max(
            visible.minX + 8,
            min(x, visible.maxX - width - 8)
        )

        var y = mouse.y - (height * 0.5)

        y = max(
            visible.minY + 8,
            min(y, visible.maxY - height - 8)
        )

        window.setFrameOrigin(
            NSPoint(x: x, y: y)
        )

        // Do NOT activate Greyboard.
        // The panel is a non-activating utility overlay, so
        // the current app remains the user's paste target.
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(tableView)

        greyboardHotkeyStatus("show done: visible=\(window.isVisible) frame=\(window.frame) level=\(window.level.rawValue) onActiveSpace=\(window.isOnActiveSpace) hidesOnDeactivate=\(window.hidesOnDeactivate) alpha=\(window.alphaValue) appActive=\(NSApp.isActive) screenFrame=\(String(describing: window.screen?.frame))")
        print(
            "[Greyboard] Clipboard popover opened at \(x), \(y)."
        )
    }

    func hideClipboardPopover() {
        if greyboardIsStayActive() && !greyboardAllowForceHide {
            return
        }
        tableView.deselectAll(nil)
        window?.orderOut(nil)
    }

    // --------------------------------------------------------
    // CLEAR ALL
    // --------------------------------------------------------

    @objc
    func clearAll() {
        guard !entries.isEmpty else {
            return
        }

        let removed =
            entries

        let count =
            removed.count

        // Mark all current screenshots in screenshotFolder as cleared so scanScreenshots() won't re-import them.
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(
            at: screenshotFolder,
            includingPropertiesForKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            for url in files where url.pathExtension.lowercased() == "png" {
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]),
                      values.isRegularFile == true,
                      let creationDate = values.creationDate,
                      let data = try? Data(contentsOf: url) else {
                    continue
                }
                let modDate = values.contentModificationDate ?? creationDate
                let key = screenshotKey(url: url, data: data, creationDate: creationDate, modificationDate: modDate)
                clearedScreenshotKeys.insert(key)
            }
            saveClearedScreenshotKeys()
        }

        // Move all current history into Bin.
        binEntries(
            removed.map {
                $0.history
            }
        )

        entries.removeAll()
        filteredEntries.removeAll()

        tableView.deselectAll(nil)
        tableView.reloadData()

        saveHistory()

        print(
            "[Greyboard] CLEAR ALL — \(count) item(s) moved to Bin."
        )
    }

    // --------------------------------------------------------
    // Table
    // --------------------------------------------------------

    func numberOfRows(
        in tableView: NSTableView
    ) -> Int {

        filteredEntries.count
    }

    func tableView(
        _ tableView: NSTableView,
        viewFor tableColumn: NSTableColumn?,
        row: Int
    ) -> NSView? {

        let entry =
            filteredEntries[row]

        let cell =
            NSTableCellView()

        // Image

        if greyboardIsMediaTile(entry), let image = entry.image {
            if let offset = greyboardImageRunOffset(at: row), offset % 2 == 1 {
                return cell
            }

            func makeSquareImageCard(itemImage: NSImage, targetRow: Int, orderText: String) -> NSView {
                let item = self.filteredEntries[targetRow]
                let card = GreyboardImageCardView(frame: .zero)
                card.translatesAutoresizingMaskIntoConstraints = false
                card.wantsLayer = true
                card.layer?.cornerRadius = 11
                card.layer?.masksToBounds = true
                card.layer?.borderWidth = 0.75
                card.layer?.borderColor = (
                    item.history.pinned
                    ? NSColor.white.withAlphaComponent(0.36)
                    : NSColor.white.withAlphaComponent(0.18)
                ).cgColor

                let thumb = NSView(frame: .zero)
                thumb.translatesAutoresizingMaskIntoConstraints = false
                thumb.wantsLayer = true
                thumb.layer?.contentsGravity = .resizeAspectFill
                thumb.layer?.contents = itemImage
                thumb.layer?.masksToBounds = true
                card.addSubview(thumb)

                let rawTag = item.history.primaryTypes.first(where: { $0 != "OTHER" }) ?? "IMAGE"
                let tagPill = NSView(frame: .zero)
                tagPill.translatesAutoresizingMaskIntoConstraints = false
                tagPill.wantsLayer = true
                tagPill.layer?.cornerRadius = 6
                tagPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
                tagPill.layer?.borderWidth = 0.5
                tagPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

                let tagLbl = NSTextField(labelWithString: rawTag.uppercased())
                tagLbl.translatesAutoresizingMaskIntoConstraints = false
                tagLbl.font = NSFont.monospacedSystemFont(ofSize: 9, weight: .semibold)
                tagLbl.textColor = NSColor.white
                tagPill.addSubview(tagLbl)
                card.addSubview(tagPill)

                let bottomPill = NSView(frame: .zero)
                bottomPill.translatesAutoresizingMaskIntoConstraints = false
                bottomPill.wantsLayer = true
                bottomPill.layer?.cornerRadius = 6
                bottomPill.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.60).cgColor
                bottomPill.layer?.borderWidth = 0.5
                bottomPill.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor

                let caption = item.preview.isEmpty || item.preview.lowercased() == "image"
                    ? "\(Int(itemImage.size.width))×\(Int(itemImage.size.height))"
                    : item.preview
                let bottomLbl = NSTextField(labelWithString: caption)
                bottomLbl.translatesAutoresizingMaskIntoConstraints = false
                bottomLbl.font = NSFont.systemFont(ofSize: 9.5, weight: .medium)
                bottomLbl.textColor = NSColor.white.withAlphaComponent(0.95)
                bottomLbl.lineBreakMode = NSLineBreakMode.byTruncatingTail
                bottomPill.addSubview(bottomLbl)
                card.addSubview(bottomPill)

                card.targetRow = targetRow
                card.onSelect = { [weak self] r, ev in
                    self?.greyboardHandleSquareSelect(row: r, event: ev)
                }
                card.onDoubleClick = { [weak self] r in
                    self?.greyboardHandleSquareDoubleClick(row: r)
                }
                card.onBeginExternalDrag = { [weak self] r, ev, srcView in
                    return self?.greyboardBeginExternalDrag(row: r, event: ev, sourceView: srcView) ?? false
                }

                NSLayoutConstraint.activate([
                    thumb.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                    thumb.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                    thumb.topAnchor.constraint(equalTo: card.topAnchor),
                    thumb.bottomAnchor.constraint(equalTo: card.bottomAnchor),

                    tagPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    tagPill.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
                    tagLbl.leadingAnchor.constraint(equalTo: tagPill.leadingAnchor, constant: 5),
                    tagLbl.trailingAnchor.constraint(equalTo: tagPill.trailingAnchor, constant: -5),
                    tagLbl.topAnchor.constraint(equalTo: tagPill.topAnchor, constant: 2),
                    tagLbl.bottomAnchor.constraint(equalTo: tagPill.bottomAnchor, constant: -2),

                    bottomPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 7),
                    bottomPill.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -7),
                    bottomPill.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -7),
                    bottomLbl.leadingAnchor.constraint(equalTo: bottomPill.leadingAnchor, constant: 6),
                    bottomLbl.trailingAnchor.constraint(equalTo: bottomPill.trailingAnchor, constant: -6),
                    bottomLbl.topAnchor.constraint(equalTo: bottomPill.topAnchor, constant: 2),
                    bottomLbl.bottomAnchor.constraint(equalTo: bottomPill.bottomAnchor, constant: -2)
                ])

                if item.history.pinned {
                    let pinDot = NSTextField(labelWithString: "●")
                    pinDot.translatesAutoresizingMaskIntoConstraints = false
                    pinDot.font = NSFont.systemFont(ofSize: 8)
                    pinDot.textColor = NSColor.white
                    card.addSubview(pinDot)
                    NSLayoutConstraint.activate([
                        pinDot.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
                        pinDot.topAnchor.constraint(equalTo: card.topAnchor, constant: 8)
                    ])
                }

                card.configureLift(orderText: orderText, isPinned: item.history.pinned)
                card.setSelectedState(tableView.selectedRowIndexes.contains(targetRow))
                return card
            }

            let runStart = (greyboardImageRunOffset(at: row) ?? 0) + 1
            let hasPartner = (row + 1 < filteredEntries.count && greyboardIsMediaTile(filteredEntries[row + 1]))
            let leftOrder = hasPartner ? "\(runStart) →" : "#\(runStart)"
            let leftCard = makeSquareImageCard(itemImage: image, targetRow: row, orderText: leftOrder)
            cell.addSubview(leftCard)

            if hasPartner, let partnerImage = filteredEntries[row + 1].image {
                let rightOrder = "\(runStart + 1)"
                let rightCard = makeSquareImageCard(itemImage: partnerImage, targetRow: row + 1, orderText: rightOrder)
                cell.addSubview(rightCard)

                NSLayoutConstraint.activate([
                    leftCard.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                    leftCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    leftCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),

                    rightCard.leadingAnchor.constraint(equalTo: leftCard.trailingAnchor, constant: 6),
                    rightCard.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                    rightCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    rightCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
                    rightCard.widthAnchor.constraint(equalTo: leftCard.widthAnchor)
                ])
            } else {
                NSLayoutConstraint.activate([
                    leftCard.centerXAnchor.constraint(equalTo: cell.centerXAnchor),
                    leftCard.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
                    leftCard.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
                    leftCard.widthAnchor.constraint(equalTo: cell.widthAnchor, multiplier: 0.74)
                ])
            }

            return cell

        } else {
            if let finderThumb = entry.image {
                let thumbHolder = NSImageView(frame: .zero)
                thumbHolder.identifier = NSUserInterfaceItemIdentifier("GreyboardFinderThumb")
                thumbHolder.image = finderThumb
                thumbHolder.isHidden = true
                cell.addSubview(thumbHolder)
            }

            let symbol =
                NSTextField(
                    labelWithString:
                        entry.symbol
                )

            symbol.frame =
                NSRect(
                    x: 10,
                    y: 18,
                    width: 42,
                    height: 28
                )

            symbol.alignment = .center

            symbol.font =
                NSFont.systemFont(
                    ofSize:
                        entry.symbol.count > 2
                        ? 9
                        : 21,
                    weight: .medium
                )

            cell.addSubview(symbol)
        }

        // Preview

        let preview =
            NSTextField(
                labelWithString:
                    entry.preview
            )

        preview.frame =
            NSRect(
                x: 62,
                y: 29,
                width: 285,
                height: 27
            )

        preview.maximumNumberOfLines = 2
        preview.lineBreakMode =
            .byTruncatingTail

        preview.font =
            NSFont.systemFont(
                ofSize: 12
            )

        if
            let url =
                greyboardWebURL(
                    from: entry.preview
                ) {

            let linkButton =
                NSButton(
                    title:
                        entry.preview,
                    target:
                        self,
                    action:
                        #selector(
                            openLinkButton(_:)
                        )
                )

            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 29,
                    width: 285,
                    height: 27
                )

            linkButton.isBordered =
                false

            linkButton.bezelStyle =
                .inline

            linkButton.alignment =
                .left

            linkButton.font =
                NSFont.systemFont(
                    ofSize: 12
                )

            linkButton.contentTintColor =
                .linkColor

            linkButton.tag =
                row

            linkButton.toolTip =
                url.absoluteString

            cell.addSubview(
                linkButton
            )

        } else {

            preview.textColor =
                .labelColor

            cell.addSubview(
                preview
            )
        }

        // Metadata

        let types =
            entry.history.primaryTypes
                .filter {
                    $0 != "OTHER"
                }
                .joined(
                    separator: " · "
                )

        if !types.isEmpty {

            let metadata =
                NSTextField(
                    labelWithString:
                        types
                )

            metadata.frame =
                NSRect(
                    x: 62,
                    y: 10,
                    width: 285,
                    height: 16
                )

            metadata.font =
                NSFont.systemFont(
                    ofSize: 9
                )

            metadata.textColor =
                .secondaryLabelColor

            cell.addSubview(
                metadata
            )
        }

        // Pin indicator

        if entry.history.pinned {

            let pin =
                NSTextField(
                    labelWithString: "●"
                )

            pin.frame =
                NSRect(
                    x: 352,
                    y: 22,
                    width: 12,
                    height: 16
                )

            pin.font =
                NSFont.systemFont(
                    ofSize: 7
                )

            pin.textColor =
                .secondaryLabelColor

            cell.addSubview(pin)
        }

        greyboardStyleTileCell(cell, isPinned: entry.history.pinned)

        return cell
    }

    // --------------------------------------------------------
    // Selection
    // --------------------------------------------------------

    func tableView(
        _ tableView: NSTableView,
        shouldSelectRow row: Int
    ) -> Bool {

        // Single click selects only.
        // Pasting happens on double-click.
        return true
    }

    @objc
    func doubleClickedClipboardItem() {

        let row =
            tableView.clickedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        restore(
            filteredEntries[row].history
        )
    }

    @objc
    func openLinkButton(
        _ sender: NSButton
    ) {

        let row =
            sender.tag

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        let entry =
            filteredEntries[row]

        guard
            let url =
                greyboardWebURL(
                    from: entry.preview
                )
        else {
            return
        }

        hideClipboardPopover()

        NSWorkspace.shared.open(
            url
        )

        print(
            "[Greyboard] Opened link: \(url.absoluteString)"
        )
    }

    @objc
    func handleDoubleClick() {

        let row =
            tableView.clickedRow >= 0
            ? tableView.clickedRow
            : tableView.selectedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        let entry =
            filteredEntries[row]

        if let url =
            greyboardWebURL(
                from: entry.preview
            ) {

            hideClipboardPopover()

            NSWorkspace.shared.open(
                url
            )

            print(
                "[Greyboard] Opened link: \(url.absoluteString)"
            )

            return
        }

        restore(
            entry.history
        )

        print(
            "[Greyboard] DOUBLE CLICK RESTORE: \(entry.history.id)"
        )

        pasteIntoPreviousApplication()
    }

    // --------------------------------------------------------
    // Context menu
    // --------------------------------------------------------

    func menuWillOpen(
        _ menu: NSMenu
    ) {
        for item in menu.items where item.title.localizedCaseInsensitiveContains("open clipboard") {
            item.isHidden = true
        }
        let selectedCount = tableView.selectedRowIndexes.count
        let pasteAllTitle = "Paste All (\(selectedCount))"
        if selectedCount >= 2 && !menu.items.contains(where: { $0.title.hasPrefix("Paste All") }) {
            let pasteAllItem = NSMenuItem(title: pasteAllTitle, action: #selector(greyboardPasteSelectedItems), keyEquivalent: "")
            pasteAllItem.target = self
            menu.insertItem(pasteAllItem, at: 0)
        }

        let row =
            tableView.clickedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        let entry =
            filteredEntries[row]

        menu.items[0].title =
            entry.history.pinned
            ? "Unpin"
            : "Pin"
    }

    @objc
    func contextOpenClipboard() {

        showClipboardPopover()
    }

    @objc
    func contextPasteSelected() {

        let row =
            tableView.clickedRow >= 0
            ? tableView.clickedRow
            : tableView.selectedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        let entry =
            filteredEntries[row]

        restore(entry.history)
        pasteIntoPreviousApplication()
    }

    @objc
    func contextPin() {

        let row =
            tableView.clickedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        togglePin(
            filteredEntries[row].history.id
        )
    }

    @objc
    func contextDelete() {

        let row =
            tableView.clickedRow

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return
        }

        let id =
            filteredEntries[row].history.id

        removeEntries(
            ids: [id]
        )
    }

    // --------------------------------------------------------
    // Pin
    // --------------------------------------------------------

    func togglePin(
        _ id: String
    ) {

        guard
            let index =
                entries.firstIndex(
                    where: {
                        $0.history.id == id
                    }
                )
        else {
            return
        }

        entries[index].history.pinned.toggle()

        saveHistory()
        applyFilter()

        print(
            "[Greyboard] \(entries[index].history.pinned ? "Pinned" : "Unpinned") \(id)"
        )
    }

    // --------------------------------------------------------
    // Delete
    // --------------------------------------------------------

    func deleteSelected() {

        let rows =
            tableView.selectedRowIndexes

        guard !rows.isEmpty else {
            return
        }

        let ids =
            rows.compactMap { row -> String? in

                guard
                    row >= 0,
                    row < filteredEntries.count
                else {
                    return nil
                }

                return filteredEntries[row]
                    .history.id
            }

        removeEntries(
            ids: ids
        )
    }

    func removeEntries(
        ids: [String]
    ) {
        guard !ids.isEmpty else {
            return
        }

        let removed =
            entries
                .filter {
                    ids.contains($0.history.id)
                }

        guard !removed.isEmpty else {
            return
        }

        // Newest deleted item must be the first Undo candidate.
        let newestFirst =
            removed.sorted {
                $0.history.capturedAt >
                $1.history.capturedAt
            }

        binEntries(
            newestFirst.map {
                $0.history
            }
        )

        entries.removeAll {
            ids.contains($0.history.id)
        }

        tableView.deselectAll(nil)

        saveHistory()
        applyFilter()

        print(
            "[Greyboard] Moved \(removed.count) item(s) to Bin."
        )
    }

    // --------------------------------------------------------
    // Drag reorder
    // --------------------------------------------------------

    func tableView(
        _ tableView: NSTableView,
        pasteboardWriterForRow row: Int
    ) -> NSPasteboardWriting? {

        guard
            row >= 0,
            row < filteredEntries.count
        else {
            return nil
        }

        let item =
            NSPasteboardItem()

        item.setString(
            filteredEntries[row].history.id,
            forType: .string
        )

        return item
    }

    func tableView(
        _ tableView: NSTableView,
        validateDrop info: NSDraggingInfo,
        proposedRow row: Int,
        proposedDropOperation operation:
            NSTableView.DropOperation
    ) -> NSDragOperation {

        guard
            operation == .above
        else {
            return []
        }

        return .move
    }

    func tableView(
        _ tableView: NSTableView,
        acceptDrop info: NSDraggingInfo,
        row: Int,
        dropOperation:
            NSTableView.DropOperation
    ) -> Bool {

        guard
            let id =
                info.draggingPasteboard.string(
                    forType: .string
                )
        else {
            return false
        }

        guard
            let source =
                entries.firstIndex(
                    where: {
                        $0.history.id == id
                    }
                )
        else {
            return false
        }

        let moving =
            entries.remove(
                at: source
            )

        // Determine destination in the complete
        // history array.

        var destinationID: String?

        if row < filteredEntries.count {
            destinationID =
                filteredEntries[row]
                    .history.id
        }

        if let destinationID,
           let destination =
            entries.firstIndex(
                where: {
                    $0.history.id ==
                        destinationID
                }
            ) {

            entries.insert(
                moving,
                at: destination
            )

        } else {

            entries.append(
                moving
            )
        }

        saveHistory()
        applyFilter()

        print(
            "[Greyboard] Reordered \(id)."
        )

        return true
    }

    // --------------------------------------------------------
    // Restore
    // --------------------------------------------------------

    func restore(
        _ entry: ClipboardHistoryEntry
    ) {

        // Screenshot restoration:
        // recompute the single Screenshot Key before restoring.
        if entry.sourceKind == "SCREENSHOT",
           let sourcePath = entry.sourcePath {

            let url = URL(fileURLWithPath: sourcePath)

            guard
                let data = try? Data(contentsOf: url),
                let values = try? url.resourceValues(
                    forKeys: [
                        .creationDateKey,
                        .contentModificationDateKey
                    ]
                ),
                let creationDate = values.creationDate
            else {
                print("[Greyboard] Screenshot unavailable.")
                return
            }

            let modificationDate =
                values.contentModificationDate ?? creationDate

            let key = screenshotKey(
                url: url,
                data: data,
                creationDate: creationDate,
                modificationDate: modificationDate
            )

            guard entry.id == "SCREENSHOT-\(key)" else {
                print("[Greyboard] Screenshot integrity check FAILED.")
                return
            }

            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setData(
                data,
                forType: .png
            )

            lastChangeCount = pasteboard.changeCount

            print("[Greyboard] Screenshot restored and verified.")
            return
        }

        let folder =
            clipboardFolder
                .appendingPathComponent(
                    entry.id
                )

        let recordURL =
            folder
                .appendingPathComponent(
                    "record.json"
                )

        let decoder =
            JSONDecoder()

        decoder.dateDecodingStrategy =
            .iso8601

        guard
            let recordData =
                try? Data(
                    contentsOf: recordURL
                ),
            let record =
                try? decoder.decode(
                    ClipboardRecord.self,
                    from: recordData
                )
        else {
            print(
                "[Greyboard] Restore failed — record missing."
            )
            return
        }

        var restored:
            [NSPasteboardItem] = []

        var verified = 0

        for item in record.items {

            let pasteboardItem =
                NSPasteboardItem()

            for rep in item.representations {

                let file =
                    folder
                        .appendingPathComponent(
                            rep.fileName
                        )

                guard
                    let data =
                        try? Data(
                            contentsOf: file
                        )
                else {
                    print(
                        "[Greyboard] Restore aborted — missing representation."
                    )
                    return
                }

                let hash =
                    SHA256.hash(data: data)
                        .map {
                            String(
                                format: "%02x",
                                $0
                            )
                        }
                        .joined()

                guard
                    hash == rep.sha256
                else {
                    print(
                        "[Greyboard] RESTORE ABORTED — HASH MISMATCH."
                    )
                    return
                }

                pasteboardItem.setData(
                    data,
                    forType:
                        NSPasteboard.PasteboardType(
                            rep.type
                        )
                )

                verified += 1
            }

            restored.append(
                pasteboardItem
            )
        }

        let pasteboard =
            NSPasteboard.general

        pasteboard.clearContents()

        guard
            pasteboard.writeObjects(
                restored
            )
        else {
            print(
                "[Greyboard] Pasteboard rejected restore."
            )
            return
        }

        // This clipboard change was caused by Greyboard itself.
        // Move the watcher baseline forward so restoration
        // does not become a new history entry.
        lastChangeCount =
            pasteboard.changeCount

        print(
            "[Greyboard] RESTORED \(entry.id) — \(verified) representations verified."
        )
    }
}

// MARK: - Launch

let app =
    NSApplication.shared

let delegate =
    GreyboardAppDelegate()

app.delegate =
    delegate

app.setActivationPolicy(.regular)

app.run()
