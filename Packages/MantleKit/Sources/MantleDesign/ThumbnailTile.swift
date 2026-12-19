import AppKit
import CoreImage.CIFilterBuiltins
import ImageIO
import QuickLookThumbnailing
import SwiftUI

/// Square filled with a picture, with its name over a blur at the bottom.
/// Files without a picture show their icon instead.
public struct ThumbnailTile: View {
    public enum Source: Sendable {
        case file(URL)
        case image(Data)
    }

    private enum Phase {
        case loading, unavailable
        case ready(Thumbnail)
    }

    private let source: Source
    private let name: String?
    @State private var phase = Phase.loading
    @Environment(\.displayScale) private var displayScale

    /// - Parameter name: Pictures without one show their dimensions.
    public init(_ source: Source, name: String?) {
        self.source = source
        self.name = name
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: PanelStyle.tileRadius, style: .continuous)
        ZStack {
            switch phase {
            case .loading:
                shape.fill(.white.opacity(0.12))
            case .ready(let thumbnail):
                Image(decorative: thumbnail.image, scale: displayScale)
                    .resizable()
                    .background(.white.opacity(0.12))
                    .overlay(alignment: .bottom) { caption(name ?? thumbnail.dimensions).padding(.bottom, 7) }
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5) }
            case .unavailable:
                icon
            }
        }
        .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .task {
            let result = await Thumbnail.load(source, scale: displayScale)
            guard !Task.isCancelled else { return }
            phase = result.map(Phase.ready) ?? .unavailable
        }
    }

    private var icon: some View {
        VStack(spacing: 4) {
            Group {
                if case .file(let url) = source {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                } else {
                    Image(systemName: "photo").resizable().foregroundStyle(.secondary)
                }
            }
            .scaledToFit()
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            caption(name ?? "")
        }
        .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
        .tileGlass(interactive: true)
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .font(PanelStyle.caption)
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 8)
    }
}

/// A picture cropped to a tile. The blur is drawn into it once, so showing
/// and scrolling it costs no more than any other image.
struct Thumbnail: Sendable {
    let image: CGImage
    let dimensions: String

    static let context = CIContext()

    @concurrent static func load(_ source: ThumbnailTile.Source, scale: CGFloat) async -> Thumbnail? {
        let side = PanelStyle.tileSize * scale
        switch source {
        case .image(let data):
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
                  let height = properties[kCGImagePropertyPixelHeight] as? CGFloat, width > 0, height > 0
            else { return nil }
            // Large enough for the shorter side to fill the tile.
            let longest = side * min(max(width, height) / min(width, height), 4)
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: longest,
            ]
            guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return render(picture, side: side, dimensions: "\(Int(width)) × \(Int(height))")
        case .file(let url):
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: PanelStyle.tileSize * 2, height: PanelStyle.tileSize * 2),
                scale: scale,
                representationTypes: .thumbnail
            )
            guard let picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
            else { return nil }
            return render(picture, side: side, dimensions: "")
        }
    }

    static func render(_ picture: CGImage, side: CGFloat, dimensions: String) -> Thumbnail? {
        render(picture, size: CGSize(width: side, height: side)).map { Thumbnail(image: $0, dimensions: dimensions) }
    }

    /// - Parameter size: In pixels.
    static func render(_ picture: CGImage, size: CGSize) -> CGImage? {
        let bounds = CGRect(origin: .zero, size: size), side = size.height
        let width = CGFloat(picture.width), height = CGFloat(picture.height)
        let fill = max(size.width / width, size.height / height)
        let filled = CIImage(cgImage: picture)
            .transformed(by: CGAffineTransform(scaleX: fill, y: fill))
            .transformed(by: CGAffineTransform(translationX: (size.width - width * fill) / 2, y: (size.height - height * fill) / 2))
            .cropped(to: bounds)

        func fade(from top: CGFloat, to bottom: CGFloat, _ start: CIColor, _ end: CIColor) -> CIImage? {
            let gradient = CIFilter.smoothLinearGradient()
            gradient.point0 = CGPoint(x: 0, y: side * top)
            gradient.point1 = CGPoint(x: 0, y: side * bottom)
            gradient.color0 = start
            gradient.color1 = end
            return gradient.outputImage?.cropped(to: bounds)
        }
        let blur = CIFilter.maskedVariableBlur()
        blur.inputImage = filled.clampedToExtent()
        // Eased, because even a little blur is easy to see where it starts.
        let ramp = CIFilter.gammaAdjust()
        ramp.inputImage = fade(from: 0.46, to: 0, .black, .white)
        ramp.power = 2
        blur.mask = ramp.outputImage
        blur.radius = Float(side / 20)
        // Keeps white text readable over bright pictures.
        let shade = fade(from: 0.6, to: 0, CIColor(red: 0, green: 0, blue: 0, alpha: 0), CIColor(red: 0, green: 0, blue: 0, alpha: 0.85))
        guard let blurred = blur.outputImage?.cropped(to: bounds), let shade else { return nil }
        return context.createCGImage(shade.composited(over: blurred), from: bounds)
    }
}
