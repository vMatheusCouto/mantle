import MantleCore
import MantleDesign
import SwiftUI

/// The animated notch body. One shape morphs between every presentation, so
/// transitions can be interrupted and redirected at any point.
public struct NotchSurface<Compact: View, Expanded: View>: View {
    private let model: NotchModel
    private let compact: Compact
    private let expanded: Expanded
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        model: NotchModel,
        @ViewBuilder compact: () -> Compact,
        @ViewBuilder expanded: () -> Expanded
    ) {
        self.model = model
        self.compact = compact()
        self.expanded = expanded()
    }

    private var isExpanded: Bool { model.presentation == .expanded }
    private var shape: NotchShape {
        isExpanded ? NotchShape(topRadius: 12, bottomRadius: NotchModel.cornerRadius) : NotchShape(topRadius: 6, bottomRadius: 12)
    }

    public var body: some View {
        let size = model.bodySize
        let shape = shape
        ZStack(alignment: .top) {
            NotchBackground(
                shape: shape,
                isGlass: isExpanded && model.settings.progressiveBlur,
                notchFraction: model.geometry.notchRect.height / max(size.height, 1)
            )
            switch model.presentation {
            case .idle:
                EmptyView()
            case .compact, .peek:
                compact
                    .frame(height: model.geometry.notchRect.height)
                    .padding(.horizontal, shape.topRadius)
                    .transition(.opacity)
            case .expanded:
                expanded
                    .padding(.top, model.geometry.notchRect.height + NotchModel.topMargin)
                    .padding(.horizontal, shape.topRadius + NotchModel.sideMargin)
                    .padding(.bottom, NotchModel.bottomMargin)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width + shape.topRadius * 2, height: size.height)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { if !isExpanded { model.open() } }
        .animation(
            Motion.resolved(isExpanded ? Motion.expand : Motion.collapse, reduceMotion: reduceMotion),
            value: model.presentation
        )
        .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: model.bodySize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        // The panel never becomes key, so controls would otherwise look inactive.
        .environment(\.controlActiveState, .key)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch")
        .accessibilityAction(named: isExpanded ? "Close" : "Open") {
            if isExpanded { model.close() } else { model.open() }
        }
    }
}
