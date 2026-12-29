import Cocoa
import CoreGraphics
import ImageIO
import ScreenCaptureKit
import Vision

@main
final class GreyboardScreenScanHelperApp: NSObject, NSApplicationDelegate {
    private var activeOverlay: GreyboardScreenScanPanel?
    private var activeAnnotator: GreyboardVectorAnnotatorWindow?

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = GreyboardScreenScanHelperApp()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--annotate"), idx + 1 < args.count {
            let url = URL(fileURLWithPath: args[idx + 1])
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                try? FileManager.default.removeItem(at: url)
                openAnnotator(with: cg)
                return
            }
            NSApp.terminate(nil)
            return
        }
        startScreenScan()
    }

    private func writeImageToClipboard(_ cgImage: CGImage) {
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = rep.representation(using: .png, properties: [:]) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(pngData, forType: .png)
    }

    private func writeTextToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func scheduleAutoPasteIntoBrowser(delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let src = CGEventSource(stateID: .hidSystemState) else { return }
            let keyV: CGKeyCode = 9
            if let down = CGEvent(keyboardEventSource: src, virtualKey: keyV, keyDown: true),
               let up = CGEvent(keyboardEventSource: src, virtualKey: keyV, keyDown: false) {
                down.flags = .maskCommand
                up.flags = .maskCommand
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NSApp.terminate(nil)
            }
        }
    }

    private func runVisionOCR(on cgImage: CGImage, completion: ((String) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            let text: String
            do {
                try handler.perform([request])
                text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            } catch {
                text = ""
            }
            DispatchQueue.main.async {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { NSSound.beep(); return }
                self?.writeTextToClipboard(trimmed)
                completion?(trimmed)
            }
        }
    }

    private func startScreenScan() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else {
            NSApp.terminate(nil)
            return
        }
        Task { @MainActor in
            guard let frozenCG = await self.captureFrozenDisplay(screen) else {
                NSSound.beep()
                NSApp.terminate(nil)
                return
            }
            let panel = GreyboardScreenScanPanel(
                screen: screen,
                frozenImage: frozenCG,
                onCopyImage: { [weak self] cropped in
                    self?.writeImageToClipboard(cropped)
                },
                onCopyText: { [weak self] text in
                    self?.writeTextToClipboard(text)
                },
                onAnnotateImage: { [weak self] cropped in
                    self?.activeOverlay?.orderOut(nil)
                    NSCursor.arrow.set()
                    DispatchQueue.main.async {
                        self?.activeOverlay = nil
                        self?.openAnnotator(with: cropped)
                    }
                },
                onGoogleLensImage: { [weak self] cropped in
                    self?.writeImageToClipboard(cropped)
                    if let url = URL(string: "https://lens.google.com/") {
                        NSWorkspace.shared.open(url)
                        self?.scheduleAutoPasteIntoBrowser(delay: 1.8)
                    } else {
                        NSApp.terminate(nil)
                    }
                },
                onGeminiImage: { [weak self] cropped in
                    self?.writeImageToClipboard(cropped)
                    if let url = URL(string: "https://gemini.google.com/app") {
                        NSWorkspace.shared.open(url)
                        self?.scheduleAutoPasteIntoBrowser(delay: 2.0)
                    } else {
                        NSApp.terminate(nil)
                    }
                },
                onExtractOCR: { [weak self] cropped, completion in
                    self?.runVisionOCR(on: cropped, completion: completion)
                },
                onOpenQRPayload: { [weak self] payload in
                    self?.writeTextToClipboard(payload)
                    if let url = URL(string: payload),
                       let scheme = url.scheme?.lowercased(),
                       (scheme == "http" || scheme == "https") {
                        NSWorkspace.shared.open(url)
                    }
                },
                onDismiss: { [weak self] in
                    NSCursor.arrow.set()
                    self?.activeOverlay?.orderOut(nil)
                    self?.activeOverlay?.contentView = nil
                    self?.activeOverlay = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        if self?.activeAnnotator == nil {
                            NSApp.terminate(nil)
                        }
                    }
                }
            )
            self.activeOverlay = panel
            panel.makeKeyAndOrderFront(nil)
        }
    }

    @MainActor
    private func captureFrozenDisplay(_ screen: NSScreen) async -> CGImage? {
        guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return nil
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == screenNumber }) else {
                return nil
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            let scale = screen.backingScaleFactor
            config.width = Int(screen.frame.width * scale)
            config.height = Int(screen.frame.height * scale)
            config.scalesToFit = false
            config.showsCursor = false
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            return nil
        }
    }

    private func openAnnotator(with cgImage: CGImage) {
        activeAnnotator?.orderOut(nil)
        activeAnnotator = nil
        let editor = GreyboardVectorAnnotatorWindow(
            baseImage: cgImage,
            onCommit: { [weak self] composited in
                self?.writeImageToClipboard(composited)
                DispatchQueue.main.async {
                    self?.activeAnnotator = nil
                    NSApp.terminate(nil)
                }
            },
            onCancel: { [weak self] in
                DispatchQueue.main.async {
                    self?.activeAnnotator = nil
                    NSApp.terminate(nil)
                }
            }
        )
        activeAnnotator = editor
        editor.level = .screenSaver
        editor.makeKeyAndOrderFront(nil)
        editor.focusCanvas()
    }
}
