import MantleCore
import MantleDesign
import SwiftUI

/// The animated notch body. One shape morphs between every presentation, so
/// transitions can be interrupted and redirected at any point.
public struct NotchSurface<Compact: View, Alert: View, Expanded: View, TabBar: View, SideControls: View, Glow: View>: View {
    private let model: NotchModel
    private let compact: Compact
    private let alert: Alert
    private let expanded: Expanded
    private let tabBar: TabBar
    private let sideControls: SideControls
    private let glow: Glow
    private let isGlowing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var shared

    public init(
        model: NotchModel,
        isGlowing: Bool = false,
        @ViewBuilder compact: () -> Compact,
        @ViewBuilder alert: () -> Alert = { EmptyView() },
        @ViewBuilder expanded: () -> Expanded,
        @ViewBuilder tabBar: () -> TabBar,
        @ViewBuilder sideControls: () -> SideControls = { EmptyView() },
        @ViewBuilder glow: () -> Glow = { EmptyView() }
    ) {
        self.model = model
        self.compact = compact()
        self.alert = alert()
        self.expanded = expanded()
        self.tabBar = tabBar()
        self.sideControls = sideControls()
        self.glow = glow()
        self.isGlowing = isGlowing
    }

    private var isExpanded: Bool { model.presentation == .expanded }
    private var hasControls: Bool { isExpanded || model.presentation == .peek }
    private var shape: NotchShape {
        switch model.presentation {
        case .expanded, .files: NotchShape(topRadius: 12, bottomRadius: NotchModel.cornerRadius)
        case .peek: NotchShape(topRadius: 10, bottomRadius: 30)
        case .idle, .compact: NotchShape(topRadius: 6, bottomRadius: 12)
        }
    }

    public var body: some View {
        VStack(spacing: NotchModel.tabBarSpacing) {
            surface
                .background(alignment: .topLeading) {
                    if isExpanded, model.hasSideControls {
                        sideControls
                            // Centered on the content, whatever the height of either.
                            .frame(height: model.bodySize.height - model.geometry.notchRect.height - NotchModel.topMargin - NotchModel.bottomMargin)
                            .padding(.top, model.geometry.notchRect.height + NotchModel.topMargin)
                            // The body is drawn wider than it is, for the curves at the top.
                            .offset(x: shape.topRadius - NotchModel.sideControlsWidth)
                            .transition(sideControlsTransition)
                    }
                }
                .zIndex(1)
            if isExpanded {
                tabBar
                    .frame(height: NotchModel.tabBarHeight, alignment: .top)
                    .transition(tabBarTransition)
            } else if model.presentation == .files || model.drop.isNear {
                SendBar(drop: model.drop, isShown: model.presentation == .files)
                    .transition(.asymmetric(insertion: .identity, removal: tabBarTransition))
            }
        }
        .opacity(model.isHidden ? 0 : 1)
        .animation(resolved(Motion.collapse), value: model.isHidden)
        .animation(resolved(isExpanded || model.presentation == .files ? Motion.expandWidth : Motion.collapse), value: model.presentation)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        // The panel never becomes key, so controls would otherwise look inactive.
        .environment(\.controlActiveState, .key)
        .environment(\.notchNamespace, shared)
        .sensoryFeedback(.alignment, trigger: isExpanded) { _, isOpen in isOpen && model.settings.playsHaptics }
    }

    private func resolved(_ animation: Animation) -> Animation {
        Motion.resolved(animation, reduceMotion: reduceMotion)
    }

    private func bodyAnimation(expanding: Animation) -> Animation {
        switch model.presentation {
        case .expanded, .peek, .files: resolved(expanding)
        case .idle, .compact: resolved(Motion.collapse)
        }
    }

