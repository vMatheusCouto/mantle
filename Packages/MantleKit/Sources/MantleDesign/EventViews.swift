import SwiftUI

/// Large symbol on the left of a short event.
public struct EventSymbol: View {
    private let symbol: String
    private let tint: Color

    public init(_ symbol: String, tint: Color = .white) {
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 32, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 52, height: 56)
            .accessibilityHidden(true)
    }
}

/// Lays out a short event: a symbol, two lines of text, and what to do next.
public struct EventRow<Trailing: View>: View {
    private let symbol: EventSymbol
    private let title: Text
    private let detail: Text?
    private let trailing: Trailing

    public init(_ symbol: EventSymbol, title: Text, detail: Text? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 12) {
            symbol
            PanelHeading(title, detail: detail)
            trailing.fixedSize()
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}
