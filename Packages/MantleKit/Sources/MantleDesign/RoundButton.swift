import SwiftUI

/// Circular system glass button with an icon, for the expanded panel.
public struct RoundButton: View {
    private let title: LocalizedStringKey
    private let symbol: String
    private let size: ControlSize
    private let action: () -> Void

    public init(_ title: LocalizedStringKey, symbol: String, size: ControlSize = .extraLarge, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .contentTransition(.symbolEffect(.replace))
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(size)
    }
}
