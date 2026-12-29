import MantleCore
import MantleDesign
import SwiftUI

/// The dragged file, filling the notch from edge to edge.
struct FilePicture: View {
    let drop: FileDropModel
    /// Height of the hardware notch, which the picture fades into.
    let topHeight: CGFloat
    @Environment(\.displayScale) private var displayScale

    private static let blank: CGImage = {
        let context = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        return context!.makeImage()!
    }()

    var body: some View {
        let sends = drop.target.sends
        ZStack {
            Color(white: 0.1)
            // Stays in place, as adding a view while the notch opens drops frames.
            Image(decorative: drop.preview?.image ?? Self.blank, scale: displayScale)
                .resizable()
                .opacity(drop.preview == nil ? 0 : 1)
                // Only the picture fades. Animating the text along with it drops
                // frames as the notch opens.
                .animation(.smooth(duration: 0.2), value: drop.preview != nil)
        }
        .overlay(alignment: .top) {
            LinearGradient(
                stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.42), .init(color: .clear, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: topHeight * 2.4)
        }
        .overlay(alignment: .top) {
            if let icon = drop.preview?.icon {
                Image(decorative: icon, scale: displayScale).resizable().scaledToFit()
                    .frame(width: 72, height: 72)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                    .padding(.top, topHeight + 10)
            }
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: drop.preview?.title ?? "").font(.system(size: 15, weight: .semibold)).truncationMode(.middle)
                Text(drop.preview?.isSeveral == true ? "Let go to keep them here" : "Let go to keep it here")
                    .font(PanelStyle.detail)
                    .opacity(sends ? 0 : 0.75)
            }
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .padding(.bottom, 18)
        }
        .animation(.smooth(duration: 0.2), value: sends)
    }
}

/// Takes the place of the tab bar while files are dragged.
struct SendBar: View {
    let drop: FileDropModel
    /// Building glass takes longer than a frame, so it waits here unseen.
    let isShown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DestinationRow(drop: drop)
        .frame(width: drop.barWidth, height: FileDropModel.barHeight)
        .glassEffect(.clear.tint(.black.opacity(0.12)), in: .capsule)
        .background { DropCatcher() }
        .scaleEffect(isShown || reduceMotion ? 1 : 0.92, anchor: .top)
        .offset(y: isShown || reduceMotion ? 0 : -20)
        .opacity(isShown && !drop.destinations.isEmpty ? 1 : 0)
        .animation(isShown ? Motion.expandHeight.delay(0.08) : .smooth(duration: 0.14), value: isShown)
        .accessibilityLabel("Send")
        .accessibilityHidden(!isShown)
    }
}

/// The ways to send files. Only the highlight follows the pointer.
struct DestinationRow: View {
    let drop: FileDropModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(drop.destinations.enumerated()), id: \.element.id) { index, destination in
                segment(destination, isSelected: drop.target == .send(index))
            }
        }
        .padding(4)
        .foregroundStyle(.white)
        .animation(.smooth(duration: 0.16), value: drop.target)
    }

    private func segment(_ destination: FileDropModel.Destination, isSelected: Bool) -> some View {
        VStack(spacing: 1) {
            Group {
                if let icon = destination.icon {
                    Image(decorative: icon, scale: 2).resizable().interpolation(.high)
                } else if let symbol = destination.symbol {
                    Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                }
            }
            .frame(width: FileDropModel.Destination.iconSide, height: FileDropModel.Destination.iconSide)
            Text(verbatim: destination.title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 4)
        }
        .opacity(isSelected ? 1 : 0.85)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Capsule().fill(.white.opacity(isSelected ? 0.28 : 0)) }
    }
}

/// Makes the gap above a bar part of the target.
struct DropCatcher: View {
    var body: some View {
        Rectangle().fill(.black.opacity(0.02)).frame(height: NotchModel.tabBarSpacing * 2 + FileDropModel.barHeight)
    }
}
