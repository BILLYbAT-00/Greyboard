import Darwin
import Cocoa
import LocalAuthentication
import ImageIO
import CoreGraphics
import QuickLookUI
import QuickLookThumbnailing
import CryptoKit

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

    var allowKeyFocus: Bool = true

    override var canBecomeKey: Bool {
        allowKeyFocus
    }

    override var canBecomeMain: Bool {
        false
    }

    var commandDeleteHandler: (() -> Void)?
    var undoHandler: (() -> Void)?
    var escapeHandler: (() -> Bool)?
    var allowSearchFocusHandler: ((NSPoint) -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            allowSearchFocusHandler?(event.locationInWindow)
        }
        super.sendEvent(event)
    }

    override func keyDown(
        with event: NSEvent
    ) {
        if event.keyCode == 53, escapeHandler?() == true {
            return
        }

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

// Lets GreyboardTypecaseModule.swift write to the same private log.
func greyboardDiagLog(_ level: String, _ message: String) {
    greyboardLog(level, message)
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

    // Command+J (Win+J) only. No Option, Control, or Shift.
    let flags = event.flags
    let isCmdJ = flags.contains(.maskCommand) && !flags.contains(.maskAlternate)
    guard
        isCmdJ,
        !flags.contains(.maskControl),
        !flags.contains(.maskShift)
    else {
        return Unmanaged.passUnretained(event)
    }
    greyboardHotkeyStatus("Cmd+J triggered")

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
    var greyboardDidPurgeCellsOnHide = false
    lazy var typecaseManager = GreyboardTypecaseManager(storageFolder: greyboardFolder)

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
    private var greyboardSettingsPopupView: NSView?
    private var greyboardSettingsClickMonitor: Any?
    private var greyboardSettingsKeyMonitor: Any?
    private weak var greyboardSettingsStayToggleRef: GreyboardLiquidGlassToggle?

    private func greyboardIsStayActive() -> Bool {
        return Self.greyboardStayPinned || NSEvent.modifierFlags.contains(.capsLock)
    }

    private func greyboardSyncStayButton() {
        let active = greyboardIsStayActive()
        if let btn = greyboardStayButtonRef {
            btn.title = ""
            btn.image = greyboardMakeSettingsGearImage(stayActive: active)
            btn.imagePosition = .imageOnly
            btn.imageScaling = .scaleNone
            btn.isBordered = false
            (btn.cell as? NSButtonCell)?.highlightsBy = []
            btn.wantsLayer = true
            btn.layer?.backgroundColor = NSColor.clear.cgColor
            btn.layer?.borderColor = NSColor.clear.cgColor
            btn.layer?.borderWidth = 0
            btn.layer?.cornerRadius = 0
            btn.layer?.shadowOpacity = 0
        }
        greyboardSettingsStayToggleRef?.setOn(active, animated: false)
    }

    private func greyboardHandleFlagsChanged(_ flags: NSEvent.ModifierFlags) {
        let capsNow = flags.contains(.capsLock)
        guard capsNow != Self.greyboardLastCapsLock else { return }
        Self.greyboardLastCapsLock = capsNow
        Self.greyboardStayPinned = capsNow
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
        if let img = greyboardLazyThumbnail(for: entry) {
            autoreleasepool {
                if let tiff = img.tiffRepresentation {
                    pbItem.setData(tiff, forType: .tiff)
                    if let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        pbItem.setData(png, forType: .png)
                    }
                }
                if let url = greyboardWriteTempDropFile(image: img, preferredName: "greyboard-\(row + 1)") {
                    pbItem.setString(url.absoluteString, forType: .fileURL)
                }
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
            return greyboardLazyThumbnail(for: entry) ?? NSImage(size: rect.size)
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

        // Keep Greyboard visible when Stay mode is pinned, while yielding key focus to target app.
        let keepOpenForStay = greyboardIsStayActive()
        if keepOpenForStay {
            window.allowKeyFocus = false
            window.becomesKeyOnlyIfNeeded = true
            window.makeFirstResponder(nil)
            window.resignKey()
        } else {
            window.orderOut(nil)
        }

        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: application)
        }
        application.activate()

        if keepOpenForStay {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self] in
                guard let self, let w = self.window else { return }
                w.allowKeyFocus = true
                w.becomesKeyOnlyIfNeeded = false
                if self.greyboardIsStayActive() {
                    w.orderFrontRegardless()
                }
            }
        }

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

    private var launchSettleWorkItem: DispatchWorkItem?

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
        greyboardInstallCaptureShortcutIfNeeded()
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

    private static var greyboardDidBackupHistoryThisLaunch = false

    private func greyboardRollingBackup(
        of fileURL: URL,
        label: String,
        keepLast: Int = 15
    ) {
        let fm = FileManager.default
        guard let oldData = try? Data(contentsOf: fileURL), !oldData.isEmpty else {
            return
        }
        let backupDir = greyboardFolder.appendingPathComponent("Backups", isDirectory: true)
        do {
            try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        } catch {
            return
        }
        let prefix = "\(label)-"
        let existing = ((try? fm.contentsOfDirectory(
            at: backupDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []).filter {
            let name = $0.lastPathComponent
            return name.hasPrefix(prefix) && name.hasSuffix(".json")
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }

        if let latest = existing.last,
           let latestData = try? Data(contentsOf: latest),
           latestData == oldData {
            return
        }

        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        let dest = backupDir.appendingPathComponent("\(prefix)\(stamp).json")
        do {
            try oldData.write(to: dest, options: [.atomic])
        } catch {
            return
        }

        var all = existing
        all.append(dest)
        if all.count > keepLast {
            for stale in all.prefix(all.count - keepLast) {
                try? fm.removeItem(at: stale)
            }
        }
    }

    func loadPinnedIDs() -> Set<String> {
        guard FileManager.default.fileExists(atPath: pinnedIDsURL.path) else {
            return []
        }
        guard let data = try? Data(contentsOf: pinnedIDsURL),
              let ids = try? JSONDecoder().decode([String].self, from: data) else {
            greyboardRollingBackup(of: pinnedIDsURL, label: "pinned-ids-corrupt")
            print("[Greyboard] WARNING: pinned-ids-v1.json unreadable; backed up.")
            return []
        }
        return Set(ids)
    }

    func savePinnedIDs(_ ids: [String]) {
        let uniqueSorted = Array(Set(ids)).sorted()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(uniqueSorted) else { return }
        if let oldData = try? Data(contentsOf: pinnedIDsURL), oldData != data {
            greyboardRollingBackup(of: pinnedIDsURL, label: "pinned-ids")
        }
        try? data.write(to: pinnedIDsURL, options: [.atomic])
    }

    func loadHistory() {
        var persistedPinned = loadPinnedIDs()
        var history: [ClipboardHistoryEntry] = []
        var historyDecodeFailed = false

        if let data = try? Data(contentsOf: historyURL) {
            let isoDecoder = JSONDecoder()
            isoDecoder.dateDecodingStrategy = .iso8601
            let rawDecoder = JSONDecoder()

            if let decoded = (try? isoDecoder.decode([ClipboardHistoryEntry].self, from: data))
                ?? (try? rawDecoder.decode([ClipboardHistoryEntry].self, from: data)) {
                history = decoded
            } else {
                historyDecodeFailed = true
                greyboardRollingBackup(of: historyURL, label: "clipboard-history-corrupt")
                let rescue = greyboardFolder.appendingPathComponent("clipboard-history-corrupt-\(Int(Date().timeIntervalSince1970)).json")
                try? data.write(to: rescue, options: [.atomic])
                print("[Greyboard] Backed up unreadable history to \(rescue.lastPathComponent)")
            }
        }

        // Remove only screenshots whose source file no longer exists on disk
        history.removeAll { item in
            guard item.sourceKind == "SCREENSHOT" || item.id.hasPrefix("SCREENSHOT-") else {
                return false
            }
            guard let path = item.sourcePath else { return true }
            return !FileManager.default.fileExists(atPath: path)
        }

        // Recover any surviving raw Clipboard folders on disk not in the Bin (always keep bundled entries)
        let binnedIDs = Set(clipboardBin.map { $0.id })
        let protectedBundleIDs = greyboardProtectedEntryIDs()
        var knownIDs = Set(history.map { $0.id })
        if let diskFolders = try? FileManager.default.contentsOfDirectory(
            at: clipboardFolder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            var recovered: [ClipboardHistoryEntry] = []
            for folder in diskFolders {
                let id = folder.lastPathComponent
                guard !knownIDs.contains(id), (!binnedIDs.contains(id) || protectedBundleIDs.contains(id)) else { continue }
                if let diskEntry = loadHistoryEntryFromDisk(id: id) {
                    recovered.append(diskEntry)
                    knownIDs.insert(id)
                }
            }
            if !recovered.isEmpty {
                recovered.sort { $0.capturedAt > $1.capturedAt }
                history.append(contentsOf: recovered)
                history.sort { $0.capturedAt > $1.capturedAt }
                print("[Greyboard] Recovered \(recovered.count) surviving clipboard items from disk.")
            }
        }

        // Merge pinned flags from both history and pinned-ids-v1.json
        for item in history where item.pinned {
            persistedPinned.insert(item.id)
        }

        history = history.map { item in
            ClipboardHistoryEntry(
                id: item.id,
                capturedAt: item.capturedAt,
                itemCount: item.itemCount,
                representationCount: item.representationCount,
                primaryTypes: item.primaryTypes,
                pinned: item.pinned || persistedPinned.contains(item.id),
                sourceKind: item.sourceKind,
                sourcePath: item.sourcePath,
                lastUsedAt: item.lastUsedAt
            )
        }
        history.sort { $0.capturedAt > $1.capturedAt }

        entries =
            history.map { original in
                let display = makeDisplayEntry(original)

                guard
                    greyboardWebURL(from: display.preview) != nil,
                    !original.primaryTypes.contains("URL")
                else {
                    return display
                }

                let normalized =
                    ClipboardHistoryEntry(
                        id: original.id,
                        capturedAt: original.capturedAt,
                        itemCount: original.itemCount,
                        representationCount: original.representationCount,
                        primaryTypes: ["URL"],
                        pinned: original.pinned,
                        sourceKind: original.sourceKind,
                        sourcePath: original.sourcePath,
                        lastUsedAt: original.lastUsedAt
                    )

                var updated = display
                updated.history = normalized
                updated.symbol = "↗"
                return updated
            }

        if !historyDecodeFailed {
            saveHistory(allowPinShrinking: false)
        } else {
            print("[Greyboard] Skipping saveHistory() on launch because clipboard-history.json failed to decode.")
        }
        applyFilter()

        print(
            "[Greyboard] Interaction UI loaded: \(entries.count) entries."
        )
    }

    private static var lastSavedPinnedSet: Set<String>?

    func saveHistory(allowPinShrinking: Bool = true) {
        let history =
            entries.map {
                $0.history
            }

        if history.isEmpty && !allowPinShrinking,
           let attrs = try? FileManager.default.attributesOfItem(atPath: historyURL.path),
           let sz = attrs[.size] as? NSNumber,
           sz.intValue > 16 {
            print("[Greyboard] Refusing to overwrite non-empty history with empty list during load.")
            return
        }

        var pinnedNow = history.filter { $0.pinned }.map { $0.id }
        if !allowPinShrinking {
            let existingPins = loadPinnedIDs()
            if !existingPins.isEmpty {
                pinnedNow = Array(Set(pinnedNow).union(existingPins))
            }
        }
        let pinnedSet = Set(pinnedNow)
        if Self.lastSavedPinnedSet != pinnedSet {
            savePinnedIDs(pinnedNow)
            Self.lastSavedPinnedSet = pinnedSet
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting =
            [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard
            let data =
                try? encoder.encode(history)
        else {
            return
        }

        let existingSize = ((try? FileManager.default.attributesOfItem(atPath: historyURL.path)[.size]) as? NSNumber)?.intValue ?? 0
        if !Self.greyboardDidBackupHistoryThisLaunch || (existingSize > 0 && data.count < existingSize) {
            greyboardRollingBackup(of: historyURL, label: "clipboard-history")
            Self.greyboardDidBackupHistoryThisLaunch = true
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

    private func greyboardAspectMaxPixelSize(
        for source: CGImageSource,
        targetSize: CGSize,
        hardCap: CGFloat = 960
    ) -> CGFloat {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pw = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let ph = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              pw > 0, ph > 0 else {
            return min(hardCap, max(targetSize.width, targetSize.height))
        }
        var w = CGFloat(pw)
        var h = CGFloat(ph)
        if let orient = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue,
           (5...8).contains(orient) {
            swap(&w, &h)
        }
        let scale = min(1.0, max(targetSize.width / w, targetSize.height / h))
        return min(hardCap, max(96, ceil(max(w, h) * scale)))
    }

    private func greyboardDownsampledThumbnail(
        from url: URL,
        targetSize: CGSize = CGSize(width: 580, height: 260)
    ) -> NSImage? {
        return autoreleasepool { () -> NSImage? in
            let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let src = CGImageSourceCreateWithURL(url as CFURL, sourceOpts as CFDictionary) else {
                return nil
            }
            let maxPx = greyboardAspectMaxPixelSize(for: src, targetSize: targetSize)
            let thumbOpts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPx
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else {
                return nil
            }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
    }

    private func greyboardDownsampledThumbnail(
        from data: Data,
        targetSize: CGSize = CGSize(width: 580, height: 260)
    ) -> NSImage? {
        return autoreleasepool { () -> NSImage? in
            let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
            guard let src = CGImageSourceCreateWithData(data as CFData, sourceOpts as CFDictionary) else {
                return nil
            }
            let maxPx = greyboardAspectMaxPixelSize(for: src, targetSize: targetSize)
            let thumbOpts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPx
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else {
                return nil
            }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
    }

    private static let greyboardThumbnailCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 18
        cache.totalCostLimit = 10 * 1024 * 1024
        return cache
    }()

    func greyboardLazyThumbnail(
        for entry: DisplayEntry,
        targetSize: CGSize = CGSize(width: 580, height: 260)
    ) -> NSImage? {
        if let existing = entry.image {
            return existing
        }
        let key = "\(entry.history.id)@\(Int(targetSize.width))x\(Int(targetSize.height))" as NSString
        if let cached = Self.greyboardThumbnailCache.object(forKey: key) {
            return cached
        }
        var loaded: NSImage?
        if entry.history.sourceKind == "SCREENSHOT",
           let sourcePath = entry.history.sourcePath {
            loaded = greyboardDownsampledThumbnail(from: URL(fileURLWithPath: sourcePath), targetSize: targetSize)
        } else if entry.history.sourceKind == "CLIPBOARD" || entry.history.sourceKind == nil {
            let folder = clipboardFolder.appendingPathComponent(entry.history.id)
            let recordURL = folder.appendingPathComponent("record.json")
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let data = try? Data(contentsOf: recordURL),
               let record = try? decoder.decode(ClipboardRecord.self, from: data) {
                outer: for item in record.items {
                    for rep in item.representations {
                        let type = rep.type.lowercased()
                        let ext = (rep.fileName as NSString).pathExtension.lowercased()
                        let isImgType = type == "public.png" || type == "public.tiff" || type == "public.jpeg"
                            || type == "public.heic" || type == "public.heif" || type == "public.webp"
                            || type == "org.webmproject.webp" || type == "com.compuserve.gif"
                            || type == "public.bmp" || type == "public.jpeg-2000"
                            || ["png", "jpg", "jpeg", "tiff", "tif", "heic", "heif", "webp", "gif", "bmp"].contains(ext)
                        if isImgType {
                            let file = folder.appendingPathComponent(rep.fileName)
                            if let img = greyboardDownsampledThumbnail(from: file, targetSize: targetSize) {
                                loaded = img
                                break outer
                            }
                        }
                    }
                }
            }
        }
        if let img = loaded {
            let estCost = Int(img.size.width * img.size.height * 4)
            Self.greyboardThumbnailCache.setObject(img, forKey: key, cost: max(1, estCost))
        }
        return loaded
    }

    func makeDisplayEntry(
        _ entry: ClipboardHistoryEntry
    ) -> DisplayEntry {

        // Screenshots use their original PNG as the source of truth.
        if entry.sourceKind == "SCREENSHOT",
           let sourcePath = entry.sourcePath {

            let exists = FileManager.default.fileExists(atPath: sourcePath)
            return DisplayEntry(
                history: entry,
                preview: exists ? "Screenshot" : "Screenshot unavailable",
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

                if FileManager.default.fileExists(atPath: file.path) {
                    return DisplayEntry(
                        history: entry,
                        preview: "Image",
                        image: nil,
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
    bail.strokeColor = NSColor(calibratedWhite: 0.88, alpha: 1.0).cgColor
    bail.lineWidth = 3.0
    bail.lineCap = .round
    latch.layer?.addSublayer(bail)

    // Sculpted clamp plate (100% solid opaque layers so it never shifts color over any backdrop)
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

    let plateBack = CAShapeLayer()
    plateBack.path = bodyPath
    plateBack.fillColor = NSColor(calibratedWhite: 0.12, alpha: 1.0).cgColor
    plateBack.strokeColor = NSColor(calibratedWhite: 0.28, alpha: 1.0).cgColor
    plateBack.lineWidth = 1.0
    latch.layer?.addSublayer(plateBack)

    let grad = CAGradientLayer()
    grad.frame = latch.bounds
    grad.colors = [
        NSColor(calibratedWhite: 0.88, alpha: 1.0).cgColor,
        NSColor(calibratedWhite: 0.72, alpha: 1.0).cgColor,
        NSColor(calibratedWhite: 0.56, alpha: 1.0).cgColor,
        NSColor(calibratedWhite: 0.80, alpha: 1.0).cgColor
    ]
    let mask = CAShapeLayer()
    mask.path = bodyPath
    grad.mask = mask
    latch.layer?.addSublayer(grad)

    let stroke = CAShapeLayer()
    stroke.path = bodyPath
    stroke.fillColor = NSColor.clear.cgColor
    stroke.strokeColor = NSColor(calibratedWhite: 0.92, alpha: 1.0).cgColor
    stroke.lineWidth = 0.85
    latch.layer?.addSublayer(stroke)

    let hinge = CAShapeLayer()
    hinge.path = CGPath(roundedRect: CGRect(x: 22, y: 14.5, width: 88, height: 3.0), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
    hinge.fillColor = NSColor(calibratedWhite: 0.18, alpha: 1.0).cgColor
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
        layer?.cornerRadius = 11
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = !selected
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
    private let sheenLayer = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let skin = GreyboardTheme.active
        wantsLayer = true
        layer?.cornerRadius = skin.cardRadius
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = skin.tileShadowOpacity
        layer?.shadowRadius = skin.tileShadowRadius
        layer?.shadowOffset = CGSize(width: 0, height: -1.5)

        gradientLayer.cornerRadius = skin.cardRadius
        gradientLayer.cornerCurve = .continuous
        gradientLayer.masksToBounds = true
        gradientLayer.colors = [
            skin.tileTopColor.cgColor,
            skin.tileBottomColor.cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.0, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.0)
        gradientLayer.borderWidth = skin.tileBorderWidth
        layer?.addSublayer(gradientLayer)

        sheenLayer.cornerRadius = skin.cardRadius
        sheenLayer.cornerCurve = .continuous
        sheenLayer.masksToBounds = true
        sheenLayer.colors = [
            skin.tileSheenTopColor.cgColor,
            NSColor.clear.cgColor
        ]
        sheenLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 0.58)
        layer?.addSublayer(sheenLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(isPinned: Bool) {
        let skin = GreyboardTheme.active
        gradientLayer.borderWidth = isPinned ? max(skin.tileBorderWidth, 1.0) : skin.tileBorderWidth
        gradientLayer.borderColor = (
            isPinned
            ? skin.tilePinnedBorderColor
            : skin.tileBorderColor
        ).cgColor
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        sheenLayer.frame = bounds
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
    GreyboardTheme.applyGlassPill(button, active: false)
}

    private func greyboardIsMediaTile(_ entry: DisplayEntry) -> Bool {
        if entry.history.sourceKind == "SCREENSHOT" {
            return entry.preview != "Screenshot unavailable"
        }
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
        window.level = .statusBar
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.worksWhenModal = true

        // Appear reliably over native full-screen apps on the active Space.
        window.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle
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
        surfaceHost.layer?.borderWidth = 1.0
        surfaceHost.layer?.borderColor = NSColor.white.withAlphaComponent(0.32).cgColor

        surfaceHost.layer?.cornerCurve = .continuous
        surfaceHost.layer?.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.24).cgColor

        // 08: Slow breathing mercury edge (borderColor + subtle cornerRadius)
        let borderBreath = CABasicAnimation(keyPath: "borderColor")
        borderBreath.fromValue = NSColor.white.withAlphaComponent(0.26).cgColor
        borderBreath.toValue = NSColor(calibratedRed: 0.69, green: 0.88, blue: 1.0, alpha: 0.68).cgColor
        borderBreath.duration = 6.0
        borderBreath.autoreverses = true
        borderBreath.repeatCount = .infinity
        borderBreath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        surfaceHost.layer?.add(borderBreath, forKey: "greyboardMercuryBorder")

        let radiusBreath = CABasicAnimation(keyPath: "cornerRadius")
        radiusBreath.fromValue = 16.0
        radiusBreath.toValue = 20.0
        radiusBreath.duration = 6.0
        radiusBreath.autoreverses = true
        radiusBreath.repeatCount = .infinity
        radiusBreath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        surfaceHost.layer?.add(radiusBreath, forKey: "greyboardMercuryRadius")

        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        // 04: Clear glass lower blur radius (30 -> 14)
        greyboardApplyWindowFrostBlur(window, radius: 14)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self, weak window] _ in
            guard let window else { return }
            self?.greyboardApplyWindowFrostBlur(window, radius: 14)
        }

        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .clear
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.24)
            surfaceHost.addSubview(nativeGlass)
        }
        #endif

        // 03 + 07: Lightweight bevel + magnetic hover glint overlay (non-blocking)
        let glassRim = GreyboardLiquidGlassRimView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassRim.autoresizingMask = [.width, .height]
        surfaceHost.addSubview(glassRim, positioned: .above, relativeTo: nil)

        // Pulled-down top latch so the full arch stays completely unclipped
        let topLatch = greyboardMakeGlassLatch(frame: NSRect(x: round((width - 132) / 2), y: height - 35, width: 132, height: 36))
        topLatch.layer?.sublayerTransform = CATransform3DIdentity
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
                title: "",
                action: #selector(greyboardToggleSettingsPopup(_:))
            )
        stayBtn.identifier = NSUserInterfaceItemIdentifier("GreyboardStayBtn")
        stayBtn.frame =
            NSRect(
                x: width - 38,
                y: height - 33,
                width: 26,
                height: 26
            )
        stayBtn.isBordered = false
        (stayBtn.cell as? NSButtonCell)?.highlightsBy = []
        stayBtn.wantsLayer = true
        stayBtn.layer?.backgroundColor = NSColor.clear.cgColor
        stayBtn.layer?.borderWidth = 0
        stayBtn.isEnabled = true
        stayBtn.toolTip = "Settings (center dot glows when Stay is active)"
        surfaceHost.addSubview(stayBtn)
        greyboardStayButtonRef = stayBtn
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

        scroll.scrollerStyle = .overlay
        scroll.verticalScroller = GreyboardThinScroller()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.horizontalScrollElasticity = .allowed
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        tableView =
            GreyboardTableView(
                frame: scroll.bounds
            )

        tableView.headerView = nil
        tableView.rowHeight = 64
        tableView.style = .plain
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle

        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true

        // Top-bar Screen Lens & Precise Capture button (⌃⇧S)
        let captureLensBtn = makeButton(title: "", action: #selector(greyboardStartScreenLensCapture))
        captureLensBtn.frame = NSRect(x: width - 114, y: height - 94, width: 28, height: 23)
        greyboardStyleGlassButton(captureLensBtn)
        if let lensIcon = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Screen Lens & Capture (⌃⇧J)") {
            captureLensBtn.image = lensIcon
            captureLensBtn.imagePosition = .imageOnly
            captureLensBtn.contentTintColor = .white
        }
        captureLensBtn.toolTip = "Screen Lens, OCR, QR & Capture (⌃⇧J)"
        surfaceHost.addSubview(captureLensBtn)

        // Top-bar Paste All button beside Capture/Clear All (visible only when 2+ items are selected)
        let pasteAllTopBtn = makeButton(title: "Paste All", action: #selector(greyboardPasteSelectedItems))
        pasteAllTopBtn.frame = NSRect(x: width - 202, y: height - 94, width: 84, height: 23)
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
                  (event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control)),
                  !event.modifierFlags.contains(.shift),
                  !event.modifierFlags.contains(.option),
                  event.charactersIgnoringModifiers?.lowercased() == "v",
                  self.tableView.selectedRowIndexes.count >= 2 else {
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
            scroll.contentView.bounds.width

        tableView.addTableColumn(column)

        scroll.documentView =
            tableView
        tableView.sizeLastColumnToFit()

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

        window.escapeHandler = { [weak self] in
            return self?.typecaseManager.handleEscape() ?? false
        }
        window.allowSearchFocusHandler = { [weak self] pt in
            self?.typecaseManager.prepareFocusForClick(atWindowPoint: pt)
        }
        typecaseManager.getPreferredTargetBundleID = { [weak self] in
            return self?.greyboardPasteTargetBundleID
        }
        typecaseManager.suppressWatcherChangeCount = { [weak self] cc in
            self?.lastChangeCount = cc
        }
        typecaseManager.keepBoardFloating = { [weak self] in
            self?.window?.orderFrontRegardless()
        }
        typecaseManager.getWindow = { [weak self] in
            return self?.window
        }
        typecaseManager.getSearchQuery = { [weak self] in
            return self?.searchField?.stringValue ?? ""
        }
        typecaseManager.clearSearchQuery = { [weak self] in
            self?.searchField?.stringValue = ""
            self?.applyFilter()
        }
        // Put Pinned first (compact white pin icon), then Recents ▾ dropdown right beside it
        let leftX = min(recent.frame.origin.x, pinned.frame.origin.x)
        pinned.title = ""
        pinned.isBordered = false
        pinned.wantsLayer = true
        pinned.layer?.backgroundColor = NSColor.clear.cgColor
        pinned.layer?.borderWidth = 0
        pinned.frame.origin.x = leftX
        pinned.frame.size.width = 24
        if let pinImg = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Pinned") {
            pinned.image = pinImg
            pinned.imagePosition = .imageOnly
            pinned.contentTintColor = .white
        }
        recent.frame.origin.x = leftX + pinned.frame.width + 6
        recent.target = self
        recent.action = #selector(greyboardToggleBundleDropdown(_:))
        greyboardBundleTriggerBtn = recent
        greyboardRefreshBundleBar()

        typecaseManager.attach(
            to: surfaceHost,
            topLatch: topLatch,
            stayBtn: stayBtn,
            searchField: searchField,
            recentBtn: recent,
            pinnedBtn: pinned,
            clearBtn: clear,
            pasteAllBtn: pasteAllTopBtn,
            clipboardScrollView: scroll,
            captureLensBtn: captureLensBtn
        )

        let shortVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let buildVer = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        let currentPlaqueStamp = "\(shortVer) (\(buildVer))"
        let plaqueStampKey = "greyboardLastPlaqueVersion"
        let shouldShowPlaque = UserDefaults.standard.string(forKey: plaqueStampKey) != currentPlaqueStamp

        if shouldShowPlaque {
            UserDefaults.standard.set(currentPlaqueStamp, forKey: plaqueStampKey)
            // Show the crystal title card centered for 6 seconds on first launch or update, then settle into the menu bar.
            if let screen = NSScreen.main ?? NSScreen.screens.first {
                let vis = screen.visibleFrame
                let cx = vis.midX - window.frame.width * 0.5
                let cy = vis.midY - window.frame.height * 0.5
                window.setFrameOrigin(NSPoint(x: cx, y: cy))
            }
            window.orderFrontRegardless()
            if !typecaseManager.isPlaqueOpen {
                typecaseManager.toggleCrystalPlaque()
            }
            launchSettleWorkItem?.cancel()
            let settleItem = DispatchWorkItem { [weak self] in
                guard let self = self, let win = self.window else { return }
                if self.typecaseManager.isPlaqueOpen {
                    self.typecaseManager.toggleCrystalPlaque()
                }
                win.orderOut(nil)
                self.launchSettleWorkItem = nil
            }
            launchSettleWorkItem = settleItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: settleItem)
        } else {
            window.orderOut(nil)
        }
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

                let bundleMatch = greyboardMatchesActiveBundle(entry.history)
                return tabMatch && searchMatch && bundleMatch
            }

        tableView?.reloadData()
        typecaseManager.handleSearchQueryChanged(query, clipboardResultCount: filteredEntries.count)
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

        let ignoredTypes: Set<NSPasteboard.PasteboardType> = [
            NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
            NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType"),
            NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
        ]
        if let types = pasteboard.types,
           types.contains(where: { ignoredTypes.contains($0) }) {
            return
        }

        guard
            let pasteboardItems =
                pasteboard.pasteboardItems,
            !pasteboardItems.isEmpty
        else {
            return
        }

        // Read pasteboard representations on the main thread before dispatching
        // hashing and disk writes to a background utility queue.
        var capturedPayloads: [[(typeRaw: String, data: Data)]] = []
        for pasteboardItem in pasteboardItems {
            var itemReps: [(typeRaw: String, data: Data)] = []
            for type in pasteboardItem.types {
                guard let data = pasteboardItem.data(forType: type) else {
                    continue
                }
                itemReps.append((typeRaw: type.rawValue, data: data))
            }
            capturedPayloads.append(itemReps)
        }

        let firstItemText: String? = {
            guard
                let firstItem = pasteboardItems.first,
                let textType = firstItem.types.first(where: {
                    let lower = $0.rawValue.lowercased()
                    return lower.contains("utf8") ||
                           lower.contains("utf16") ||
                           lower == "public.plain-text"
                })
            else {
                return nil
            }
            return firstItem.string(forType: textType)
        }()

        let id =
            UUID().uuidString

        let folder =
            clipboardFolder
                .appendingPathComponent(id)

        DispatchQueue.global(qos: .utility).async { [weak self] in
            do {

                try FileManager.default.createDirectory(
                    at: folder,
                    withIntermediateDirectories: true
                )

                var storedItems:
                    [ClipboardItemRecord] = []

                let classifications:
                    [String] = []

                var totalRepresentations = 0

                for (
                    itemIndex,
                    itemReps
                ) in capturedPayloads.enumerated() {

                    var storedRepresentations:
                        [ClipboardRepresentation] = []

                    for rep in itemReps {

                        let hash =
                            SHA256.hash(data: rep.data)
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

                        try rep.data.write(
                            to: file,
                            options: [.atomic]
                        )

                        storedRepresentations.append(
                            ClipboardRepresentation(
                                type: rep.typeRaw,
                                fileName: fileName,
                                byteCount: rep.data.count,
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
                    let text = firstItemText,
                    self?.greyboardWebURL(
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

                let capturedAt = record.capturedAt
                let itemCount = record.itemCount
                let repCount = totalRepresentations
                let finalStoredItems = storedItems

                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }

                    let historyEntry =
                        ClipboardHistoryEntry(
                            id: id,
                            capturedAt: capturedAt,
                            itemCount: itemCount,
                            representationCount: repCount,
                            primaryTypes:
                                finalStoredItems
                                    .prefix(8)
                                    .map {
                                        self.classifyClipboardItem(
                                            $0.representations,
                                            folder: folder
                                        )
                                    },
                            pinned: false,
                            sourceKind: "CLIPBOARD",
                            sourcePath: nil
                        )

                    let display =
                        self.makeDisplayEntry(
                            historyEntry
                        )

                    self.entries.insert(
                        display,
                        at: 0
                    )

                    self.applyFilter()

                    self.saveHistory()

                    print("")
                    print(
                        "[Greyboard] NEW CLIPBOARD ITEM"
                    )
                    print(
                        "  \(id)"
                    )
                    print(
                        "  \(repCount) representations"
                    )
                    print(
                        "  \(classifications.joined(separator: ", "))"
                    )
                    print("")
                }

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

        enum ScanCache {
            nonisolated(unsafe) static var processedFiles: Set<String> = []
            nonisolated(unsafe) static var lastFolderModDate: Date?
        }

        let fm = FileManager.default

        if let dirValues = try? screenshotFolder.resourceValues(forKeys: [.contentModificationDateKey]),
           let dirMod = dirValues.contentModificationDate {
            if ScanCache.lastFolderModDate == dirMod {
                return
            }
            ScanCache.lastFolderModDate = dirMod
        }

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

            let modificationDate =
                values.contentModificationDate ?? creationDate

            let fileToken =
                "\(url.lastPathComponent)|\(modificationDate.timeIntervalSince1970)"

            if ScanCache.processedFiles.contains(fileToken) {
                continue
            }

            guard let data = try? Data(contentsOf: url) else {
                continue
            }

            ScanCache.processedFiles.insert(fileToken)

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
    var greyboardEventTap: CFMachPort?
    var greyboardEventTapSource: CFRunLoopSource?
    var clipboardDismissMouseMonitor: Any?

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
            withTimeInterval: 60,
            repeats: true
        ) { [weak self] _ in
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
        let isWakeOrActive = reason.contains("Wake") || reason.contains("sessionDidBecomeActive")
        if isWakeOrActive {
            lastChangeCount = NSPasteboard.general.changeCount
            if let oldTap = greyboardEventTap {
                CGEvent.tapEnable(tap: oldTap, enable: false)
                CFMachPortInvalidate(oldTap)
                greyboardEventTap = nil
                greyboardEventTapRef = nil
            }
            if AXIsProcessTrusted() {
                installGreyboardEventTapShortcut()
            }
        }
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

                guard let self else {
                    return event
                }

                let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                // Command-Z or Control-Z
                if event.keyCode == 6,
                   !mods.contains(.shift),
                   !mods.contains(.option),
                   (mods.contains(.command) || mods.contains(.control)) {

                    print("[Greyboard] UNDO shortcut (Cmd/Ctrl-Z) detected.")
                    self.undoLastBinItem()
                    return nil
                }

                guard mods.contains(.command) else {
                    return event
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

        greyboardCloseBundleDropdown()
        if greyboardDidPurgeCellsOnHide {
            greyboardDidPurgeCellsOnHide = false
            tableView?.reloadData()
        }
        if let clip = tableView?.enclosingScrollView?.contentView {
            let curY = clip.bounds.origin.y
            if clip.bounds.origin.x != 0 {
                clip.scroll(to: NSPoint(x: 0, y: curY))
                tableView?.enclosingScrollView?.reflectScrolledClipView(clip)
            }
            let targetW = max(200, clip.bounds.width)
            if let col = tableView?.tableColumns.first {
                col.minWidth = 100
                col.maxWidth = 2000
                col.width = targetW
            }
            tableView?.frame.size.width = targetW
            tableView?.sizeLastColumnToFit()
        }
        if greyboardActiveBundleID != nil {
            greyboardActiveBundleID = nil
            applyFilter()
            greyboardRefreshBundleBar()
        }

        typecaseManager.resetIfNeeded()
        greyboardApplyWindowFrostBlur(window, radius: 30)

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
        //
        window.alphaValue = 1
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
        greyboardCloseBundleDropdown()
        tableView.deselectAll(nil)
        window?.orderOut(nil)
        Self.greyboardThumbnailCache.removeAllObjects()
        for i in entries.indices where entries[i].image != nil {
            entries[i].image = nil
        }
        for i in filteredEntries.indices where filteredEntries[i].image != nil {
            filteredEntries[i].image = nil
        }
        greyboardPurgeVisibleCellImages()
        greyboardDidPurgeCellsOnHide = true
        typecaseManager.resetIfNeeded()
        Darwin.malloc_zone_pressure_relief(nil, 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.window?.isVisible != true {
                Darwin.malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    private func greyboardPurgeVisibleCellImages() {
        guard let tableView else { return }
        func strip(_ view: NSView) {
            if let iv = view as? NSImageView, !(view.superview is GreyboardGradientTileView) {
                iv.image = nil
            }
            if let contents = view.layer?.contents {
                let obj = contents as AnyObject
                if obj is NSImage || CFGetTypeID(obj) == CGImage.typeID {
                    view.layer?.contents = nil
                }
            }
            for sub in view.subviews {
                strip(sub)
            }
        }
        tableView.enumerateAvailableRowViews { rowView, _ in
            strip(rowView)
        }
    }

    // --------------------------------------------------------
    // CLEAR ALL
    // --------------------------------------------------------

    @objc
    func clearAll() {
        let protectedIDs = greyboardProtectedEntryIDs()
        let kept = entries.filter {
            $0.history.pinned || protectedIDs.contains($0.history.id)
        }
        let removed = entries.filter {
            !($0.history.pinned || protectedIDs.contains($0.history.id))
        }

        guard !removed.isEmpty else {
            print("[Greyboard] CLEAR ALL — no unpinned/unbundled items to clear (\(kept.count) protected).")
            return
        }

        let count = removed.count

        // Mark cleared screenshots only for non-protected entries.
        let removedIDs = Set(removed.map { $0.history.id })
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
                if removedIDs.contains("SCREENSHOT-\(key)") {
                    clearedScreenshotKeys.insert(key)
                }
            }
            saveClearedScreenshotKeys()
        }

        // Move only non-protected history into Bin.
        binEntries(
            removed.map {
                $0.history
            }
        )

        entries = kept
        let keptPinnedIDs = kept.compactMap { $0.history.pinned ? $0.history.id : nil }
        savePinnedIDs(keptPinnedIDs)
        applyFilter()
        greyboardRefreshBundleBar()

        tableView.deselectAll(nil)
        filteredEntries = filteredEntries.filter { greyboardMatchesActiveBundle($0.history) }
        tableView.reloadData()

        saveHistory()
        greyboardPruneOrphanedFolders()

        print(
            "[Greyboard] CLEAR ALL — \(count) item(s) moved to Bin; \(kept.count) pinned/bundled item(s) kept."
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

        if greyboardIsMediaTile(entry),
           let offset = greyboardImageRunOffset(at: row),
           offset % 2 == 1 {
            greyboardAttachBundleDots(to: cell, entryID: entry.history.id)
            return cell
        }

        let greyboardCardTarget: CGSize = {
            let paired = (row + 1 < filteredEntries.count && greyboardIsMediaTile(filteredEntries[row + 1]))
            return paired ? CGSize(width: 380, height: 220) : CGSize(width: 580, height: 260)
        }()

        if greyboardIsMediaTile(entry), let image = greyboardLazyThumbnail(for: entry, targetSize: greyboardCardTarget) {

            func makeSquareImageCard(itemImage: NSImage, targetRow: Int, orderText: String) -> NSView {
                let item = self.filteredEntries[targetRow]
                let card = GreyboardImageCardView(frame: .zero)
                card.translatesAutoresizingMaskIntoConstraints = false
                card.wantsLayer = true
                card.layer?.cornerRadius = 11
                card.layer?.cornerCurve = .continuous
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
                thumb.layer?.cornerRadius = 11
                thumb.layer?.cornerCurve = .continuous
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

            if hasPartner, let partnerImage = greyboardLazyThumbnail(for: filteredEntries[row + 1], targetSize: CGSize(width: 380, height: 220)) {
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

            greyboardAttachBundleDots(to: cell, entryID: entry.history.id)
            return cell

        } else {
            if let finderThumb = greyboardLazyThumbnail(for: entry, targetSize: CGSize(width: 96, height: 96)) {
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

        let textAvailW = max(140, tableView.bounds.width - 86)
        preview.frame =
            NSRect(
                x: 62,
                y: 29,
                width: textAvailW,
                height: 27
            )

        preview.maximumNumberOfLines = 2
        preview.lineBreakMode =
            .byTruncatingTail

        preview.font =
            NSFont.systemFont(
                ofSize: 12
            )

        var isWebLinkRow = false

        if
            let url =
                greyboardWebURL(
                    from: entry.preview
                ) {

            isWebLinkRow = true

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

            let linkFont = NSFont.systemFont(ofSize: 12)
            let linkTextW = ceil((entry.preview as NSString).size(withAttributes: [.font: linkFont]).width) + 8
            let linkHitW = min(textAvailW, max(24, linkTextW))

            linkButton.frame =
                NSRect(
                    x: 62,
                    y: 33,
                    width: linkHitW,
                    height: 19
                )

            linkButton.isBordered =
                false

            linkButton.bezelStyle =
                .inline

            linkButton.alignment =
                .left

            linkButton.font =
                linkFont

            linkButton.lineBreakMode =
                .byTruncatingTail

            linkButton.cell?.usesSingleLineMode =
                true

            linkButton.contentTintColor =
                .linkColor

            linkButton.tag =
                row

            linkButton.toolTip =
                url.absoluteString

            cell.addSubview(
                linkButton
            )

            let badgeInfo = greyboardCurrentLinkBrowserBadge(for: url)
            let badgeView = NSImageView(frame: NSRect(x: 61, y: 11, width: 13, height: 13))
            badgeView.identifier = NSUserInterfaceItemIdentifier("GreyboardLinkBrowserBadge")
            badgeView.image = badgeInfo.image
            badgeView.imageScaling = .scaleProportionallyDown
            badgeView.toolTip = "Opens in \(badgeInfo.name)"
            cell.addSubview(badgeView)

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
                    x: isWebLinkRow ? 78 : 62,
                    y: 10,
                    width: isWebLinkRow ? max(40, textAvailW - 16) : textAvailW,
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

        greyboardAttachBundleDots(to: cell, entryID: entry.history.id)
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

        greyboardOpenURL(url)
    }

    private static let greyboardPreferredBrowserKey = "greyboardPreferredLinkBrowserBundleID"

    private func greyboardPreferredBrowserBundleID() -> String? {
        guard let id = UserDefaults.standard.string(forKey: Self.greyboardPreferredBrowserKey),
              !id.isEmpty else {
            return nil
        }
        return id
    }

    private func greyboardAvailableBrowsers(for url: URL) -> [(name: String, bundleID: String, appURL: URL)] {
        let selfID = Bundle.main.bundleIdentifier
        let rawURLs = NSWorkspace.shared.urlsForApplications(toOpen: url)
        var byBundleID: [String: (name: String, bundleID: String, appURL: URL, rank: Int)] = [:]

        for appURL in rawURLs {
            guard let bundle = Bundle(url: appURL),
                  let bundleID = bundle.bundleIdentifier,
                  bundleID != selfID else {
                continue
            }
            let path = appURL.path
            let rank: Int
            if path.hasPrefix("/Applications/") || path.hasPrefix("/System/Applications/") {
                rank = 0
            } else if path.hasPrefix(NSHomeDirectory() + "/Applications/") {
                rank = 1
            } else {
                rank = 2
            }
            if let existing = byBundleID[bundleID], existing.rank <= rank {
                continue
            }
            let displayName =
                (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? appURL.deletingPathExtension().lastPathComponent
            byBundleID[bundleID] = (displayName, bundleID, appURL, rank)
        }

        let preferredID = greyboardPreferredBrowserBundleID()
        let defaultID = NSWorkspace.shared.urlForApplication(toOpen: url).flatMap { Bundle(url: $0)?.bundleIdentifier }

        return byBundleID.values
            .map { (name: $0.name, bundleID: $0.bundleID, appURL: $0.appURL) }
            .sorted { a, b in
                let aPref = (a.bundleID == preferredID)
                let bPref = (b.bundleID == preferredID)
                if aPref != bPref { return aPref }
                let aDef = (a.bundleID == defaultID)
                let bDef = (b.bundleID == defaultID)
                if aDef != bDef { return aDef }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
    }

    private func greyboardOpenURL(_ url: URL, usingAppURL forcedAppURL: URL? = nil, bundleIDOverride: String? = nil) {
        let resolvedAppURL: URL? = {
            if let forcedAppURL {
                return forcedAppURL
            }
            if let targetID = bundleIDOverride ?? greyboardPreferredBrowserBundleID(),
               let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetID) {
                return appURL
            }
            return nil
        }()

        if let appURL = resolvedAppURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config) { _, error in
                if let error = error {
                    print("[Greyboard] Open With failed (\(appURL.lastPathComponent)): \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            print("[Greyboard] Opened link in \(appURL.lastPathComponent): \(url.absoluteString)")
        } else {
            NSWorkspace.shared.open(url)
            print("[Greyboard] Opened link in system default: \(url.absoluteString)")
        }
    }

    @objc
    func greyboardOpenLinkWithApp(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: String],
              let urlString = info["url"],
              let url = URL(string: urlString),
              let appPath = info["appPath"],
              let bundleID = info["bundleID"],
              !bundleID.isEmpty else {
            return
        }
        UserDefaults.standard.set(bundleID, forKey: Self.greyboardPreferredBrowserKey)
        Self.greyboardBrowserBadgeCache.removeAll()
        tableView.reloadData()
        hideClipboardPopover()
        greyboardOpenURL(url, usingAppURL: URL(fileURLWithPath: appPath), bundleIDOverride: bundleID)
    }

    @objc
    func greyboardResetLinkBrowser(_ sender: NSMenuItem) {
        UserDefaults.standard.removeObject(forKey: Self.greyboardPreferredBrowserKey)
        Self.greyboardBrowserBadgeCache.removeAll()
        tableView.reloadData()
        print("[Greyboard] Reset link browser preference to system default.")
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
        if menu === tableView.menu {
            menu.items.filter { $0.tag == 9902 }.forEach { menu.removeItem($0) }
        }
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

        if let pinItem = menu.items.first(where: { $0.title == "Pin" || $0.title == "Unpin" }) {
            pinItem.title = entry.history.pinned ? "Unpin" : "Pin"
        } else if !menu.items.isEmpty {
            menu.items[0].title = entry.history.pinned ? "Unpin" : "Pin"
        }
        if menu === tableView.menu, let linkURL = greyboardWebURL(from: entry.preview) {
            autoreleasepool {
                let browsers = greyboardAvailableBrowsers(for: linkURL)
                if !browsers.isEmpty {
                    let openWithItem = NSMenuItem(title: "Open With", action: nil, keyEquivalent: "")
                    openWithItem.tag = 9902
                    let sub = NSMenu(title: "Open With")
                    let preferredID = greyboardPreferredBrowserBundleID()
                    let defaultID = NSWorkspace.shared.urlForApplication(toOpen: linkURL).flatMap { Bundle(url: $0)?.bundleIdentifier }

                    for b in browsers {
                        var title = b.name
                        if b.bundleID == defaultID && preferredID != nil && preferredID != defaultID {
                            title += " (Default)"
                        }
                        let mi = NSMenuItem(
                            title: title,
                            action: #selector(greyboardOpenLinkWithApp(_:)),
                            keyEquivalent: ""
                        )
                        mi.target = self
                        mi.representedObject = [
                            "url": linkURL.absoluteString,
                            "bundleID": b.bundleID,
                            "appPath": b.appURL.path
                        ]
                        let isActive = (preferredID != nil) ? (b.bundleID == preferredID) : (b.bundleID == defaultID)
                        mi.state = isActive ? .on : .off
                        if let icon = NSWorkspace.shared.icon(forFile: b.appURL.path).copy() as? NSImage {
                            icon.size = NSSize(width: 16, height: 16)
                            mi.image = icon
                        }
                        sub.addItem(mi)
                    }

                    if preferredID != nil {
                        sub.addItem(NSMenuItem.separator())
                        let resetItem = NSMenuItem(
                            title: "Reset to System Default",
                            action: #selector(greyboardResetLinkBrowser(_:)),
                            keyEquivalent: ""
                        )
                        resetItem.target = self
                        sub.addItem(resetItem)
                    }

                    openWithItem.submenu = sub
                    let pinIdx = menu.items.firstIndex(where: { $0.title == "Pin" || $0.title == "Unpin" })
                    let insertAt = min(menu.items.count, (pinIdx ?? -1) + 1)
                    menu.insertItem(openWithItem, at: insertAt)
                }
            }
        }
        menu.items.filter { $0.tag == 9901 }.forEach { menu.removeItem($0) }
        if greyboardIsMediaTile(entry) {
            let sep = NSMenuItem.separator()
            sep.tag = 9901
            menu.addItem(sep)

            let annotateItem = NSMenuItem(
                title: "Annotate Image…",
                action: #selector(greyboardContextAnnotateImage(_:)),
                keyEquivalent: ""
            )
            annotateItem.target = self
            annotateItem.representedObject = entry.history.id
            annotateItem.tag = 9901
            menu.addItem(annotateItem)

            let lensItem = NSMenuItem(
                title: "Search with Google Lens",
                action: #selector(greyboardContextSearchGoogleLens(_:)),
                keyEquivalent: ""
            )
            lensItem.target = self
            lensItem.representedObject = entry.history.id
            lensItem.tag = 9901
            menu.addItem(lensItem)
        }
        greyboardAppendBundleMenuItems(to: menu, forEntry: entry.history)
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

        var didClearScreenshot = false
        for item in removed where item.history.sourceKind == "SCREENSHOT" {
            if let sourcePath = item.history.sourcePath {
                let url = URL(fileURLWithPath: sourcePath)
                if let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]),
                   values.isRegularFile == true,
                   let creationDate = values.creationDate,
                   let data = try? Data(contentsOf: url) {
                    let modDate = values.contentModificationDate ?? creationDate
                    let key = screenshotKey(url: url, data: data, creationDate: creationDate, modificationDate: modDate)
                    clearedScreenshotKeys.insert(key)
                    didClearScreenshot = true
                    continue
                }
            }
            if item.history.id.hasPrefix("SCREENSHOT-") {
                let key = String(item.history.id.dropFirst("SCREENSHOT-".count))
                if !key.isEmpty {
                    clearedScreenshotKeys.insert(key)
                    didClearScreenshot = true
                }
            }
        }
        if didClearScreenshot {
            saveClearedScreenshotKeys()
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
            let now = Date()
            if let idx = entries.firstIndex(where: { $0.history.id == entry.id }) {
                entries[idx].history.lastUsedAt = now
                if let fIdx = filteredEntries.firstIndex(where: { $0.history.id == entry.id }) {
                    filteredEntries[fIdx].history.lastUsedAt = now
                }
                saveHistory()
            }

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

// MARK: - Chrome-Style Bundles (Clear-All Immune + Touch ID Lock)

struct GreyboardBundleGroup: Codable, Equatable {
    let id: String
    var name: String
    var colorHex: String
    var entryIDs: [String]
    var isLocked: Bool

    init(id: String, name: String, colorHex: String, entryIDs: [String], isLocked: Bool = false) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.entryIDs = entryIDs
        self.isLocked = isLocked
    }

    enum CodingKeys: String, CodingKey {
        case id, name, colorHex, entryIDs, isLocked
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        colorHex = try c.decode(String.self, forKey: .colorHex)
        entryIDs = try c.decode([String].self, forKey: .entryIDs)
        isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
    }
}

private var greyboardBundleGroups: [GreyboardBundleGroup] = []
private var greyboardBundlesLoaded: Bool = false
private var greyboardActiveBundleID: String? = nil
private var greyboardUnlockedBundleIDs: Set<String> = []
private weak var greyboardBundleTriggerBtn: NSButton? = nil
private weak var greyboardBundleDropdownView: NSView? = nil
private var greyboardBundleClickMonitor: Any? = nil

private let greyboardBundlePalette: [(String, String)] = [
    ("Sky", "#4A90E2"),
    ("Mint", "#34C759"),
    ("Amber", "#FF9F0A"),
    ("Coral", "#FF453A"),
    ("Iris", "#9B6BFF"),
    ("Teal", "#30B0C7")
]

private func greyboardColorFromHex(_ hex: String) -> NSColor {
    let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    var val: UInt64 = 0
    Scanner(string: cleaned).scanHexInt64(&val)
    let r = CGFloat((val >> 16) & 0xFF) / 255.0
    let g = CGFloat((val >> 8) & 0xFF) / 255.0
    let b = CGFloat(val & 0xFF) / 255.0
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
}

extension GreyboardAppDelegate {
    private var greyboardBundlesFileURL: URL {
        clipboardFolder.appendingPathComponent("bundles.json", isDirectory: false)
    }

    func greyboardCloseBundleDropdown() {
        if let mon = greyboardBundleClickMonitor {
            NSEvent.removeMonitor(mon)
            greyboardBundleClickMonitor = nil
        }
        greyboardBundleDropdownView?.removeFromSuperview()
        greyboardBundleDropdownView = nil
    }

    private var greyboardBundlesBackupURL: URL {
        greyboardFolder.appendingPathComponent("bundles-backup.json", isDirectory: false)
    }

    func greyboardLoadBundles(force: Bool = false) {
        if greyboardBundlesLoaded && !force { return }
        greyboardBundlesLoaded = true
        let fm = FileManager.default
        let primaryExists = fm.fileExists(atPath: greyboardBundlesFileURL.path)
        if primaryExists,
           let data = try? Data(contentsOf: greyboardBundlesFileURL),
           let decoded = try? JSONDecoder().decode([GreyboardBundleGroup].self, from: data) {
            greyboardBundleGroups = decoded
            if !fm.fileExists(atPath: greyboardBundlesBackupURL.path) {
                try? data.write(to: greyboardBundlesBackupURL, options: .atomic)
            }
            return
        }
        if primaryExists {
            greyboardRollingBackup(of: greyboardBundlesFileURL, label: "bundles-corrupt")
            print("[Greyboard] WARNING: bundles.json could not be decoded; backed up and checking mirror.")
        }
        if let backupData = try? Data(contentsOf: greyboardBundlesBackupURL),
           let backupDecoded = try? JSONDecoder().decode([GreyboardBundleGroup].self, from: backupData) {
            greyboardBundleGroups = backupDecoded
            if !primaryExists {
                try? backupData.write(to: greyboardBundlesFileURL, options: .atomic)
            }
            print("[Greyboard] Restored \(backupDecoded.count) bundle group(s) from bundles-backup.json.")
            return
        }
        if !primaryExists && greyboardBundleGroups.isEmpty {
            greyboardBundleGroups = [
                GreyboardBundleGroup(id: "links", name: "Links", colorHex: "#4A90E2", entryIDs: [], isLocked: false),
                GreyboardBundleGroup(id: "work", name: "Work", colorHex: "#34C759", entryIDs: [], isLocked: false)
            ]
            greyboardSaveBundles()
        }
    }

    func greyboardPruneOrphanedFolders(keepRecentBinCount: Int = 25) {
        var keepIDs = Set(entries.map { $0.history.id })
        keepIDs.formUnion(greyboardProtectedEntryIDs())
        keepIDs.formUnion(loadPinnedIDs())
        for item in clipboardBin.prefix(keepRecentBinCount) {
            keepIDs.insert(item.id)
        }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: clipboardFolder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        var removedCount = 0
        for url in items {
            if url.lastPathComponent == "bundles.json" {
                continue
            }
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                continue
            }
            if !keepIDs.contains(url.lastPathComponent) {
                try? fm.removeItem(at: url)
                removedCount += 1
            }
        }
        if removedCount > 0 {
            print("[Greyboard] Pruned \(removedCount) orphaned clipboard folder(s) from disk.")
        }
    }

    func greyboardSaveBundles() {
        guard let data = try? JSONEncoder().encode(greyboardBundleGroups) else { return }
        greyboardRollingBackup(of: greyboardBundlesFileURL, label: "bundles")
        try? data.write(to: greyboardBundlesFileURL, options: .atomic)
        try? data.write(to: greyboardBundlesBackupURL, options: .atomic)
    }

    func greyboardAttachBundleDots(to cell: NSView, entryID: String) {
        greyboardLoadBundles()
        let groups = greyboardBundleGroups.filter { $0.entryIDs.contains(entryID) }
        guard !groups.isEmpty else { return }
        let dotSize: CGFloat = 8
        let gap: CGFloat = 4
        for (idx, grp) in groups.prefix(4).enumerated() {
            let dot = NSView()
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.wantsLayer = true
            dot.layer?.cornerRadius = dotSize / 2.0
            dot.layer?.backgroundColor = greyboardColorFromHex(grp.colorHex).cgColor
            dot.layer?.borderWidth = 0.75
            dot.layer?.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
            cell.addSubview(dot)
            let rightOffset = -(16 + CGFloat(idx) * (dotSize + gap))
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: dotSize),
                dot.heightAnchor.constraint(equalToConstant: dotSize),
                dot.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: rightOffset),
                dot.topAnchor.constraint(equalTo: cell.topAnchor, constant: 10)
            ])
        }
    }

    func greyboardProtectedEntryIDs() -> Set<String> {
        greyboardLoadBundles()
        var ids = Set<String>()
        for grp in greyboardBundleGroups {
            ids.formUnion(grp.entryIDs)
        }
        return ids
    }

    func greyboardRefreshBundleBar() {
        guard let trigger = greyboardBundleTriggerBtn else { return }
        greyboardLoadBundles()
        trigger.subviews.forEach { $0.removeFromSuperview() }

        let activeGrp = greyboardBundleGroups.first(where: { $0.id == greyboardActiveBundleID })
        let title = activeGrp?.name ?? "Recents"
        let accent = activeGrp.map { greyboardColorFromHex($0.colorHex) }
        let isLocked = activeGrp?.isLocked ?? false

        let font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let textW = (title as NSString).size(withAttributes: [.font: font]).width
        let leftPad: CGFloat = accent != nil ? 18 : 10
        let lockW: CGFloat = isLocked ? 14 : 0
        let chevronW: CGFloat = 14
        let btnW = min(156, max(88, ceil(leftPad + textW + 10 + lockW + chevronW + 10)))

        trigger.frame.size.width = btnW
        trigger.isBordered = false
        trigger.wantsLayer = true
        trigger.layer?.cornerRadius = trigger.frame.height / 2.0
        trigger.layer?.borderWidth = 1.0
        let tint = accent ?? NSColor.white
        trigger.layer?.backgroundColor = (accent != nil ? tint.withAlphaComponent(0.24) : NSColor.white.withAlphaComponent(0.10)).cgColor
        trigger.layer?.borderColor = (accent != nil ? tint.withAlphaComponent(0.80) : NSColor.white.withAlphaComponent(0.22)).cgColor
        trigger.title = ""
        GreyboardTheme.applyGlassPillSheen(to: trigger)

        if let acc = accent {
            let dot = NSView(frame: NSRect(x: 7, y: round((trigger.frame.height - 7) / 2.0), width: 7, height: 7))
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3.5
            dot.layer?.backgroundColor = acc.cgColor
            trigger.addSubview(dot)
        }

        let maxLblW = max(36, btnW - leftPad - lockW - chevronW - 8)
        let lblW = min(ceil(textW) + 8, maxLblW)
        let lbl = NSTextField(labelWithString: title)
        lbl.font = font
        lbl.lineBreakMode = .byTruncatingTail
        lbl.textColor = NSColor.white.withAlphaComponent(0.95)
        lbl.frame = NSRect(x: leftPad, y: round((trigger.frame.height - 15) / 2.0), width: lblW, height: 15)
        trigger.addSubview(lbl)

        var cursorX = leftPad + ceil(textW) + 5
        if isLocked, let lockImg = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Locked") {
            let iv = NSImageView(frame: NSRect(x: cursorX, y: round((trigger.frame.height - 11) / 2.0), width: 10, height: 11))
            iv.image = lockImg
            iv.contentTintColor = NSColor.white.withAlphaComponent(0.85)
            trigger.addSubview(iv)
            cursorX += 13
        }

        if let chevImg = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Bundles") {
            let chev = NSImageView(frame: NSRect(x: cursorX + 1, y: round((trigger.frame.height - 11) / 2.0), width: 10, height: 11))
            chev.image = chevImg
            chev.contentTintColor = NSColor.white.withAlphaComponent(0.85)
            trigger.addSubview(chev)
        }
    }

    @objc func greyboardToggleBundleDropdown(_ sender: NSButton) {
        if greyboardBundleDropdownView != nil {
            greyboardCloseBundleDropdown()
            return
        }
        guard let host = sender.superview else { return }
        greyboardLoadBundles()

        let existingIDs = Set(entries.map { $0.history.id })
        let padX: CGFloat = 10
        let cardW = host.bounds.width - (padX * 2)
        let maxW = cardW - 16
        let pillH: CGFloat = 21
        var rows: [[NSView]] = [[]]

        func makeCapsule(title: String, accent: NSColor?, active: Bool, locked: Bool, tag: Int, action: Selector, symbolName: String? = nil) -> NSButton {
            let font = NSFont.systemFont(ofSize: 11, weight: active ? .semibold : .medium)
            let textW = title.isEmpty ? 0 : (title as NSString).size(withAttributes: [.font: font]).width
            let dotPad: CGFloat = accent != nil ? 12 : 0
            let lockPad: CGFloat = locked ? 12 : 0
            let symPad: CGFloat = symbolName != nil ? 12 : 0
            let w: CGFloat = title.isEmpty ? 24 : ceil(textW + dotPad + lockPad + symPad + 16)

            let btn = NSButton(frame: NSRect(x: 0, y: 0, width: w, height: pillH))
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = pillH / 2.0
            btn.layer?.borderWidth = 1.0
            let tint = accent ?? NSColor.white
            btn.layer?.backgroundColor = (active ? tint.withAlphaComponent(0.28) : NSColor.white.withAlphaComponent(0.08)).cgColor
            btn.layer?.borderColor = (active ? tint.withAlphaComponent(0.85) : NSColor.white.withAlphaComponent(0.18)).cgColor
            btn.title = ""
            btn.tag = tag
            btn.target = self
            btn.action = action

            var cx: CGFloat = 7
            if let acc = accent {
                let dot = NSView(frame: NSRect(x: cx, y: 7, width: 7, height: 7))
                dot.wantsLayer = true
                dot.layer?.cornerRadius = 3.5
                dot.layer?.backgroundColor = acc.cgColor
                btn.addSubview(dot)
                cx += 10
            }
            if let sym = symbolName, let img = NSImage(systemSymbolName: sym, accessibilityDescription: nil) {
                let iv = NSImageView(frame: NSRect(x: title.isEmpty ? 6.5 : cx, y: 5, width: 11, height: 11))
                iv.image = img
                iv.contentTintColor = NSColor.white.withAlphaComponent(0.92)
                btn.addSubview(iv)
                cx += 13
            }
            if !title.isEmpty {
                let lbl = NSTextField(labelWithString: title)
                lbl.font = font
                lbl.textColor = NSColor.white.withAlphaComponent(active ? 0.98 : 0.86)
                lbl.frame = NSRect(x: cx, y: 3, width: ceil(textW) + 4, height: 15)
                btn.addSubview(lbl)
                cx += ceil(textW) + 4
            }
            if locked, let lockImg = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Locked") {
                let iv = NSImageView(frame: NSRect(x: cx, y: 5, width: 9, height: 10))
                iv.image = lockImg
                iv.contentTintColor = NSColor.white.withAlphaComponent(0.82)
                btn.addSubview(iv)
            }
            return btn
        }

        var pills: [NSButton] = []
        pills.append(makeCapsule(title: "Recents", accent: nil, active: greyboardActiveBundleID == nil, locked: false, tag: -1, action: #selector(greyboardSelectBundleChip(_:))))

        for (i, grp) in greyboardBundleGroups.enumerated() {
            let count = grp.entryIDs.filter { existingIDs.contains($0) }.count
            let label = count > 0 ? "\(grp.name) (\(count))" : grp.name
            let pill = makeCapsule(
                title: label,
                accent: greyboardColorFromHex(grp.colorHex),
                active: greyboardActiveBundleID == grp.id,
                locked: grp.isLocked,
                tag: i,
                action: #selector(greyboardSelectBundleChip(_:))
            )
            let ctxMenu = NSMenu()
            let clearItem = NSMenuItem(
                title: "Clear Contents",
                action: #selector(greyboardClearBundleContents(_:)),
                keyEquivalent: ""
            )
            clearItem.target = self
            clearItem.representedObject = grp.id
            ctxMenu.addItem(clearItem)

            let deleteItem = NSMenuItem(
                title: "Delete Bundle",
                action: #selector(greyboardDeleteBundle(_:)),
                keyEquivalent: ""
            )
            deleteItem.target = self
            deleteItem.representedObject = grp.id
            ctxMenu.addItem(deleteItem)

            pill.menu = ctxMenu
            pills.append(pill)
        }

        // + (New Bundle) and Lock icon right beside it
        pills.append(makeCapsule(title: "", accent: nil, active: false, locked: false, tag: -2, action: #selector(greyboardPromptNewBundle), symbolName: "plus"))
        pills.append(makeCapsule(title: "", accent: nil, active: false, locked: false, tag: -3, action: #selector(greyboardPromptNewLockedBundle), symbolName: "lock.fill"))

        // Flow layout aligned to the board width
        var curRowW: CGFloat = 0
        for p in pills {
            let pw = p.frame.width
            if curRowW > 0 && curRowW + 6 + pw > maxW {
                rows.append([p])
                curRowW = pw
            } else {
                rows[rows.count - 1].append(p)
                curRowW = curRowW == 0 ? pw : curRowW + 6 + pw
            }
        }

        let totalH = CGFloat(rows.count) * (pillH + 6) + 12
        let cardY = max(8, sender.frame.minY - 4 - totalH)
        let card = NSView(frame: NSRect(x: padX, y: cardY, width: cardW, height: totalH))
        card.wantsLayer = true
        card.layer?.cornerRadius = 12
        card.layer?.cornerCurve = .continuous
        card.layer?.masksToBounds = true
        card.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        card.layer?.borderWidth = 0.5
        card.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor

        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: card.bounds)
            glass.style = .regular
            glass.cornerRadius = 12
            glass.tintColor = NSColor.black.withAlphaComponent(0.14)
            glass.autoresizingMask = [.width, .height]
            card.addSubview(glass)
        } else {
            let fx = NSVisualEffectView(frame: card.bounds)
            fx.material = .hudWindow
            fx.blendingMode = .withinWindow
            fx.state = .active
            fx.autoresizingMask = [.width, .height]
            card.addSubview(fx)
        }
        #else
        do {
            let fx = NSVisualEffectView(frame: card.bounds)
            fx.material = .hudWindow
            fx.blendingMode = .withinWindow
            fx.state = .active
            fx.autoresizingMask = [.width, .height]
            card.addSubview(fx)
        }
        #endif

        var y = totalH - 9 - pillH
        for row in rows {
            var x: CGFloat = 8
            for p in row {
                p.frame.origin = NSPoint(x: x, y: y)
                card.addSubview(p)
                x += p.frame.width + 6
            }
            y -= (pillH + 6)
        }

        host.addSubview(card)
        greyboardBundleDropdownView = card
        greyboardBundleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak card, weak sender] ev in
            guard let self, let card else { return ev }
            let locInHost = host.convert(ev.locationInWindow, from: nil)
            let insideCard = card.frame.contains(locInHost)
            let insideTrigger = sender?.frame.contains(locInHost) ?? false
            if !insideCard && !insideTrigger {
                self.greyboardCloseBundleDropdown()
            }
            return ev
        }
    }

    private func greyboardAuthenticateBundle(name: String, actionDesc: String = "Unlock", completion: @escaping (Bool) -> Void) {
        let ctx = LAContext()
        var err: NSError?
        let reason = "\(actionDesc) \(name) bundle in Greyboard"
        if ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) {
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
                DispatchQueue.main.async {
                    completion(ok)
                }
            }
        } else {
            completion(false)
        }
    }

    @objc func greyboardSelectBundleChip(_ sender: NSButton) {
        greyboardCloseBundleDropdown()

        if sender.tag == -1 {
            greyboardActiveBundleID = nil
            applyFilter()
            greyboardRefreshBundleBar()
            return
        }

        guard sender.tag >= 0 && sender.tag < greyboardBundleGroups.count else { return }
        let grp = greyboardBundleGroups[sender.tag]

        if greyboardActiveBundleID == grp.id {
            greyboardActiveBundleID = nil
            applyFilter()
            greyboardRefreshBundleBar()
            return
        }

        if grp.isLocked && !greyboardUnlockedBundleIDs.contains(grp.id) {
            greyboardAuthenticateBundle(name: grp.name, actionDesc: "Unlock") { [weak self] ok in
                guard let self, ok else { return }
                greyboardUnlockedBundleIDs.insert(grp.id)
                self.showingPinned = false
                greyboardActiveBundleID = grp.id
                self.applyFilter()
                self.greyboardRefreshBundleBar()
            }
            return
        }

        showingPinned = false
        greyboardActiveBundleID = grp.id
        applyFilter()
        greyboardRefreshBundleBar()
    }

    @objc func greyboardPromptNewBundle() {
        greyboardCloseBundleDropdown()
        greyboardPresentBundleCreator(defaultLocked: false)
    }

    @objc func greyboardPromptNewLockedBundle() {
        greyboardCloseBundleDropdown()
        greyboardPresentBundleCreator(defaultLocked: true)
    }

    private func greyboardPresentBundleCreator(defaultLocked: Bool) {
        greyboardLoadBundles()
        let alert = NSAlert()
        alert.messageText = defaultLocked ? "New Locked Bundle" : "New Bundle"
        alert.informativeText = "Name your bundle and pick a color."
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")

        let acc = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 82))
        let input = NSTextField(frame: NSRect(x: 0, y: 56, width: 250, height: 24))
        input.placeholderString = defaultLocked ? "e.g. Vault, Passwords" : "e.g. Research Links, Commands"
        acc.addSubview(input)

        let colorPop = NSPopUpButton(frame: NSRect(x: 0, y: 26, width: 250, height: 24), pullsDown: false)
        for (cname, chex) in greyboardBundlePalette {
            let item = NSMenuItem(title: cname, action: nil, keyEquivalent: "")
            let swatch = NSImage(size: NSSize(width: 10, height: 10))
            swatch.lockFocus()
            greyboardColorFromHex(chex).setFill()
            NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 8, height: 8)).fill()
            swatch.unlockFocus()
            item.image = swatch
            colorPop.menu?.addItem(item)
        }
        colorPop.selectItem(at: greyboardBundleGroups.count % greyboardBundlePalette.count)
        acc.addSubview(colorPop)

        let lockCheck = NSButton(checkboxWithTitle: "Lock with Touch ID / Password", target: nil, action: nil)
        lockCheck.frame = NSRect(x: 0, y: 2, width: 250, height: 20)
        lockCheck.state = defaultLocked ? .on : .off
        acc.addSubview(lockCheck)

        alert.accessoryView = acc
        alert.window.initialFirstResponder = input

        if alert.runModal() == .alertFirstButtonReturn {
            let trimmed = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let colorIdx = max(0, min(greyboardBundlePalette.count - 1, colorPop.indexOfSelectedItem))
            let locked = (lockCheck.state == .on)
            let grp = GreyboardBundleGroup(
                id: UUID().uuidString,
                name: trimmed,
                colorHex: greyboardBundlePalette[colorIdx].1,
                entryIDs: [],
                isLocked: locked
            )
            greyboardBundleGroups.append(grp)
            if locked {
                greyboardUnlockedBundleIDs.insert(grp.id)
            }
            greyboardActiveBundleID = grp.id
            greyboardSaveBundles()
            applyFilter()
            greyboardRefreshBundleBar()
        }
    }

    func greyboardAssignEntry(_ entryID: String, toBundleID bundleID: String, toggle: Bool = true) {
        greyboardLoadBundles()
        guard let idx = greyboardBundleGroups.firstIndex(where: { $0.id == bundleID }) else { return }
        if let existing = greyboardBundleGroups[idx].entryIDs.firstIndex(of: entryID) {
            if toggle {
                greyboardBundleGroups[idx].entryIDs.remove(at: existing)
            }
        } else {
            greyboardBundleGroups[idx].entryIDs.append(entryID)
        }
        greyboardSaveBundles()
        applyFilter()
        greyboardRefreshBundleBar()
    }

    func greyboardMatchesActiveBundle(_ entry: ClipboardHistoryEntry) -> Bool {
        greyboardLoadBundles()
        if let activeID = greyboardActiveBundleID {
            guard let grp = greyboardBundleGroups.first(where: { $0.id == activeID }) else { return false }
            if grp.isLocked && !greyboardUnlockedBundleIDs.contains(grp.id) {
                return false
            }
            return grp.entryIDs.contains(entry.id)
        }
        // In "Recents" view, keep locked-bundle entries hidden until that locked bundle is opened
        for grp in greyboardBundleGroups where grp.isLocked && !greyboardUnlockedBundleIDs.contains(grp.id) {
            if grp.entryIDs.contains(entry.id) {
                return false
            }
        }
        return true
    }

    func greyboardAppendBundleMenuItems(to menu: NSMenu, forEntry entry: ClipboardHistoryEntry) {
        greyboardLoadBundles()
        let sep = NSMenuItem.separator()
        sep.tag = 9901
        menu.addItem(sep)

        let header = NSMenuItem(title: "Bundles", action: nil, keyEquivalent: "")
        header.isEnabled = false
        header.tag = 9901
        menu.addItem(header)

        for grp in greyboardBundleGroups {
            let isMember = grp.entryIDs.contains(entry.id)
            let lockSuffix = grp.isLocked ? " 🔒" : ""
            let title = isMember ? "✓ \(grp.name)\(lockSuffix)" : "Add to \(grp.name)\(lockSuffix)"
            let item = NSMenuItem(title: title, action: #selector(greyboardMenuToggleBundle(_:)), keyEquivalent: "")
            item.target = self
            item.tag = 9901
            item.representedObject = ["entryID": entry.id, "bundleID": grp.id]
            let swatch = NSImage(size: NSSize(width: 10, height: 10))
            swatch.lockFocus()
            greyboardColorFromHex(grp.colorHex).setFill()
            NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 8, height: 8)).fill()
            swatch.unlockFocus()
            item.image = swatch
            menu.addItem(item)
        }

        let newItem = NSMenuItem(title: "+ New Bundle…", action: #selector(greyboardPromptNewBundle), keyEquivalent: "")
        newItem.target = self
        newItem.tag = 9901
        menu.addItem(newItem)

        let newLockedItem = NSMenuItem(title: "🔒 New Locked Bundle…", action: #selector(greyboardPromptNewLockedBundle), keyEquivalent: "")
        newLockedItem.target = self
        newLockedItem.tag = 9901
        menu.addItem(newLockedItem)
    }

    @objc private func greyboardMenuToggleBundle(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: String],
              let entryID = info["entryID"],
              let bundleID = info["bundleID"] else { return }
        greyboardAssignEntry(entryID, toBundleID: bundleID, toggle: true)
    }

    @objc private func greyboardClearBundleContents(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        greyboardLoadBundles()
        guard let idx = greyboardBundleGroups.firstIndex(where: { $0.id == bundleID }) else { return }
        let grp = greyboardBundleGroups[idx]
        let performClear = { [weak self] in
            guard let self else { return }
            self.greyboardLoadBundles()
            guard let curIdx = greyboardBundleGroups.firstIndex(where: { $0.id == bundleID }) else { return }
            greyboardBundleGroups[curIdx].entryIDs.removeAll()
            self.greyboardSaveBundles()
            self.greyboardCloseBundleDropdown()
            self.applyFilter()
            self.greyboardRefreshBundleBar()
        }
        if grp.isLocked {
            greyboardAuthenticateBundle(name: grp.name, actionDesc: "Clear contents of") { ok in
                if ok { performClear() }
            }
        } else {
            performClear()
        }
    }

    @objc private func greyboardDeleteBundle(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        greyboardLoadBundles()
        guard let grp = greyboardBundleGroups.first(where: { $0.id == bundleID }) else { return }
        let performDelete = { [weak self] in
            guard let self else { return }
            self.greyboardLoadBundles()
            greyboardBundleGroups.removeAll { $0.id == bundleID }
            greyboardUnlockedBundleIDs.remove(bundleID)
            if greyboardActiveBundleID == bundleID {
                greyboardActiveBundleID = nil
            }
            self.greyboardSaveBundles()
            self.greyboardCloseBundleDropdown()
            self.applyFilter()
            self.greyboardRefreshBundleBar()
        }
        if grp.isLocked {
            greyboardAuthenticateBundle(name: grp.name, actionDesc: "Delete") { ok in
                if ok { performDelete() }
            }
        } else {
            performDelete()
        }
    }
}

final class GreyboardThinScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }
    override class func scrollerWidth(for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style) -> CGFloat {
        return 4.0
    }
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    override func drawKnob() {
        let insetRect = rect(for: .knob).insetBy(dx: 0.75, dy: 2)
        guard insetRect.width > 0, insetRect.height > 0 else { return }
        let path = NSBezierPath(roundedRect: insetRect, xRadius: insetRect.width / 2.0, yRadius: insetRect.width / 2.0)
        NSColor.white.withAlphaComponent(0.32).setFill()
        path.fill()
    }
}

// MARK: - Launch

@main
enum GreyboardMainEntry {
    static func main() {
        let app =
            NSApplication.shared
        
        let delegate =
            GreyboardAppDelegate()
        
        app.delegate =
            delegate
        
        app.setActivationPolicy(.regular)
        
        app.run()
    }
}


// ============================================================
// GREYBOARD LIQUID GLASS SCREENSCAN (NSPanel + VisionKit + QR)
// ============================================================


private var greyboardCaptureShortcutMonitor: Any?
private var greyboardHelperProcess: Process?

extension GreyboardAppDelegate {

    func greyboardInstallCaptureShortcutIfNeeded() {
        guard greyboardCaptureShortcutMonitor == nil else { return }
        greyboardCaptureShortcutMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let mods = event.modifierFlags.intersection([.control, .shift, .command, .option])
            if mods == [.control, .shift], event.charactersIgnoringModifiers?.lowercased() == "j" {
                DispatchQueue.main.async {
                    self?.greyboardStartScreenLensCapture()
                }
            }
        }
    }

    private func greyboardLaunchScreenScanHelper(arguments: [String]) {
        if let running = greyboardHelperProcess, running.isRunning {
            return
        }
        guard let helperURL = Bundle.main.executableURL?
            .deletingLastPathComponent()
            .appendingPathComponent("GreyboardScreenScanHelper"),
            FileManager.default.isExecutableFile(atPath: helperURL.path) else {
            NSSound.beep()
            return
        }
        let proc = Process()
        proc.executableURL = helperURL
        proc.arguments = arguments
        proc.terminationHandler = { _ in
            DispatchQueue.main.async {
                greyboardHelperProcess = nil
            }
        }
        do {
            try proc.run()
            greyboardHelperProcess = proc
        } catch {
            NSSound.beep()
        }
    }

    @objc func greyboardStartScreenLensCapture() {
        greyboardCloseSettingsPopup()
        greyboardInstallCaptureShortcutIfNeeded()
        window?.orderOut(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self = self else { return }
            let args = self.greyboardScanAnimationEnabled() ? ["--scan"] : ["--scan", "--no-scan-animation"]
            self.greyboardLaunchScreenScanHelper(arguments: args)
        }
    }

    private func greyboardLoadFullCGImage(forEntryID id: String) -> CGImage? {
        guard let entry = entries.first(where: { $0.history.id == id }) else { return nil }
        if entry.history.sourceKind == "SCREENSHOT", let path = entry.history.sourcePath {
            let url = URL(fileURLWithPath: path)
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
                return CGImageSourceCreateImageAtIndex(src, 0, nil)
            }
        }
        let folder = clipboardFolder.appendingPathComponent(id)
        let recordURL = folder.appendingPathComponent("record.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: recordURL),
           let record = try? decoder.decode(ClipboardRecord.self, from: data) {
            for item in record.items {
                for rep in item.representations {
                    let t = rep.type.lowercased()
                    let ext = (rep.fileName as NSString).pathExtension.lowercased()
                    let isImg = t == "public.png" || t == "public.tiff" || t == "public.jpeg"
                        || t == "public.heic" || t == "public.heif" || t == "public.webp"
                        || t == "org.webmproject.webp" || t == "com.compuserve.gif"
                        || t == "public.bmp" || t == "public.jpeg-2000"
                        || ["png", "jpg", "jpeg", "tiff", "tif", "heic", "heif", "webp", "gif", "bmp"].contains(ext)
                    if isImg {
                        let fileURL = folder.appendingPathComponent(rep.fileName)
                        if let src = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                            return cg
                        }
                    }
                }
            }
        }
        return nil
    }

    @objc func greyboardContextAnnotateImage(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let cg = greyboardLoadFullCGImage(forEntryID: id) else {
            NSSound.beep()
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("greyboard-annotate-\(UUID().uuidString).png")
        try? png.write(to: tmp)
        window?.orderOut(nil)
        greyboardLaunchScreenScanHelper(arguments: ["--annotate", tmp.path])
    }

    @objc func greyboardContextSearchGoogleLens(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let cg = greyboardLoadFullCGImage(forEntryID: id) else {
            NSSound.beep()
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        if let png = rep.representation(using: .png, properties: [:]) {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setData(png, forType: .png)
        }
        if let url = URL(string: "https://lens.google.com/") {
            NSWorkspace.shared.open(url)
        }
    }
}



// =========================================================================
// Settings Gear Popup, macOS 27 Liquid Glass Toggle & Link Browser Silhouette
// =========================================================================

final class GreyboardLiquidGlassToggle: NSControl {
    var isOn: Bool {
        didSet {
            if oldValue != isOn {
                updateAppearance(animated: false)
            }
        }
    }
    var activeTint: NSColor
    var onToggle: ((Bool) -> Void)?

    private let trackLayer = CALayer()
    private let trackTopSheen = CAGradientLayer()
    private let trackBorderLayer = CALayer()
    private let knobLayer = CALayer()
    private let knobGlassFill = CAGradientLayer()
    private let knobTopSpecular = CAGradientLayer()
    private let knobBottomCaustic = CAGradientLayer()

    private var isPressed = false
    private var isDragging = false
    private var dragStartPoint: NSPoint = .zero
    private var dragStartKnobX: CGFloat = 0
    private var previewOn: Bool = false

    // Exact macOS 27 proportions (scaled from Apple's 54x24 track / 32x20 pill knob)
    private let trackInset: CGFloat = 2.0
    private var restKnobSize: CGSize {
        let h = max(12, bounds.height - trackInset * 2.0)
        return CGSize(width: round(h * 1.66), height: h)
    }
    private var lensKnobSize: CGSize {
        let rest = restKnobSize
        return CGSize(width: rest.width + 5.0, height: rest.height + 6.0)
    }

    init(
        frame: NSRect = NSRect(x: 0, y: 0, width: 48, height: 21),
        isOn: Bool = true,
        activeTint: NSColor = NSColor(srgbRed: 0.188, green: 0.820, blue: 0.345, alpha: 0.96)
    ) {
        self.isOn = isOn
        self.previewOn = isOn
        self.activeTint = activeTint
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        setupLayers()
        updateAppearance(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setOn(_ value: Bool, animated: Bool) {
        guard isOn != value else { return }
        isOn = value
        previewOn = value
        updateAppearance(animated: animated)
    }

    private func setupLayers() {
        guard let root = layer else { return }

        trackLayer.frame = bounds
        trackLayer.cornerRadius = bounds.height * 0.5
        trackLayer.cornerCurve = .continuous
        trackLayer.masksToBounds = true
        root.addSublayer(trackLayer)

        trackTopSheen.frame = CGRect(x: 1, y: bounds.height * 0.5, width: bounds.width - 2, height: bounds.height * 0.5)
        trackTopSheen.colors = [
            NSColor.white.withAlphaComponent(0.14).cgColor,
            NSColor.clear.cgColor
        ]
        trackTopSheen.startPoint = CGPoint(x: 0.5, y: 1.0)
        trackTopSheen.endPoint = CGPoint(x: 0.5, y: 0.0)
        trackLayer.addSublayer(trackTopSheen)

        trackBorderLayer.frame = bounds
        trackBorderLayer.cornerRadius = bounds.height * 0.5
        trackBorderLayer.cornerCurve = .continuous
        trackBorderLayer.borderWidth = 0.6
        trackBorderLayer.backgroundColor = NSColor.clear.cgColor
        root.addSublayer(trackBorderLayer)

        knobLayer.cornerCurve = .continuous
        knobLayer.masksToBounds = false
        knobLayer.shadowColor = NSColor.black.cgColor
        root.addSublayer(knobLayer)

        knobGlassFill.cornerCurve = .continuous
        knobGlassFill.masksToBounds = true
        knobGlassFill.startPoint = CGPoint(x: 0.5, y: 1.0)
        knobGlassFill.endPoint = CGPoint(x: 0.5, y: 0.0)
        knobLayer.addSublayer(knobGlassFill)

        knobTopSpecular.startPoint = CGPoint(x: 0.5, y: 1.0)
        knobTopSpecular.endPoint = CGPoint(x: 0.5, y: 0.0)
        knobTopSpecular.colors = [
            NSColor.white.withAlphaComponent(0.76).cgColor,
            NSColor.white.withAlphaComponent(0.0).cgColor
        ]
        knobGlassFill.addSublayer(knobTopSpecular)

        knobBottomCaustic.startPoint = CGPoint(x: 0.5, y: 0.0)
        knobBottomCaustic.endPoint = CGPoint(x: 0.5, y: 1.0)
        knobBottomCaustic.colors = [
            NSColor.white.withAlphaComponent(0.32).cgColor,
            NSColor.clear.cgColor
        ]
        knobGlassFill.addSublayer(knobBottomCaustic)
    }

    private func restX(for on: Bool) -> CGFloat {
        let w = restKnobSize.width
        return on ? (bounds.width - trackInset - w) : trackInset
    }

    private func knobFrame(on: Bool, pressed: Bool, customX: CGFloat? = nil) -> CGRect {
        let size = pressed ? lensKnobSize : restKnobSize
        let y = (bounds.height - size.height) * 0.5
        if let cx = customX {
            let minX = trackInset - 2.5
            let maxX = bounds.width - trackInset - size.width + 2.5
            return CGRect(x: min(maxX, max(minX, cx)), y: y, width: size.width, height: size.height)
        }
        let x: CGFloat = on
            ? (bounds.width - trackInset - size.width + (pressed ? 2.5 : 0.0))
            : (trackInset - (pressed ? 2.5 : 0.0))
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func updateAppearance(animated: Bool, customX: CGFloat? = nil) {
        let visualOn = isDragging ? previewOn : isOn

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(animated ? 0.24 : 0.0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 1.22, 0.36, 1.0))

        if visualOn {
            trackLayer.backgroundColor = activeTint.cgColor
            trackBorderLayer.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        } else {
            trackLayer.backgroundColor = NSColor.white.withAlphaComponent(0.17).cgColor
            trackBorderLayer.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        }

        let kf = knobFrame(on: visualOn, pressed: isPressed, customX: customX)
        knobLayer.frame = kf
        knobLayer.cornerRadius = kf.height * 0.5

        knobGlassFill.frame = CGRect(origin: .zero, size: kf.size)
        knobGlassFill.cornerRadius = kf.height * 0.5

        if isPressed {
            // macOS 27 pressed Liquid Glass droplet: crystal-clear interior + dual specular rim
            knobLayer.backgroundColor = NSColor.clear.cgColor
            knobLayer.borderWidth = 1.15
            knobLayer.borderColor = NSColor.white.withAlphaComponent(0.86).cgColor
            knobLayer.shadowOffset = CGSize(width: 0, height: -2.0)
            knobLayer.shadowRadius = 6.0
            knobLayer.shadowOpacity = 0.34

            knobGlassFill.colors = [
                NSColor.white.withAlphaComponent(0.28).cgColor,
                NSColor.white.withAlphaComponent(0.08).cgColor,
                NSColor.white.withAlphaComponent(0.20).cgColor
            ]
            knobGlassFill.locations = [0.0, 0.52, 1.0]
            knobTopSpecular.isHidden = false
            knobBottomCaustic.isHidden = false
            knobTopSpecular.frame = CGRect(x: 2.5, y: kf.height * 0.52, width: kf.width - 5.0, height: kf.height * 0.42)
            knobTopSpecular.cornerRadius = knobTopSpecular.bounds.height * 0.5
            knobBottomCaustic.frame = CGRect(x: 3.0, y: 1.0, width: kf.width - 6.0, height: kf.height * 0.28)
            knobBottomCaustic.cornerRadius = knobBottomCaustic.bounds.height * 0.5
        } else {
            // Resting state: pure crisp white Apple stadium pill with soft elevation shadow
            knobLayer.backgroundColor = NSColor.white.cgColor
            knobLayer.borderWidth = 0.4
            knobLayer.borderColor = NSColor.white.withAlphaComponent(0.95).cgColor
            knobLayer.shadowOffset = CGSize(width: 0, height: -1.4)
            knobLayer.shadowRadius = 2.8
            knobLayer.shadowOpacity = 0.28

            knobGlassFill.colors = [
                NSColor.white.cgColor,
                NSColor(calibratedWhite: 0.96, alpha: 1.0).cgColor
            ]
            knobGlassFill.locations = [0.0, 1.0]
            knobTopSpecular.isHidden = true
            knobBottomCaustic.isHidden = true
        }

        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        dragStartPoint = convert(event.locationInWindow, from: nil)
        isPressed = true
        isDragging = false
        previewOn = isOn
        dragStartKnobX = knobFrame(on: isOn, pressed: true).origin.x
        updateAppearance(animated: true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isPressed else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let dx = pt.x - dragStartPoint.x
        if abs(dx) > 2.5 {
            isDragging = true
        }
        if isDragging {
            let targetX = dragStartKnobX + dx
            let knobMid = targetX + lensKnobSize.width * 0.5
            previewOn = knobMid >= bounds.midX
            updateAppearance(animated: false, customX: targetX)
        }
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let oldValue = isOn
        let wasDragging = isDragging
        isPressed = false
        isDragging = false

        if wasDragging {
            isOn = previewOn
        } else if bounds.insetBy(dx: -8, dy: -8).contains(pt) {
            isOn.toggle()
        }
        previewOn = isOn
        updateAppearance(animated: true)
        if isOn != oldValue {
            onToggle?(isOn)
        }
    }
}

// Reusable macOS 27 Liquid Glass Slider (ready for v3 controls)
final class GreyboardLiquidGlassSlider: NSControl {
    var minValue: Double
    var maxValue: Double
    var value: Double {
        didSet {
            let clamped = min(maxValue, max(minValue, value))
            if value != clamped { value = clamped; return }
            updateLayout(animated: false)
        }
    }
    var activeTint: NSColor
    var onValueChanged: ((Double) -> Void)?

    private let trackBg = CALayer()
    private let trackFill = CALayer()
    private let thumbLayer = CALayer()
    private let thumbGlass = CAGradientLayer()
    private let thumbTopSpecular = CAGradientLayer()
    private var isPressed = false

    private let trackHeight: CGFloat = 5.0
    private let restThumbSize = CGSize(width: 26, height: 15)
    private let lensThumbSize = CGSize(width: 32, height: 21)

    init(
        frame: NSRect = NSRect(x: 0, y: 0, width: 160, height: 24),
        minValue: Double = 0,
        maxValue: Double = 1,
        value: Double = 0.5,
        activeTint: NSColor = NSColor(srgbRed: 0.039, green: 0.518, blue: 1.0, alpha: 0.96)
    ) {
        self.minValue = minValue
        self.maxValue = maxValue
        self.value = min(maxValue, max(minValue, value))
        self.activeTint = activeTint
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        setupLayers()
        updateLayout(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var fraction: CGFloat {
        let span = max(0.0001, maxValue - minValue)
        return CGFloat((value - minValue) / span)
    }

    private func setupLayers() {
        guard let root = layer else { return }

        trackBg.cornerRadius = trackHeight * 0.5
        trackBg.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        trackBg.borderWidth = 0.5
        trackBg.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        root.addSublayer(trackBg)

        trackFill.cornerRadius = trackHeight * 0.5
        trackFill.backgroundColor = activeTint.cgColor
        root.addSublayer(trackFill)

        thumbLayer.cornerCurve = .continuous
        thumbLayer.shadowColor = NSColor.black.cgColor
        root.addSublayer(thumbLayer)

        thumbGlass.cornerCurve = .continuous
        thumbGlass.masksToBounds = true
        thumbGlass.startPoint = CGPoint(x: 0.5, y: 1.0)
        thumbGlass.endPoint = CGPoint(x: 0.5, y: 0.0)
        thumbLayer.addSublayer(thumbGlass)

        thumbTopSpecular.startPoint = CGPoint(x: 0.5, y: 1.0)
        thumbTopSpecular.endPoint = CGPoint(x: 0.5, y: 0.0)
        thumbTopSpecular.colors = [
            NSColor.white.withAlphaComponent(0.75).cgColor,
            NSColor.clear.cgColor
        ]
        thumbGlass.addSublayer(thumbTopSpecular)
    }

    override func layout() {
        super.layout()
        updateLayout(animated: false)
    }

    private func updateLayout(animated: Bool) {
        let halfRest = restThumbSize.width * 0.5
        let usableW = max(1, bounds.width - restThumbSize.width)
        let centerX = halfRest + usableW * fraction
        let trackY = (bounds.height - trackHeight) * 0.5

        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(animated ? 0.16 : 0.0)

        trackBg.frame = CGRect(x: 0, y: trackY, width: bounds.width, height: trackHeight)
        trackFill.frame = CGRect(x: 0, y: trackY, width: max(trackHeight, centerX), height: trackHeight)
        trackFill.backgroundColor = activeTint.cgColor

        let size = isPressed ? lensThumbSize : restThumbSize
        let tf = CGRect(
            x: centerX - size.width * 0.5,
            y: (bounds.height - size.height) * 0.5,
            width: size.width,
            height: size.height
        )
        thumbLayer.frame = tf
        thumbLayer.cornerRadius = tf.height * 0.5
        thumbGlass.frame = CGRect(origin: .zero, size: tf.size)
        thumbGlass.cornerRadius = tf.height * 0.5

        if isPressed {
            thumbLayer.backgroundColor = NSColor.clear.cgColor
            thumbLayer.borderWidth = 1.15
            thumbLayer.borderColor = NSColor.white.withAlphaComponent(0.86).cgColor
            thumbLayer.shadowOffset = CGSize(width: 0, height: -2.0)
            thumbLayer.shadowRadius = 6.0
            thumbLayer.shadowOpacity = 0.34
            thumbGlass.colors = [
                NSColor.white.withAlphaComponent(0.28).cgColor,
                NSColor.white.withAlphaComponent(0.08).cgColor,
                NSColor.white.withAlphaComponent(0.20).cgColor
            ]
            thumbTopSpecular.isHidden = false
            thumbTopSpecular.frame = CGRect(x: 2.5, y: tf.height * 0.52, width: tf.width - 5.0, height: tf.height * 0.40)
            thumbTopSpecular.cornerRadius = thumbTopSpecular.bounds.height * 0.5
        } else {
            thumbLayer.backgroundColor = NSColor.white.cgColor
            thumbLayer.borderWidth = 0.4
            thumbLayer.borderColor = NSColor.white.withAlphaComponent(0.95).cgColor
            thumbLayer.shadowOffset = CGSize(width: 0, height: -1.4)
            thumbLayer.shadowRadius = 2.8
            thumbLayer.shadowOpacity = 0.28
            thumbGlass.colors = [
                NSColor.white.cgColor,
                NSColor(calibratedWhite: 0.96, alpha: 1.0).cgColor
            ]
            thumbTopSpecular.isHidden = true
        }
        CATransaction.commit()
    }

    private func updateValue(from event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let halfRest = restThumbSize.width * 0.5
        let usableW = max(1, bounds.width - restThumbSize.width)
        let f = min(1.0, max(0.0, (pt.x - halfRest) / usableW))
        let next = minValue + Double(f) * (maxValue - minValue)
        if abs(next - value) > 0.0001 {
            value = next
            onValueChanged?(value)
        }
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        updateValue(from: event)
        updateLayout(animated: true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isPressed else { return }
        updateValue(from: event)
    }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        updateLayout(animated: true)
    }
}

final class GreyboardSettingsPopupView: NSView {
    let scanAnimToggle: GreyboardLiquidGlassToggle
    let stayToggle: GreyboardLiquidGlassToggle

    init(
        frame: NSRect,
        scanAnimOn: Bool,
        stayOn: Bool,
        onScanAnimChanged: @escaping (Bool) -> Void,
        onStayChanged: @escaping (Bool) -> Void
    ) {
        self.scanAnimToggle = GreyboardLiquidGlassToggle(isOn: scanAnimOn)
        self.stayToggle = GreyboardLiquidGlassToggle(isOn: stayOn)
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.44
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: -6)

        // Frosted glass backdrop clipped to continuous squircle corners
        let clip = NSView(frame: bounds)
        clip.autoresizingMask = [.width, .height]
        clip.wantsLayer = true
        clip.layer?.cornerRadius = 15
        clip.layer?.cornerCurve = .continuous
        clip.layer?.masksToBounds = true
        clip.layer?.borderWidth = 0.85
        clip.layer?.borderColor = NSColor.white.withAlphaComponent(0.24).cgColor
        addSubview(clip)

        let vfx = NSVisualEffectView(frame: bounds)
        vfx.autoresizingMask = [.width, .height]
        vfx.material = .hudWindow
        vfx.blendingMode = .withinWindow
        vfx.state = .active
        vfx.appearance = NSAppearance(named: .darkAqua)
        clip.addSubview(vfx)

        // True translucent neutral carbon-glass veil (lets clipboard content softly refract behind it)
        let tint = NSView(frame: bounds)
        tint.autoresizingMask = [.width, .height]
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 0.44).cgColor

        let topRimSheen = CAGradientLayer()
        topRimSheen.frame = bounds
        topRimSheen.colors = [
            NSColor.white.withAlphaComponent(0.14).cgColor,
            NSColor.white.withAlphaComponent(0.02).cgColor,
            NSColor.clear.cgColor
        ]
        topRimSheen.locations = [0.0, 0.18, 0.55]
        topRimSheen.startPoint = CGPoint(x: 0.5, y: 1.0)
        topRimSheen.endPoint = CGPoint(x: 0.5, y: 0.0)
        tint.layer?.addSublayer(topRimSheen)
        clip.addSubview(tint)

        // Interactive content layer sits unclipped so pressed Liquid Glass lenses can swell past track bounds
        let contentHost = NSView(frame: bounds)
        contentHost.autoresizingMask = [.width, .height]
        contentHost.wantsLayer = true
        contentHost.layer?.masksToBounds = false
        addSubview(contentHost)

        let header = NSTextField(labelWithString: "Settings")
        header.frame = NSRect(x: 14, y: bounds.height - 25, width: bounds.width - 28, height: 15)
        header.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        header.textColor = NSColor.white.withAlphaComponent(0.72)
        contentHost.addSubview(header)

        let topDiv = NSView(frame: NSRect(x: 14, y: bounds.height - 32, width: bounds.width - 28, height: 0.6))
        topDiv.wantsLayer = true
        topDiv.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        contentHost.addSubview(topDiv)

        // Row 1: Scan Animation
        addRow(
            in: contentHost,
            y: bounds.height - 74,
            title: "Scan Animation",
            subtitle: "Thin static rim when off",
            toggle: scanAnimToggle
        )
        scanAnimToggle.onToggle = onScanAnimChanged

        let midDiv = NSView(frame: NSRect(x: 14, y: bounds.height - 80, width: bounds.width - 28, height: 0.6))
        midDiv.wantsLayer = true
        midDiv.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.09).cgColor
        contentHost.addSubview(midDiv)

        // Row 2: Stay Open
        addRow(
            in: contentHost,
            y: 10,
            title: "Stay Open",
            subtitle: "Or press Caps Lock",
            toggle: stayToggle
        )
        stayToggle.onToggle = onStayChanged
    }

    required init?(coder: NSCoder) { fatalError() }

    private func addRow(
        in host: NSView,
        y: CGFloat,
        title: String,
        subtitle: String,
        toggle: GreyboardLiquidGlassToggle
    ) {
        let titleField = NSTextField(labelWithString: title)
        titleField.frame = NSRect(x: 14, y: y + 17, width: host.bounds.width - 80, height: 16)
        titleField.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        titleField.textColor = NSColor.white.withAlphaComponent(0.95)
        host.addSubview(titleField)

        let subField = NSTextField(labelWithString: subtitle)
        subField.frame = NSRect(x: 14, y: y + 3, width: host.bounds.width - 80, height: 13)
        subField.font = NSFont.systemFont(ofSize: 9.5, weight: .regular)
        subField.textColor = NSColor.white.withAlphaComponent(0.52)
        host.addSubview(subField)

        toggle.frame = NSRect(x: host.bounds.width - 62, y: y + 7, width: 48, height: 21)
        host.addSubview(toggle)
    }

    override func mouseDown(with event: NSEvent) {
        // Consume clicks inside popup so table rows behind it never trigger
    }
}

extension GreyboardAppDelegate {
    private static let greyboardScanAnimationKey = "greyboardScanAnimationEnabled"
    private static var greyboardBrowserBadgeCache: [String: NSImage] = [:]

    func greyboardScanAnimationEnabled() -> Bool {
        if UserDefaults.standard.object(forKey: Self.greyboardScanAnimationKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: Self.greyboardScanAnimationKey)
    }

    private func greyboardSetScanAnimationEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.greyboardScanAnimationKey)
        print("[Greyboard] Scan animation set to: \(enabled ? "ON" : "OFF (thin static rim)")")
    }

    func greyboardMakeSettingsGearImage(stayActive: Bool) -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let img = NSImage(size: size, flipped: false) { rect in
            let cx = rect.midX
            let cy = rect.midY

            // Outer gear stays consistent; only the center hub dot toggles for Stay
            let cfg = NSImage.SymbolConfiguration(pointSize: 16.0, weight: .medium)
            if let gear = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")?
                .withSymbolConfiguration(cfg) {
                let tinted = NSImage(size: gear.size, flipped: false) { gRect in
                    gear.draw(in: gRect)
                    NSColor.white.withAlphaComponent(0.78).setFill()
                    gRect.fill(using: .sourceAtop)
                    return true
                }
                let drawRect = NSRect(
                    x: cx - gear.size.width * 0.5,
                    y: cy - gear.size.height * 0.5,
                    width: gear.size.width,
                    height: gear.size.height
                )
                tinted.draw(in: drawRect)
            }

            // Center Stay indicator light inside the gear hub
            if stayActive {
                let haloR: CGFloat = 4.3
                let haloRect = NSRect(x: cx - haloR, y: cy - haloR, width: haloR * 2, height: haloR * 2)
                NSColor.white.withAlphaComponent(0.36).setFill()
                NSBezierPath(ovalIn: haloRect).fill()

                let coreR: CGFloat = 2.6
                let coreRect = NSRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)
                NSColor.white.setFill()
                NSBezierPath(ovalIn: coreRect).fill()
            } else {
                let dotR: CGFloat = 2.0
                let dotRect = NSRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)
                NSColor.white.withAlphaComponent(0.18).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    @objc func greyboardToggleSettingsPopup(_ sender: NSButton) {
        if greyboardSettingsPopupView != nil {
            greyboardCloseSettingsPopup()
            return
        }
        greyboardCloseBundleDropdown()
        guard let host = sender.superview else { return }

        let popupW: CGFloat = 248
        let popupH: CGFloat = 126
        let x = max(10, min(host.bounds.width - popupW - 10, sender.frame.maxX - popupW))
        let y = max(10, sender.frame.minY - popupH - 6)

        let popup = GreyboardSettingsPopupView(
            frame: NSRect(x: x, y: y, width: popupW, height: popupH),
            scanAnimOn: greyboardScanAnimationEnabled(),
            stayOn: greyboardIsStayActive(),
            onScanAnimChanged: { [weak self] isOn in
                self?.greyboardSetScanAnimationEnabled(isOn)
            },
            onStayChanged: { [weak self] isOn in
                guard let self = self else { return }
                Self.greyboardStayPinned = isOn
                self.greyboardSyncStayButton()
            }
        )
        popup.alphaValue = 0.0
        host.addSubview(popup)
        greyboardSettingsPopupView = popup
        greyboardSettingsStayToggleRef = popup.stayToggle

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            popup.animator().alphaValue = 1.0
        }

        greyboardSettingsClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, let pop = self.greyboardSettingsPopupView else { return event }
            if event.window === pop.window {
                let ptInPop = pop.convert(event.locationInWindow, from: nil)
                if pop.bounds.contains(ptInPop) {
                    return event
                }
                if let btn = self.greyboardStayButtonRef {
                    let ptInBtn = btn.convert(event.locationInWindow, from: nil)
                    if btn.bounds.contains(ptInBtn) {
                        return event
                    }
                }
            }
            self.greyboardCloseSettingsPopup()
            return event
        }

        greyboardSettingsKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.greyboardSettingsPopupView != nil {
                self?.greyboardCloseSettingsPopup()
                return nil
            }
            return event
        }
    }

    func greyboardCloseSettingsPopup() {
        if let mon = greyboardSettingsClickMonitor {
            NSEvent.removeMonitor(mon)
            greyboardSettingsClickMonitor = nil
        }
        if let kmon = greyboardSettingsKeyMonitor {
            NSEvent.removeMonitor(kmon)
            greyboardSettingsKeyMonitor = nil
        }
        greyboardSettingsStayToggleRef = nil
        greyboardSettingsPopupView?.removeFromSuperview()
        greyboardSettingsPopupView = nil
    }

    func greyboardCurrentLinkBrowserBadge(for url: URL) -> (image: NSImage, name: String) {
        let resolvedAppURL: URL? = {
            if let prefID = greyboardPreferredBrowserBundleID(),
               let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: prefID) {
                return appURL
            }
            return NSWorkspace.shared.urlForApplication(toOpen: url)
        }()

        let bundle = resolvedAppURL.flatMap { Bundle(url: $0) }
        let bundleID = (bundle?.bundleIdentifier ?? "default").lowercased()
        let displayName =
            (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? resolvedAppURL?.deletingPathExtension().lastPathComponent
            ?? "Browser"

        if let cached = Self.greyboardBrowserBadgeCache[bundleID] {
            return (cached, displayName)
        }

        let img = greyboardRenderBrowserSilhouette(bundleID: bundleID, name: displayName, appURL: resolvedAppURL)
        Self.greyboardBrowserBadgeCache[bundleID] = img
        return (img, displayName)
    }

    private func greyboardRenderBrowserSilhouette(bundleID: String, name: String, appURL: URL?) -> NSImage {
        let key = (bundleID + " " + name).lowercased()
        let tint = NSColor(calibratedWhite: 0.46, alpha: 0.92)
        let size = NSSize(width: 13, height: 13)

        let drawCustomVector: ((NSRect) -> Bool)? = {
            if key.contains("safari") {
                return { r in
                    let c = NSPoint(x: r.midX, y: r.midY)
                    let ring = NSBezierPath(ovalIn: r.insetBy(dx: 1.0, dy: 1.0))
                    ring.lineWidth = 1.25
                    tint.setStroke()
                    ring.stroke()

                    // Compass diamond needle
                    let needle = NSBezierPath()
                    needle.move(to: NSPoint(x: c.x + 3.2, y: c.y + 3.2))
                    needle.line(to: NSPoint(x: c.x - 1.0, y: c.y + 1.0))
                    needle.line(to: NSPoint(x: c.x - 3.2, y: c.y - 3.2))
                    needle.line(to: NSPoint(x: c.x + 1.0, y: c.y - 1.0))
                    needle.close()
                    tint.setFill()
                    needle.fill()
                    return true
                }
            }
            if key.contains("chrome") || key.contains("chromium") {
                return { r in
                    let c = NSPoint(x: r.midX, y: r.midY)
                    tint.setStroke()
                    tint.setFill()
                    let outer = NSBezierPath(ovalIn: r.insetBy(dx: 1.0, dy: 1.0))
                    outer.lineWidth = 1.2
                    outer.stroke()
                    let hub = NSBezierPath(ovalIn: NSRect(x: c.x - 2.0, y: c.y - 2.0, width: 4.0, height: 4.0))
                    hub.fill()
                    // 3 Chrome tangent spokes
                    for deg in [0.0, 120.0, 240.0] {
                        let rad = deg * .pi / 180.0
                        let p1 = NSPoint(x: c.x + cos(rad + 0.55) * 2.1, y: c.y + sin(rad + 0.55) * 2.1)
                        let p2 = NSPoint(x: c.x + cos(rad) * 5.2, y: c.y + sin(rad) * 5.2)
                        let line = NSBezierPath()
                        line.move(to: p1)
                        line.line(to: p2)
                        line.lineWidth = 1.15
                        line.stroke()
                    }
                    return true
                }
            }
            if key.contains("brave") {
                return { r in
                    // Angular Brave shield silhouette
                    let shield = NSBezierPath()
                    shield.move(to: NSPoint(x: r.midX, y: r.minY + 1.0))
                    shield.line(to: NSPoint(x: r.minX + 1.8, y: r.minY + 4.4))
                    shield.line(to: NSPoint(x: r.minX + 1.4, y: r.maxY - 2.8))
                    shield.line(to: NSPoint(x: r.minX + 3.6, y: r.maxY - 1.0))
                    shield.line(to: NSPoint(x: r.maxX - 3.6, y: r.maxY - 1.0))
                    shield.line(to: NSPoint(x: r.maxX - 1.4, y: r.maxY - 2.8))
                    shield.line(to: NSPoint(x: r.maxX - 1.8, y: r.minY + 4.4))
                    shield.close()
                    tint.setFill()
                    shield.fill()
                    // Inner brow cutout
                    NSGraphicsContext.current?.compositingOperation = .destinationOut
                    let brow = NSBezierPath()
                    brow.move(to: NSPoint(x: r.minX + 3.6, y: r.maxY - 4.2))
                    brow.line(to: NSPoint(x: r.midX, y: r.midY - 0.8))
                    brow.line(to: NSPoint(x: r.maxX - 3.6, y: r.maxY - 4.2))
                    brow.lineWidth = 1.25
                    brow.stroke()
                    return true
                }
            }
            if key.contains("arc") || key.contains("thebrowsercompany") {
                return { r in
                    tint.setStroke()
                    let arch = NSBezierPath()
                    arch.move(to: NSPoint(x: r.minX + 2.2, y: r.minY + 1.4))
                    arch.line(to: NSPoint(x: r.midX, y: r.maxY - 1.2))
                    arch.line(to: NSPoint(x: r.maxX - 2.2, y: r.minY + 1.4))
                    arch.lineWidth = 1.6
                    arch.lineCapStyle = .round
                    arch.lineJoinStyle = .round
                    arch.stroke()
                    let inner = NSBezierPath()
                    inner.move(to: NSPoint(x: r.minX + 3.8, y: r.minY + 4.3))
                    inner.curve(
                        to: NSPoint(x: r.maxX - 3.8, y: r.minY + 4.3),
                        controlPoint1: NSPoint(x: r.midX - 1.2, y: r.midY + 0.8),
                        controlPoint2: NSPoint(x: r.midX + 1.2, y: r.midY + 0.8)
                    )
                    inner.lineWidth = 1.25
                    inner.stroke()
                    return true
                }
            }
            if key.contains("firefox") || key.contains("mozilla") {
                return { r in
                    let c = NSPoint(x: r.midX, y: r.midY)
                    tint.setStroke()
                    tint.setFill()
                    let swoop = NSBezierPath()
                    swoop.appendArc(withCenter: c, radius: 4.8, startAngle: 55, endAngle: 350, clockwise: false)
                    swoop.lineWidth = 1.85
                    swoop.lineCapStyle = .round
                    swoop.stroke()
                    let orb = NSBezierPath(ovalIn: NSRect(x: c.x - 1.9, y: c.y - 1.9, width: 3.8, height: 3.8))
                    orb.fill()
                    return true
                }
            }
            if key.contains("edgemac") || key.contains("microsoft.edge") || key.contains(" edge") {
                return { r in
                    let c = NSPoint(x: r.midX, y: r.midY)
                    tint.setStroke()
                    let swirl = NSBezierPath()
                    swirl.appendArc(withCenter: c, radius: 4.7, startAngle: 15, endAngle: 295, clockwise: false)
                    swirl.lineWidth = 1.9
                    swirl.lineCapStyle = .round
                    swirl.stroke()
                    let bar = NSBezierPath()
                    bar.move(to: NSPoint(x: c.x - 0.5, y: c.y + 0.4))
                    bar.line(to: NSPoint(x: r.maxX - 1.6, y: c.y + 0.4))
                    bar.lineWidth = 1.6
                    bar.lineCapStyle = .round
                    bar.stroke()
                    return true
                }
            }
            if key.contains("opera") {
                return { r in
                    tint.setStroke()
                    let oval = NSBezierPath(ovalIn: NSRect(x: r.minX + 2.1, y: r.minY + 1.1, width: r.width - 4.2, height: r.height - 2.2))
                    oval.lineWidth = 2.0
                    oval.stroke()
                    return true
                }
            }
            if key.contains("vivaldi") {
                return { r in
                    tint.setStroke()
                    let v = NSBezierPath()
                    v.move(to: NSPoint(x: r.minX + 2.2, y: r.maxY - 2.0))
                    v.line(to: NSPoint(x: r.midX, y: r.minY + 1.6))
                    v.line(to: NSPoint(x: r.maxX - 2.2, y: r.maxY - 2.0))
                    v.lineWidth = 1.8
                    v.lineCapStyle = .round
                    v.lineJoinStyle = .round
                    v.stroke()
                    return true
                }
            }
            if key.contains("orion") || key.contains("zen") {
                return { r in
                    let c = NSPoint(x: r.midX, y: r.midY)
                    tint.setStroke()
                    tint.setFill()
                    let outer = NSBezierPath(ovalIn: r.insetBy(dx: 1.1, dy: 1.1))
                    outer.lineWidth = 1.25
                    outer.stroke()
                    let inner = NSBezierPath(ovalIn: NSRect(x: c.x - 2.3, y: c.y - 2.3, width: 4.6, height: 4.6))
                    inner.lineWidth = 1.1
                    inner.stroke()
                    return true
                }
            }
            return nil
        }()

        if let drawFn = drawCustomVector {
            let img = NSImage(size: size, flipped: false, drawingHandler: drawFn)
            img.isTemplate = false
            return img
        }

        // Monochrome dark-grey silhouette fallback for any other macOS browser
        if let appURL,
           let rawIcon = NSWorkspace.shared.icon(forFile: appURL.path).copy() as? NSImage {
            let out = NSImage(size: size, flipped: false) { r in
                rawIcon.draw(in: r)
                tint.setFill()
                r.fill(using: .sourceAtop)
                return true
            }
            out.isTemplate = false
            return out
        }

        let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .medium)
        let fallback = NSImage(systemSymbolName: "globe", accessibilityDescription: name)?
            .withSymbolConfiguration(cfg) ?? NSImage(size: size)
        let tinted = NSImage(size: size, flipped: false) { r in
            fallback.draw(in: r)
            tint.setFill()
            r.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        return tinted
    }
}