    /// Slides out from behind the body once it has opened.
    private var tabBarTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let tucked = AnyTransition.offset(y: -20).combined(with: .scale(scale: 0.92, anchor: .top)).combined(with: .opacity)
        return .asymmetric(
            insertion: tucked.animation(Motion.expandHeight.delay(0.08)),
            removal: tucked.animation(.smooth(duration: 0.14))
        )
    }

    private var sideControlsTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let tucked = AnyTransition.offset(x: 20).combined(with: .scale(scale: 0.92, anchor: .trailing)).combined(with: .opacity)
        return .asymmetric(
            insertion: tucked.animation(Motion.expandHeight.delay(0.08)),
            removal: tucked.animation(.smooth(duration: 0.14))
        )
    }

    private var surface: some View {
        let size = model.bodySize
        let shape = shape
        return Color.clear
            .animation(bodyAnimation(expanding: Motion.expandWidth)) {
                $0.modifier(AnimatedLength(axis: .horizontal, length: size.width + shape.topRadius * 2))
            }
            .animation(bodyAnimation(expanding: Motion.expandHeight)) {
                $0.modifier(AnimatedLength(axis: .vertical, length: size.height))
            }
            .background {
                NotchBackground(
                    shape: shape,
                    isGlass: isExpanded && model.settings.progressiveBlur,
                    notchFraction: model.geometry.notchRect.height / max(size.height, 1)
                )
            }
            .overlay(alignment: .bottom) {
                if isExpanded, isGlowing {
                    glow
                        // Light in the glass, not paint over it.
                        .opacity(model.settings.progressiveBlur ? 0.82 : 0.95)
                        .mask { LinearGradient(stops: glowFade, startPoint: .top, endPoint: .bottom) }
                        .transition(.opacity.animation(.smooth(duration: 0.45)))
                }
            }
            .overlay(alignment: .top) { content }
            .clipShape(shape)
            .contentShape(shape)
            .onTapGesture { if !isExpanded { model.open() } }
            // Closed, it is one button that speaks the current activity.
            .accessibilityElement(children: hasControls ? .contain : .combine)
            .accessibilityLabel("Notch", isEnabled: hasControls || model.presentation == .idle)
            .accessibilityAddTraits(hasControls ? [] : .isButton)
            .accessibilityAction { if !isExpanded { model.open() } }
            .accessibilityAction(.escape) { model.close() }
            .accessibilityAction(named: isExpanded ? "Close" : "Open") {
                if isExpanded { model.close() } else { model.open() }
            }
    }

    /// As the glass does, it leaves the notch itself and the text in black.
    private var glowFade: [Gradient.Stop] {
        [
            .init(color: .clear, location: 0.3), .init(color: .black.opacity(0.22), location: 0.52),
            .init(color: .black.opacity(0.62), location: 0.76), .init(color: .black, location: 1),
        ]
    }

    /// Stays on the way back, so the notch swallows the picture.
    private var filesTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.smooth(duration: 0.18)),
            removal: .opacity.animation(.smooth(duration: 0.26))
        )
    }

    @ViewBuilder private var content: some View {
        let notchHeight = model.geometry.notchRect.height
        switch model.presentation {
        case .idle:
            EmptyView()
        case .compact:
            compact
                .frame(width: model.compactWidth, height: model.compactHeight)
                .offset(x: reduceMotion ? 0 : model.pull.width)
                .animation(resolved(Motion.compact), value: model.pull.width)
                .transition(.notchCompact(reduceMotion: reduceMotion))
        case .peek:
            alert
                .padding(.top, notchHeight)
                .padding(.horizontal, NotchModel.sideMargin)
                .padding(.bottom, 12)
                .frame(width: model.alertSize.width, height: model.alertSize.height)
                .transition(.notchExpanded(reduceMotion: reduceMotion))
        case .files:
            FilePicture(drop: model.drop, topHeight: notchHeight)
                // Keeps its size, and the notch closes in around it.
                .frame(width: FileDropModel.width, height: notchHeight + FileDropModel.height)
                .transition(filesTransition)
        case .expanded:
            expanded
                .environment(\.notchSize, model.geometry.notchRect.size)
                .padding(.top, notchHeight + NotchModel.topMargin)
                .padding(.horizontal, NotchModel.sideMargin)
                .padding(.bottom, NotchModel.bottomMargin)
                .frame(width: model.expandedSize.width, height: model.expandedSize.height)
                .transition(.notchExpanded(reduceMotion: reduceMotion))
        }
    }
}

/// Animates one side of a frame, so width and height can use different springs.
private struct AnimatedLength: ViewModifier, Animatable {
    let axis: Axis
    var length: CGFloat

    nonisolated var animatableData: CGFloat {
        get { length }
        set { length = newValue }
    }

    func body(content: Content) -> some View {
        // A spring may briefly undershoot.
        let length = max(length, 0)
        content.frame(width: axis == .horizontal ? length : nil, height: axis == .vertical ? length : nil)
    }
}
