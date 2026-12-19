import SwiftUI

/// A color written as text: `#F80`, `#FF8800`, `#FF8800CC`, `rgb(255, 136, 0)`
/// or `hsl(32, 100%, 50%)`.
struct ClipboardColor: Sendable, Equatable {
    var red, green, blue: Double
    var alpha = 1.0

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
    /// Whether dark text reads better than white on top of it.
    var isLight: Bool { (0.299 * red + 0.587 * green + 0.114 * blue) * alpha > 0.6 }

    init?(_ text: String) {
        guard text.utf8.count <= 64 else { return nil }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("#") { self.init(hex: text.dropFirst()) } else { self.init(function: text) }
    }

    private init?(hex: Substring) {
        guard hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        var digits = String(hex)
        if digits.count == 3 || digits.count == 4 {
            // `#123` is more often an issue number than a color.
            guard digits.contains(where: \.isLetter) || Set(digits).count == 1 else { return nil }
            digits = digits.map { "\($0)\($0)" }.joined()
        }
        if digits.count == 6 { digits += "ff" }
        guard digits.count == 8, let value = UInt32(digits, radix: 16) else { return nil }
        func channel(_ shift: UInt32) -> Double { Double(value >> shift & 0xFF) / 255 }
        red = channel(24)
        green = channel(16)
        blue = channel(8)
        alpha = channel(0)
    }

    private init?(function text: String) {
        guard text.hasSuffix(")"), let open = text.firstIndex(of: "(") else { return nil }
        let name = text[..<open]
        let parts = text[text.index(after: open)...].dropLast().split { ", /\t".contains($0) }
        guard parts.count == 3 || parts.count == 4 else { return nil }
        /// Percentages are fractions of one; other numbers are divided by `scale`.
        func number(_ index: Int, scale: Double) -> Double? {
            let part = parts[index]
            let isPercent = part.hasSuffix("%")
            guard let value = Double(isPercent ? part.dropLast() : part), value.isFinite else { return nil }
            return min(max(value / (isPercent ? 100 : scale), 0), 1)
        }
        if parts.count == 4 {
            guard let value = number(3, scale: 1) else { return nil }
            alpha = value
        }
        switch name {
        case "rgb", "rgba":
            guard let r = number(0, scale: 255), let g = number(1, scale: 255), let b = number(2, scale: 255) else { return nil }
            (red, green, blue) = (r, g, b)
        case "hsl", "hsla":
            let degrees = parts[0].hasSuffix("deg") ? parts[0].dropLast(3) : parts[0]
            guard let hue = Double(degrees), hue.isFinite,
                  let saturation = number(1, scale: 100), let lightness = number(2, scale: 100) else { return nil }
            func channel(_ offset: Double) -> Double {
                let position = (offset + hue / 30).truncatingRemainder(dividingBy: 12)
                let k = position < 0 ? position + 12 : position
                return lightness - saturation * min(lightness, 1 - lightness) * max(-1, min(k - 3, 9 - k, 1))
            }
            (red, green, blue) = (channel(0), channel(8), channel(4))
        default: return nil
        }
    }
}
