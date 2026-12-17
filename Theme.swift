import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self = Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

/// Material 3 (blue) palette, light + dark.
enum M3 {
    static let primary = Color(light: 0x0B57D0, dark: 0xA8C7FA)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x062E6F)
    static let primaryContainer = Color(light: 0xD3E3FD, dark: 0x0842A0)
    static let onPrimaryContainer = Color(light: 0x041E49, dark: 0xD3E3FD)
    static let secondaryContainer = Color(light: 0xDCE8FA, dark: 0x2B3750)
    static let onSecondaryContainer = Color(light: 0x0B1B33, dark: 0xD9E3F8)
    static let tertiaryContainer = Color(light: 0xB7EAFF, dark: 0x004E5F)
    static let onTertiaryContainer = Color(light: 0x001F29, dark: 0xB7EAFF)
    static let errorContainer = Color(light: 0xFFDAD6, dark: 0x93000A)
    static let onErrorContainer = Color(light: 0x410002, dark: 0xFFDAD6)
    static let okContainer = Color(light: 0xC4EED0, dark: 0x0B5224)
    static let onOkContainer = Color(light: 0x00210C, dark: 0xC4EED0)
    static let warnContainer = Color(light: 0xFFE08C, dark: 0x5A4300)
    static let onWarnContainer = Color(light: 0x251A00, dark: 0xFFE08C)
    static let surface = Color(light: 0xF7FAFF, dark: 0x10131A)
    static let surfaceLow = Color(light: 0xEEF3FC, dark: 0x171B23)
    static let surfaceContainer = Color(light: 0xE6EDF9, dark: 0x1C2029)
    static let surfaceHigh = Color(light: 0xDDE6F6, dark: 0x262B35)
    static let onSurface = Color(light: 0x171C24, dark: 0xE2E5EE)
    static let onSurfaceVariant = Color(light: 0x42474F, dark: 0xC3C7CF)
    static let outline = Color(light: 0x73777F, dark: 0x8D9199)
    static let outlineVariant = Color(light: 0xC3C7CF, dark: 0x43474F)
    static let inverseSurface = Color(light: 0x2C3138, dark: 0xE2E5EE)
    static let inverseOnSurface = Color(light: 0xEEF0F7, dark: 0x2C3138)

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.62)
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.7)
}

/// Expressive "cookie" shape (scalloped circle).
struct CookieShape: Shape {
    var lobes: Int = 9
    var amplitude: CGFloat = 0.06

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 / (1 + amplitude)
        let steps = 120
        for i in 0...steps {
            let t = 2 * CGFloat.pi * CGFloat(i) / CGFloat(steps)
            let r = radius * (1 + amplitude * cos(CGFloat(lobes) * t))
            let pt = CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Wavy horizontal line used for expressive progress.
struct WaveLine: Shape {
    var waves: CGFloat = 7
    var amplitude: CGFloat = 3

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        var x: CGFloat = 0
        p.move(to: CGPoint(x: 0, y: midY))
        while x <= rect.width {
            let y = midY + amplitude * sin(x / rect.width * .pi * 2 * waves)
            p.addLine(to: CGPoint(x: x, y: y))
            x += 2
        }
        return p
    }
}

enum Haptics {
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
