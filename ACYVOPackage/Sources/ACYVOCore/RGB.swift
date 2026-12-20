import Foundation

/// sRGB colour with components in 0...1.
public struct RGB: Hashable, Sendable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = min(1, max(0, r))
        self.g = min(1, max(0, g))
        self.b = min(1, max(0, b))
    }

    /// Accepts "#RRGGBB" or "RRGGBB".
    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        self.init(
            r: Double((v >> 16) & 0xFF) / 255,
            g: Double((v >> 8) & 0xFF) / 255,
            b: Double(v & 0xFF) / 255
        )
    }

    public var hex: String {
        func part(_ v: Double) -> String {
            let i = Int((v * 255).rounded())
            let s = String(i, radix: 16, uppercase: true)
            return s.count == 1 ? "0" + s : s
        }
        return "#" + part(r) + part(g) + part(b)
    }

    public static let white = RGB(r: 1, g: 1, b: 1)
    public static let black = RGB(r: 0, g: 0, b: 0)
    public static let gray = RGB(r: 0.45, g: 0.45, b: 0.47)

    /// `amount` 0 keeps self, 1 returns `other`.
    public func mixed(with other: RGB, amount: Double) -> RGB {
        let t = min(1, max(0, amount))
        return RGB(
            r: r + (other.r - r) * t,
            g: g + (other.g - g) * t,
            b: b + (other.b - b) * t
        )
    }

    /// WCAG relative luminance.
    public var luminance: Double {
        func lin(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// WCAG contrast ratio, 1...21.
    public static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let la = a.luminance
        let lb = b.luminance
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// Derives readable bar colours from a calendar's colour.
public enum EventPalette {
    public static let lightBackground = RGB.white
    public static let darkBackground = RGB(r: 0.118, g: 0.118, b: 0.125)

    /// Soft fill for all-day bars.
    public static func fill(for color: RGB, dark: Bool) -> RGB {
        dark
            ? color.mixed(with: darkBackground, amount: 0.62)
            : color.mixed(with: lightBackground, amount: 0.78)
    }

    /// Text colour on top of `fill`, pushed until it reaches a contrast of 4.5:1.
    public static func text(for color: RGB, dark: Bool) -> RGB {
        let background = fill(for: color, dark: dark)
        let target: RGB = dark ? .white : .black
        var result = color.mixed(with: target, amount: 0.45)
        var steps = 0
        while RGB.contrast(result, background) < 4.5 && steps < 12 {
            result = result.mixed(with: target, amount: 0.2)
            steps += 1
        }
        return result
    }

    /// Solid marker colour (dots, circles, stripes, swatches) that stays visible on the page background.
    public static func marker(for color: RGB, dark: Bool) -> RGB {
        adjusted(color, dark: dark, minimumContrast: 3.0)
    }

    /// Colour for a title written directly on the page background (no pill behind it).
    public static func label(for color: RGB, dark: Bool) -> RGB {
        adjusted(color, dark: dark, minimumContrast: 4.5)
    }

    private static func adjusted(_ color: RGB, dark: Bool, minimumContrast: Double) -> RGB {
        let background = dark ? darkBackground : lightBackground
        let target: RGB = dark ? .white : .black
        var result = color
        var steps = 0
        while RGB.contrast(result, background) < minimumContrast && steps < 16 {
            result = result.mixed(with: target, amount: 0.15)
            steps += 1
        }
        return result
    }
}
