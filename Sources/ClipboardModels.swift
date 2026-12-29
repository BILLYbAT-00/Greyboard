import Foundation
import Cocoa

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
    var lastUsedAt: Date? = nil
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

let pinnedIDsURL =
    greyboardFolder
        .appendingPathComponent("pinned-ids-v1.json")

let clipboardBinRetention: TimeInterval =
    7 * 24 * 60 * 60

let greyboardScreenshotRetention: TimeInterval =
    3 * 24 * 60 * 60

let greyboardMaxUnpinnedTiles: Int = 40

