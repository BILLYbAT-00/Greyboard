NAME = "glass-skin-6"

OLD_GLASS_HOST = '''        let glassTint = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        glassTint.wantsLayer = true
        glassTint.layer?.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.06, blue: 0.08, alpha: 0.16).cgColor

        surfaceHost.addSubview(background)
        surfaceHost.addSubview(glassTint)

        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .regular
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.20)
            nativeGlass.contentView = glassTint
            surfaceHost.addSubview(nativeGlass)
        }'''

NEW_GLASS_HOST = '''        surfaceHost.addSubview(background)

        if #available(macOS 26.0, *) {
            let nativeGlass = NSGlassEffectView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            nativeGlass.style = .regular
            nativeGlass.cornerRadius = 16
            nativeGlass.tintColor = NSColor.black.withAlphaComponent(0.14)
            surfaceHost.addSubview(nativeGlass)
        }'''

EDITS = [
    ("remove grey tint overlay cleanly across fallback and macOS 26+ paths", OLD_GLASS_HOST, NEW_GLASS_HOST),
]
