NAME = "glass-skin-3"

OLD_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 1.0
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.24).cgColor'''

NEW_BLOCK = '''        background.appearance = NSAppearance(named: .darkAqua)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.alphaValue = 0.80
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.masksToBounds = true

        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.09, alpha: 0.08).cgColor'''

EDITS = [
    ("translucent hudWindow frost at 0.80 alpha", OLD_BLOCK, NEW_BLOCK),
]
