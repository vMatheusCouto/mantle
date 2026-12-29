import MantleCore
import SwiftUI

extension EnvironmentValues {
    /// Size of the notch the panel hangs from.
    @Entry public var notchSize = CGSize.zero
}

extension View {
    /// Puts controls in the space on both sides of the notch, above a panel's
    /// content. They take no room from the content itself.
    public func panelHeader(
        @ViewBuilder leading: () -> some View,
        @ViewBuilder trailing: () -> some View
    ) -> some View {
        overlay(alignment: .top) { PanelHeader(leading: leading(), trailing: trailing()) }
    }
}

private struct PanelHeader<Leading: View, Trailing: View>: View {
    /// Keeps controls clear of the camera housing.
    private static var gap: CGFloat { 6 }

    let leading: Leading
    let trailing: Trailing
    @Environment(\.notchSize) private var notch

    var body: some View {
        HStack(spacing: notch.width + Self.gap * 2) {
            HStack(spacing: 6) { leading }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) { trailing }.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1)
        .frame(height: notch.height)
        // The content starts a margin below the notch.
        .offset(y: -notch.height - NotchModel.topMargin)
    }
}

/// Round button beside the notch.
public struct HeaderButton: View {
    private let title: LocalizedStringKey
    private let symbol: String
    private let action: () -> Void

    public init(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                // Thin lines this small turn soft on scaled displays.
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.regular)
        // As far as the next button, so a near miss still counts.
        .background { Color.clear.contentShape(.rect).padding(.horizontal, -3).padding(.vertical, -6).onTapGesture(perform: action).accessibilityHidden(true) }
        .help(title)
        .accessibilityLabel(title)
    }
}
