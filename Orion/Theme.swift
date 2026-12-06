import UIKit

/// App colors with light and dark variants.
enum Theme {
    static let accent = color(light: 0x5B4BFF, dark: 0x8C80FF)
    static let background = color(light: 0xF4F3F8, dark: 0x111016)
    static let card = color(light: 0xFFFFFF, dark: 0x1E1D26)
    static let text = color(light: 0x16151D, dark: 0xF2F1F7)
    static let secondaryText = color(light: 0x55536A, dark: 0xA9A7BC)
    static let softAccent = color(light: 0xEFEDFF, dark: 0x27234A)

    static let cardCornerRadius: CGFloat = 14

    /// Rounded card look shared by the browser bar, buttons and tiles.
    static func styleCard(_ view: UIView, cornerRadius: CGFloat = cardCornerRadius) {
        view.backgroundColor = card
        view.layer.cornerRadius = cornerRadius
        view.layer.cornerCurve = .continuous
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = 0.08
        view.layer.shadowRadius = 10
        view.layer.shadowOffset = CGSize(width: 0, height: 3)
    }

    private static func color(light: Int, dark: Int) -> UIColor {
        UIColor { traits in
            rgb(traits.userInterfaceStyle == .dark ? dark : light)
        }
    }

    private static func rgb(_ hex: Int) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
    }
}
