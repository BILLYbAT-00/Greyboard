NAME = "resilience-2"

FORBID = ["greyboardEnforceSingleInstance"]

INFRA = r'''// MARK: - Persistent log, crash detection, single instance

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

'''

HELPER_HEADER = "private func greyboardHotkeyStatus(_ message: String) {\n"

LAUNCH_BEGIN_OLD = '        greyboardHotkeyStatus("launch: begin")\n'
LAUNCH_BEGIN_NEW = r'''        greyboardInstallCrashLogging()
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
''' + LAUNCH_BEGIN_OLD

LAUNCH_END_OLD = '        greyboardHotkeyStatus("launch: complete")\n'
LAUNCH_END_NEW = LAUNCH_END_OLD + "        startGreyboardWatchdog()\n"

METHODS_ANCHOR = "    func installKeyboardMonitor() {\n"
METHODS = r'''    var greyboardWatchdogTimer: Timer?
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

'''

EDITS = [
    ("log helper header", HELPER_HEADER,
     INFRA + HELPER_HEADER + '    greyboardLog("INFO", message)\n'),
    ("launch begin", LAUNCH_BEGIN_OLD, LAUNCH_BEGIN_NEW),
    ("launch complete", LAUNCH_END_OLD, LAUNCH_END_NEW),
    ("watchdog methods", METHODS_ANCHOR, METHODS + METHODS_ANCHOR),
]
