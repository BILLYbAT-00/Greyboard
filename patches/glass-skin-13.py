NAME = "glass-skin-13"

CGS_BRIDGE = '''@_silgen_name("CGSDefaultConnectionForThread")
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

private func greyboardMakeGlassLatch'''

OLD_HOST = '''        surfaceHost.addSubview(background)'''

NEW_HOST = '''        background.isHidden = true
        surfaceHost.layer?.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor
        surfaceHost.addSubview(background)
        window.backgroundColor = NSColor.white.withAlphaComponent(0.0001)
        greyboardApplyWindowFrostBlur(window, radius: 30)'''

EDITS = [
    ("add CGS WindowServer blur bridge", "private func greyboardMakeGlassLatch", CGS_BRIDGE),
    ("replace NSVisualEffectView tint with pure CGS frost blur", OLD_HOST, NEW_HOST),
]
