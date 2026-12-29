// Draws the cover of the setup's song, so its source is part of the project.
// Usage: swiftc -O Scripts/draw-setup-cover.swift -o /tmp/draw && /tmp/draw <file.jpg>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 480

/// The same picture every time.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
var random = Seeded(state: 41)

func hash(_ x: Int, _ y: Int, _ seed: Int) -> Double {
    var n = Seeded(state: UInt64(bitPattern: Int64(x &* 73_856_093 ^ y &* 19_349_663 ^ seed &* 83_492_791)))
    return Double(n.next() >> 11) / Double(1 << 53)
}
func smooth(_ t: Double) -> Double { let t = min(max(t, 0), 1); return t * t * (3 - 2 * t) }
func noise(_ x: Double, _ y: Double, _ seed: Int) -> Double {
    let x0 = Int(floor(x)), y0 = Int(floor(y)), fx = smooth(x - floor(x)), fy = smooth(y - floor(y))
    let top = hash(x0, y0, seed) * (1 - fx) + hash(x0 + 1, y0, seed) * fx
    let bottom = hash(x0, y0 + 1, seed) * (1 - fx) + hash(x0 + 1, y0 + 1, seed) * fx
    return top * (1 - fy) + bottom * fy
}
func clouds(_ x: Double, _ y: Double, _ seed: Int, octaves: Int = 5) -> Double {
    var sum = 0.0, level = 0.5, scale = 1.0
    for octave in 0..<octaves { sum += level * noise(x * scale, y * scale, seed + octave); level /= 2; scale *= 2.05 }
    return sum
}

// Scratches and dust, drawn first so they can fade into the print.
let marks = CGContext(
    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
)!
for _ in 0..<26 {
    let x = Double.random(in: 0...Double(side), using: &random), y = Double.random(in: 0...Double(side), using: &random)
    let length = Double.random(in: 14...130, using: &random), angle = Double.random(in: 1.2...1.9, using: &random)
    marks.setStrokeColor(gray: 1, alpha: Double.random(in: 0.08...0.38, using: &random))
    marks.setLineWidth(Double.random(in: 0.4...1, using: &random))
    marks.move(to: CGPoint(x: x, y: y))
    marks.addQuadCurve(
        to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length),
        control: CGPoint(x: x + cos(angle) * length / 2 + Double.random(in: -4...4, using: &random), y: y + sin(angle) * length / 2)
    )
    marks.strokePath()
}
for _ in 0..<170 {
    let size = Double.random(in: 0.5...1.9, using: &random)
    marks.setFillColor(gray: 1, alpha: Double.random(in: 0.15...0.6, using: &random))
    marks.fillEllipse(in: CGRect(
        x: Double.random(in: 0...Double(side), using: &random), y: Double.random(in: 0...Double(side), using: &random), width: size, height: size
    ))
}
let worn = marks.data!.assumingMemoryBound(to: UInt8.self)

var pixels = [UInt8](repeating: 255, count: side * side * 4)
for row in 0..<side {
    for column in 0..<side {
        let u = Double(column) / Double(side), v = Double(row) / Double(side)
        // Faded blue ink, uneven as on old paper.
        let stain = clouds(u * 3, v * 3, 7) - 0.48, fiber = clouds(u * 60, v * 14, 23, octaves: 3) - 0.44
        let height = 0.5 + 0.13 * (0.5 - v) + stain * 0.2 + fiber * 0.07
        var color = (r: height * 0.72, g: height * 0.93, b: height * 1.16)

        // A gray stone, lit from the upper left, with its shadow on the paper.
        let radius = 0.215, x = (u - 0.5) / radius, y = (v - 0.49) / radius
        let distance = (x * x + y * y).squareRoot()
        let shadow = exp(-pow(max(((x - 0.2) * (x - 0.2) + (y - 0.32) * (y - 0.32)).squareRoot() - 0.72, 0) * 2.6, 2)) * 0.42
        color = (color.r * (1 - shadow), color.g * (1 - shadow), color.b * (1 - shadow * 0.92))
        let edge = 1 - smooth((distance - 0.985) / 0.03)
        if edge > 0 {
            let depth = max(1 - x * x - y * y, 0).squareRoot()
            let bump = clouds(x * 2.4 + 9, y * 2.4, 51, octaves: 6), next = clouds(x * 2.4 + 9.05, y * 2.4 + 0.05, 51, octaves: 6)
            let light = max(-0.5 * x - 0.58 * y + 0.64 * depth + (next - bump) * 2.6, 0)
            let stone = 0.13 + light * 0.58 + (bump - 0.48) * 0.3
            color.r += (stone * 1.01 - color.r) * edge
            color.g += (stone - color.g) * edge
            color.b += (stone * 0.985 - color.b) * edge
        }

        // The ring a record leaves on its sleeve, and rubbed edges.
        let fromCenter = ((u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5)).squareRoot()
        let ring = exp(-pow((fromCenter - 0.455) / 0.007, 2)) * max(clouds(u * 9, v * 9, 91) - 0.36, 0) * 0.65
        let border = min(min(u, 1 - u), min(v, 1 - v))
        let rubbed = (1 - smooth(border / (0.012 + 0.05 * max(clouds(u * 11, v * 11, 67) - 0.38, 0)))) * 0.34
        let mark = Double(worn[row * side + column]) / 255 * 0.42 + ring + rubbed
        let grain = (Double.random(in: 0...1, using: &random) + Double.random(in: 0...1, using: &random) - 1) * 0.085
        let vignette = 1 - 0.36 * smooth((fromCenter - 0.25) / 0.5)
        for (offset, (value, paper)) in [(color.r, 0.80), (color.g, 0.81), (color.b, 0.79)].enumerated() {
            let faded = 0.055 + value * vignette * 0.93 + grain
            pixels[(row * side + column) * 4 + offset] = UInt8(min(max(faded + (paper - faded) * mark, 0), 1) * 255)
        }
    }
}
let image = CGImage(
    width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
    provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent
)!
let file = CGImageDestinationCreateWithURL(URL(filePath: CommandLine.arguments[1]) as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary)
CGImageDestinationFinalize(file)
