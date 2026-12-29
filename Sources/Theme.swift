import Cocoa
import QuartzCore

protocol GreyboardSkin {
    var name: String { get }

    var spaceXS: CGFloat { get }
    var spaceSM: CGFloat { get }
    var spaceMD: CGFloat { get }
    var spaceLG: CGFloat { get }
    var spaceXL: CGFloat { get }

    var panelRadius: CGFloat { get }
    var cardRadius: CGFloat { get }
    var controlRadius: CGFloat { get }
    var pillRadius: CGFloat { get }

    var motionDuration: TimeInterval { get }
    var motionFast: TimeInterval { get }

    var panelMaterial: NSVisualEffectView.Material { get }
    var popoverMaterial: NSVisualEffectView.Material { get }
    var surfaceBorder: NSColor { get }
    var primaryText: NSColor { get }
    var secondaryText: NSColor { get }

    var tileTopColor: NSColor { get }
    var tileBottomColor: NSColor { get }
    var tileSheenTopColor: NSColor { get }
    var tileBorderColor: NSColor { get }
    var tilePinnedBorderColor: NSColor { get }
    var tileBorderWidth: CGFloat { get }
    var tileShadowOpacity: Float { get }
    var tileShadowRadius: CGFloat { get }

    var pillBackgroundColor: NSColor { get }
    var pillBorderColor: NSColor { get }
    var pillBorderWidth: CGFloat { get }
    var pillTintColor: NSColor { get }

    var titleFont: NSFont { get }
    var bodyFont: NSFont { get }
    var captionFont: NSFont { get }
    var monoFont: NSFont { get }
}

struct LiquidObsidianSkin: GreyboardSkin {
    let name = "Liquid Obsidian"

    let spaceXS: CGFloat = 4
    let spaceSM: CGFloat = 8
    let spaceMD: CGFloat = 12
    let spaceLG: CGFloat = 16
    let spaceXL: CGFloat = 20

    let panelRadius: CGFloat = 16
    let cardRadius: CGFloat = 10
    let controlRadius: CGFloat = 7
    let pillRadius: CGFloat = 6

    let motionDuration: TimeInterval = 0.18
    let motionFast: TimeInterval = 0.12

    let panelMaterial: NSVisualEffectView.Material = .hudWindow
    let popoverMaterial: NSVisualEffectView.Material = .popover
    let surfaceBorder = NSColor.separatorColor.withAlphaComponent(0.35)
    let primaryText = NSColor.labelColor
    let secondaryText = NSColor.secondaryLabelColor

    let tileTopColor = NSColor(calibratedWhite: 0.12, alpha: 0.74)
    let tileBottomColor = NSColor(calibratedWhite: 0.04, alpha: 0.86)
    let tileSheenTopColor = NSColor(calibratedRed: 0.86, green: 0.91, blue: 1.0, alpha: 0.14)
    let tileBorderColor = NSColor.white.withAlphaComponent(0.14)
    let tilePinnedBorderColor = NSColor.white.withAlphaComponent(0.40)
    let tileBorderWidth: CGFloat = 0.75
    let tileShadowOpacity: Float = 0.22
    let tileShadowRadius: CGFloat = 4.0

    let pillBackgroundColor = NSColor(calibratedWhite: 0.12, alpha: 0.66)
    let pillBorderColor = NSColor.white.withAlphaComponent(0.24)
    let pillBorderWidth: CGFloat = 0.75
    let pillTintColor = NSColor.white.withAlphaComponent(0.95)

    let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    let bodyFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    let captionFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    let monoFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
}

struct PixelSkin: GreyboardSkin {
    let name = "Pixel"

    let spaceXS: CGFloat = 4
    let spaceSM: CGFloat = 8
    let spaceMD: CGFloat = 12
    let spaceLG: CGFloat = 16
    let spaceXL: CGFloat = 20

    let panelRadius: CGFloat = 0
    let cardRadius: CGFloat = 0
    let controlRadius: CGFloat = 0
    let pillRadius: CGFloat = 0

    let motionDuration: TimeInterval = 0.0
    let motionFast: TimeInterval = 0.0

    let panelMaterial: NSVisualEffectView.Material = .underWindowBackground
    let popoverMaterial: NSVisualEffectView.Material = .underWindowBackground
    let surfaceBorder = NSColor(calibratedWhite: 0.55, alpha: 0.9)
    let primaryText = NSColor.white
    let secondaryText = NSColor(calibratedWhite: 0.72, alpha: 1.0)

