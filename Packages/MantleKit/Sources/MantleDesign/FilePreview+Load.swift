import AppKit
import CoreImage.CIFilterBuiltins
import MantleCore
import QuickLookThumbnailing
import Synchronization

extension FilePreview {
    private static let shownFiles = 3

    /// The first picture also compiles the effects it uses, which would
    /// otherwise fall into the opening animation.
    @concurrent public static func warmUp() async {
        guard !isWarm.withLock({ let was = $0; $0 = true; return was }) else { return }
        let size = CGSize(width: 680, height: 344)
        let blank = CIImage(color: .gray).cropped(to: CGRect(origin: .zero, size: size))
        guard let image = Thumbnail.context.createCGImage(blank, from: blank.extent) else { return }
        _ = Thumbnail.render(image, size: size)
        _ = await glow(of: image, size: size)
    }

    private static let isWarm = Mutex(false)

    /// - Parameter size: Of the area the picture fills, in points.
    public static func load(_ files: [URL], title: String, size: CGSize, scale: CGFloat) async -> FilePreview {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        guard files.count > 1 else {
            let (image, icon) = await face(of: files[0], size: pixels)
            return FilePreview(title: title, image: image, icon: icon)
        }
        // Several files stand side by side.
        let shown = files.prefix(shownFiles), gap = 2 * scale
        let column = CGSize(width: ((pixels.width - gap * CGFloat(shown.count - 1)) / CGFloat(shown.count)).rounded(), height: pixels.height)
        var faces: [(image: CGImage?, icon: CGImage?)] = []
        for file in shown { await faces.append(face(of: file, size: column)) }
        guard let context = CGContext(
            data: nil, width: Int(pixels.width), height: Int(pixels.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, // The layout the screen uses, so showing it needs no conversion.
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return FilePreview(title: title, isSeveral: true, image: nil, icon: nil) }
        for (index, face) in faces.enumerated() {
            let frame = CGRect(origin: CGPoint(x: CGFloat(index) * (column.width + gap), y: 0), size: column)
            if let image = face.image { context.draw(image, in: frame) }
            if let icon = face.icon {
                let side = 64 * scale
                let top = pixels.height - (size.height - FileDropModel.height + 14) * scale
                context.draw(icon, in: CGRect(x: frame.midX - side / 2, y: top - side, width: side, height: side))
            }
        }
        return FilePreview(title: title, isSeveral: true, image: context.makeImage(), icon: nil)
    }

    /// The picture of a file, or its icon over a background of its colors.
    private static func face(of file: URL, size: CGSize) async -> (image: CGImage?, icon: CGImage?) {
        if let picture = await picture(of: file, size: size) { return (picture, nil) }
        var rect = CGRect(x: 0, y: 0, width: 256, height: 256)
        guard let icon = NSWorkspace.shared.icon(forFile: file.path).cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return (nil, nil) }
        return (await glow(of: icon, size: size), icon)
    }

    @concurrent private static func picture(of url: URL, size: CGSize) async -> CGImage? {
        let side = max(size.width, size.height)
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: side, height: side), scale: 1, representationTypes: .thumbnail
        )
        guard let picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage else { return nil }
        return Thumbnail.render(picture, size: size)
    }

    /// The colors of an icon, spread out into a soft background.
    @concurrent private static func glow(of icon: CGImage, size: CGSize) async -> CGImage? {
        let bounds = CGRect(origin: .zero, size: size)
        let fill = size.width * 1.5 / CGFloat(icon.width)
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = CIImage(cgImage: icon)
            .transformed(by: CGAffineTransform(scaleX: fill, y: fill))
            .transformed(by: CGAffineTransform(
                translationX: (size.width - CGFloat(icon.width) * fill) / 2,
                y: (size.height - CGFloat(icon.height) * fill) / 2
            ))
        blur.radius = Float(size.height / 5)
        let colors = CIFilter.colorControls()
        colors.inputImage = blur.outputImage?.cropped(to: bounds)
        colors.saturation = 1.4
        // Dark enough for white text, whatever the color of the icon.
        let shade = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0.62)).cropped(to: bounds)
        guard let spread = colors.outputImage else { return nil }
        let output = shade.composited(over: spread).composited(over: CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.11)).cropped(to: bounds))
        return Thumbnail.context.createCGImage(output, from: bounds)
    }
}
