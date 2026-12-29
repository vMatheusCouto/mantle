import MantleCore
import SwiftUI

/// Measurements and type shared by every expanded panel.
public enum PanelStyle {
    /// Tiles fill the panel's height.
    public static let tileSize: CGFloat = 96
    /// Concentric with the corners of the panel.
    public static let tileRadius = NotchModel.cornerRadius - NotchModel.sideMargin
    public static let spacing: CGFloat = 16
    public static let headerHeight: CGFloat = 24
    public static let title = Font.system(size: 14, weight: .semibold)
    public static let detail = Font.system(size: 13)
    public static let caption = Font.system(size: 11, weight: .semibold)
}

extension View {
    public func tileGlass(interactive: Bool = false) -> some View {
        glassEffect(
            .regular.interactive(interactive),
            in: .rect(cornerRadius: PanelStyle.tileRadius, style: .continuous)
        )
    }
}

/// Large square on the left of a panel, the counterpart of album artwork.
public struct SymbolTile: View {
    private let symbol: String
    private let tint: Color

    public init(_ symbol: String, tint: Color = .white) {
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 38, weight: .medium))
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
            .tileGlass()
            .accessibilityHidden(true)
    }
}

/// Title over secondary text.
public struct PanelHeading: View {
    private let title: Text
    private let detail: Text?

    public init(_ title: Text, detail: Text? = nil) {
        self.title = title
        self.detail = detail
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title.font(PanelStyle.title).foregroundStyle(.white)
            if let detail { detail.font(PanelStyle.detail).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Empty and permission states, laid out like the panels they stand in for.
public struct PanelMessage<Actions: View>: View {
    private let symbol: String
    private let title: LocalizedStringKey
    private let detail: LocalizedStringKey
    private let bundle: Bundle
    private let actions: Actions

    public init(
        _ title: LocalizedStringKey,
        symbol: String,
        detail: LocalizedStringKey,
        bundle: Bundle = .main,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.symbol = symbol
        self.detail = detail
        self.bundle = bundle
        self.actions = actions()
    }

    public var body: some View {
        HStack(spacing: PanelStyle.spacing) {
            SymbolTile(symbol, tint: .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title, bundle: bundle).font(PanelStyle.title).foregroundStyle(.white)
                Text(detail, bundle: bundle).font(PanelStyle.detail).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                actions.padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Large bare symbol button, as in the system media controls.
public struct GlyphButton: View {
    private let title: LocalizedStringKey
    private let symbol: String
    private let size: CGFloat
    private let action: () -> Void

    public init(_ title: LocalizedStringKey, symbol: String, size: CGFloat = 20, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(.white)
                // Quick enough to be over with the press itself.
                .contentTransition(.symbolEffect(.replace, options: .speed(1.8)))
                .animation(Motion.content, value: symbol)
                .frame(width: 40, height: 32)
                .contentShape(.rect.inset(by: -5))
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel(title)
    }
}

/// Slim bar without a knob. Takes a fraction from 0 to 1.
public struct SlimBar: View {
    private let fraction: Double
    @Environment(\.colorSchemeContrast) private var contrast
    private let tint: Color

    public init(fraction: Double, tint: Color = .white.opacity(0.75)) {
        self.fraction = fraction
        self.tint = tint
    }

    public var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(.white.opacity(contrast == .increased ? 0.4 : 0.22))
                .overlay(alignment: .leading) {
                    Rectangle().fill(tint).frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
                .clipShape(.capsule)
        }
        .frame(height: 6)
    }
}