    let tileTopColor = NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.12, alpha: 0.98)
    let tileBottomColor = NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.10, alpha: 0.98)
    let tileSheenTopColor = NSColor.white.withAlphaComponent(0.0)
    let tileBorderColor = NSColor(calibratedWhite: 0.42, alpha: 0.95)
    let tilePinnedBorderColor = NSColor.white
    let tileBorderWidth: CGFloat = 1.5
    let tileShadowOpacity: Float = 0.0
    let tileShadowRadius: CGFloat = 0.0

    let pillBackgroundColor = NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.16, alpha: 1.0)
    let pillBorderColor = NSColor(calibratedWhite: 0.55, alpha: 0.95)
    let pillBorderWidth: CGFloat = 1.5
    let pillTintColor = NSColor.white

    let titleFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .bold)
    let bodyFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
    let captionFont = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
    let monoFont = NSFont.monospacedSystemFont(ofSize: 11.0, weight: .regular)
}

enum GreyboardTheme {
    static var active: GreyboardSkin = LiquidObsidianSkin()

    static func applyGlassPillSheen(to view: NSView) {
        view.wantsLayer = true
        guard let hostLayer = view.layer else { return }
        let sheenName = "gbGlassSheen"
        let skin = active
        if skin.tileSheenTopColor.alphaComponent <= 0.001 {
            hostLayer.sublayers?.filter { $0.name == sheenName }.forEach { $0.removeFromSuperlayer() }
            return
        }
        let sheen: CAGradientLayer
        if let existing = hostLayer.sublayers?.first(where: { $0.name == sheenName }) as? CAGradientLayer {
            sheen = existing
        } else {
            sheen = CAGradientLayer()
            sheen.name = sheenName
            sheen.startPoint = CGPoint(x: 0.5, y: 1.0)
            sheen.endPoint = CGPoint(x: 0.5, y: 0.30)
            sheen.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            hostLayer.insertSublayer(sheen, at: 0)
        }
        sheen.frame = view.bounds
        sheen.cornerRadius = hostLayer.cornerRadius
        sheen.cornerCurve = hostLayer.cornerCurve
        sheen.masksToBounds = true
        sheen.colors = [
            skin.tileSheenTopColor.withAlphaComponent(skin.tileSheenTopColor.alphaComponent * 1.25).cgColor,
            NSColor.clear.cgColor
        ]
    }

    static func applyGlassPill(_ button: NSButton, active: Bool = false) {
        let skin = self.active
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = skin.controlRadius
        button.layer?.cornerCurve = .continuous
        button.layer?.borderWidth = active ? max(skin.pillBorderWidth, 0.9) : skin.pillBorderWidth
        let fill = active
            ? (skin.pillBackgroundColor.blended(withFraction: 0.18, of: .white) ?? skin.pillBackgroundColor)
            : skin.pillBackgroundColor
        button.layer?.backgroundColor = fill.cgColor
        button.layer?.borderColor = (active ? skin.tilePinnedBorderColor : skin.pillBorderColor).cgColor
        button.layer?.shadowColor = NSColor.black.cgColor
        button.layer?.shadowOpacity = skin.tileShadowOpacity
        button.layer?.shadowRadius = skin.tileShadowRadius * 0.6
        button.layer?.shadowOffset = CGSize(width: 0, height: -1)
        button.contentTintColor = skin.pillTintColor
        applyGlassPillSheen(to: button)
    }

    enum Space {
        static var xs: CGFloat { GreyboardTheme.active.spaceXS }
        static var sm: CGFloat { GreyboardTheme.active.spaceSM }
        static var md: CGFloat { GreyboardTheme.active.spaceMD }
        static var lg: CGFloat { GreyboardTheme.active.spaceLG }
        static var xl: CGFloat { GreyboardTheme.active.spaceXL }
    }

    enum Radius {
        static var panel: CGFloat { GreyboardTheme.active.panelRadius }
        static var card: CGFloat { GreyboardTheme.active.cardRadius }
        static var control: CGFloat { GreyboardTheme.active.controlRadius }
        static var pill: CGFloat { GreyboardTheme.active.pillRadius }
    }

    enum Motion {
        static var duration: TimeInterval { GreyboardTheme.active.motionDuration }
        static var fast: TimeInterval { GreyboardTheme.active.motionFast }
        static let timing = CAMediaTimingFunction(name: .easeOut)
    }

    enum Surface {
        static var panelMaterial: NSVisualEffectView.Material { GreyboardTheme.active.panelMaterial }
        static var popoverMaterial: NSVisualEffectView.Material { GreyboardTheme.active.popoverMaterial }
        static var border: NSColor { GreyboardTheme.active.surfaceBorder }
        static var primaryText: NSColor { GreyboardTheme.active.primaryText }
        static var secondaryText: NSColor { GreyboardTheme.active.secondaryText }
    }

    enum Font {
        static var title: NSFont { GreyboardTheme.active.titleFont }
        static var body: NSFont { GreyboardTheme.active.bodyFont }
        static var caption: NSFont { GreyboardTheme.active.captionFont }
        static var mono: NSFont { GreyboardTheme.active.monoFont }
    }
}
