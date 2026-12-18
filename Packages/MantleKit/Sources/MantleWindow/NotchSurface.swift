import MantleCore
import MantleDesign
import SwiftUI

/// The animated notch body. One shape morphs between every presentation, so
/// transitions can be interrupted and redirected at any point.
public struct NotchSurface<Compact: View, Expanded: View, TabBar: View>: View {
    private let model: NotchModel
    private let compact: Compact
    private let expanded: Expanded
    private let tabBar: TabBar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        model: NotchModel,
        @ViewBuilder compact: () -> Compact,
        @ViewBuilder expanded: () -> Expanded,
        @ViewBuilder tabBar: () -> TabBar
    ) {
        self.model = model
        self.compact = compact()
        self.expanded = expanded()
        self.tabBar = tabBar()
    }

    private var isExpanded: Bool { model.presentation == .expanded }
    private var shape: NotchShape {
        isExpanded ? NotchShape(topRadius: 12, bottomRadius: NotchModel.cornerRadius) : NotchShape(topRadius: 6, bottomRadius: 12)
    }

    public var body: some View {
        VStack(spacing: NotchModel.tabBarSpacing) {
            surface
            if isExpanded {
                tabBar
                    .frame(height: NotchModel.tabBarHeight)
                    .transition(reduceMotion ? AnyTransition.opacity : .opacity.combined(with: .scale(scale: 0.8, anchor: .top)))
            }
        }
        .animation(
            Motion.resolved(isExpanded ? Motion.expand : Motion.collapse, reduceMotion: reduceMotion),
            value: model.presentation
        )
        .animation(Motion.resolved(Motion.compact, reduceMotion: reduceMotion), value: model.bodySize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        // The panel never becomes key, so controls would otherwise look inactive.
        .environment(\.controlActiveState, .key)
    }

    private var surface: some View {
        let size = model.bodySize
        let shape = shape
        return ZStack(alignment: .top) {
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
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch")
        .accessibilityAction(named: isExpanded ? "Close" : "Open") {
            if isExpanded { model.close() } else { model.open() }
        }
    }
}
