import MantleDesign
import SwiftUI

/// The lock screen as it will be, on a small display.
public struct LockScreenPreview: View {
    private let lock: LockScreen
    private static let size = CGSize(width: 1470, height: 956)

    /// - Parameter lock: Made with ``LockScreen/sample(media:lyrics:)``.
    public init(lock: LockScreen) { self.lock = lock }

    public var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / Self.size.width
            ZStack(alignment: .top) {
                LockWallpaper(lock: lock)
                LockPlayer(lock: lock)
                NotchShape(topRadius: 6, bottomRadius: 12).fill(.black).frame(width: 191, height: 32)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
