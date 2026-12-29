import CoreGraphics
import SwiftUI

/// The colors of a cover where they are on it, and the one that stands for it.
struct CoverPalette: Equatable, Sendable {
    typealias RGB = SIMD3<Double>
    private static let count = 4
    /// Three rows of three, from the top left.
    let grid: [RGB]
    /// A vivid one that also fills a good part of the cover, for light.
    let accent: RGB

    static func color(_ value: RGB) -> Color { Color(.sRGB, red: value.x, green: value.y, blue: value.z) }

    @concurrent static func read(_ cover: CGImage?) async -> CoverPalette? { cover.flatMap(CoverPalette.init) }

    init?(_ cover: CGImage) {
        let side = 32
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cover, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return nil }
        self.init(pixels: stride(from: 0, to: bytes.count, by: 4).map {
            RGB(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255
        })
    }

    init?(pixels: [RGB]) {
        let side = Int(Double(pixels.count).squareRoot())
        guard let first = pixels.first, side >= 3, side * side == pixels.count else { return nil }
        func distance(_ a: RGB, _ b: RGB) -> Double { ((a - b) * (a - b)).sum() }
        func vividness(_ value: RGB) -> Double { value.max() - value.min() }
        // Starts from colors far apart, so small but striking ones are kept.
        var centers = [first]
        while centers.count < Self.count {
            let next = pixels.max { a, b in
                (centers.map { distance(a, $0) }.min() ?? 0) * (0.3 + vividness(a)) < (centers.map { distance(b, $0) }.min() ?? 0) * (0.3 + vividness(b))
            }
            centers.append(next ?? first)
        }
        var sizes = [Int](repeating: 0, count: centers.count)
        for _ in 0..<8 {
            var sums = [RGB](repeating: .zero, count: centers.count)
            sizes = [Int](repeating: 0, count: centers.count)
            for pixel in pixels {
                let nearest = centers.indices.min { distance(pixel, centers[$0]) < distance(pixel, centers[$1]) } ?? 0
                sums[nearest] += pixel
                sizes[nearest] += 1
            }
            for index in centers.indices where sizes[index] > 0 { centers[index] = sums[index] / Double(sizes[index]) }
        }
        // A small detail must not color the whole screen.
        func weight(_ index: Int) -> Double { (0.05 + vividness(centers[index])) * Double(sizes[index]) / Double(pixels.count) }
        accent = Self.tuned(centers[centers.indices.max { weight($0) < weight($1) } ?? 0], from: 0.7, to: 0.9)
        var sums = [RGB](repeating: .zero, count: 9), weights = [Double](repeating: 0, count: 9)
        for (index, pixel) in pixels.enumerated() {
            let cell = min(index / side * 3 / side, 2) * 3 + min(index % side * 3 / side, 2)
            // Plain averages of different colors turn to mud.
            let weight = 0.25 + vividness(pixel)
            sums[cell] += pixel * weight
            weights[cell] += weight
        }
        grid = zip(sums, weights).map { Self.tuned($0 / $1, from: 0.09, to: 0.62) }
    }

    /// A little richer, and never so bright that white words get lost.
    private static func tuned(_ value: RGB, from low: Double, to high: Double) -> RGB {
        let gray = RGB(repeating: value.sum() / 3)
        let rich = (gray + (value - gray) * 1.35).clamped(lowerBound: .zero, upperBound: .one)
        let peak = rich.max()
        guard peak > 0.02 else { return RGB(repeating: low * 0.6) }
        return rich * (min(max(peak, low), high) / peak)
    }
}
