import CoreGraphics
import CoreImage

/// Prepares a cover to be light, once for every song.
enum GlowPicture {
    static let size = CGSize(width: 200, height: 62)
    private static let context = CIContext(options: [.cacheIntermediates: false])

    @concurrent static func make(from cover: CGImage, palette: CoverPalette) async -> CGImage? {
        let rows = palette.grid.map { $0.sum() }
        // The light comes from below, so the brighter half of the cover goes there.
        let isMirrored = rows.prefix(3).reduce(0, +) > rows.suffix(3).reduce(0, +)
        let brightness = palette.grid.map { $0.max() }.reduce(0, +) / Double(max(palette.grid.count, 1))
        // Dark covers are lit by themselves, which keeps their contrast.
        let gain = 0.9 * (1 + min(max((0.6 - brightness) * 2, 0), 1))

        let frame = CGRect(origin: .zero, size: size)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let canvas = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        canvas.interpolationQuality = .high
        if isMirrored {
            canvas.translateBy(x: 0, y: size.height)
            canvas.scaleBy(x: 1, y: -1)
        }
        canvas.draw(cover, in: frame)
        guard let small = canvas.makeImage() else { return nil }
        let image = CIImage(cgImage: small)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
            ])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.3])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: 4.5)
            .cropped(to: frame)
        return context.createCGImage(image, from: frame, format: .RGBA8, colorSpace: space)
    }
}
