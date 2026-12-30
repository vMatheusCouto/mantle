import AppKit
import MantleCore
import MantleDesign
import SwiftUI

struct UpdateRing: View {
    let progress: Double
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: lineWidth)
            Circle().trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .animation(.smooth(duration: 0.5), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Update")
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

struct UpdateAlert: View {
    let module: UpdateModule
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let rowHeight: CGFloat = 24
    private static let listSpacing: CGFloat = 6

    static func listHeight(_ count: Int) -> CGFloat { CGFloat(count) * rowHeight + listSpacing + 6 }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.listSpacing) {
            header.frame(height: NotchModel.alertHeight - 12)
            if module.isReading {
                list.transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(Motion.resolved(Motion.expandHeight, reduceMotion: reduceMotion), value: module.isReading)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(module.news.indices, id: \.self) { index in
                HStack(spacing: 14) {
                    Image(systemName: module.news[index].symbol)
                        .foregroundStyle(.blue)
                        .frame(width: 54)
                        .accessibilityHidden(true)
                    Text(module.news[index].text).foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .font(PanelStyle.detail)
                .frame(height: Self.rowHeight)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            UpdateEmblem(phase: module.phase, progress: module.progress)
            ZStack {
                PanelHeading(title, detail: detail)
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .offset(y: 10).combined(with: .opacity), removal: .offset(y: -10).combined(with: .opacity)
                    ))
            }
            if case .offered = module.phase {
                HStack(spacing: 8) {
                    Button("Later") { module.reply(false) }.buttonStyle(.glass)
                    Button("Update") { module.reply(true) }.buttonStyle(.glassProminent).tint(.blue)
                }
                .fixedSize()
                .transition(.opacity)
            } else if case .updated = module.phase, !module.news.isEmpty {
                Button(module.isReading ? "Close" : "What’s New") { if module.isReading { module.end() } else { module.read() } }
                    .buttonStyle(.glass)
                    .fixedSize()
                    .transition(.opacity)
            }
        }
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .animation(.smooth(duration: 0.4), value: step)
    }

    /// The words change with the step, not with every bit of progress.
    private var step: Int {
        switch module.phase {
        case nil: 0
        case .checking: 1
        case .current: 2
        case .failed: 3
        case .offered: 4
        case .loading: 5
        case .installing: 6
        case .updated: module.isReading ? 8 : 7
        }
    }

    private var title: Text {
        switch module.phase {
        case .checking: Text("Checking for Updates…")
        case .current: Text("Mantle Is Up to Date")
        case .failed: Text("Couldn’t Update")
        case .offered: Text("New Version")
        case .loading: Text("Downloading…")
        case .installing: Text("Installing…")
        case .updated where module.isReading: Text("What’s New")
        case .updated where !module.news.isEmpty: Text("Updated")
        case .updated: Text("Mantle Is Updated")
        case nil: Text(verbatim: "")
        }
    }

    private var detail: Text? {
        switch module.phase {
        // Short, to fit beside the buttons.
        case .offered(let version): Text(verbatim: version)
        case .updated(let version): Text("Version \(version)")
        case .failed: Text("Try again later.")
        case .installing: Text("Mantle will be right back.")
        default: nil
        }
    }
}

private struct UpdateEmblem: View {
    let phase: UpdateModule.Phase?
    let progress: Double
    @State private var hasArrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isUpdated: Bool { if case .updated = phase { true } else { false } }
    private var showsRing: Bool {
        switch phase {
        case .loading, .installing, .updated: true
        default: false
        }
    }
    private var isGathering: Bool { phase == .installing }

    var body: some View {
        ZStack {
            // A gradient, since a blur this large would take longer than a frame.
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.55), .blue.opacity(0.25), .clear], center: .center, startRadius: 4, endRadius: 60))
                .frame(width: 120, height: 120)
                .scaleEffect(hasArrived ? 1.25 : isGathering ? 0.7 : 0.4)
                .opacity(hasArrived ? 0.35 : isGathering ? 0.9 : 0)
            Circle().stroke(.white, lineWidth: 1.5)
                .frame(width: 52, height: 52)
                .scaleEffect(hasArrived && !reduceMotion ? 3.4 : 1)
                .opacity(isUpdated && !hasArrived ? 0.8 : 0)
            UpdateRing(progress: progress, lineWidth: 3)
                .frame(width: 54, height: 54)
                .scaleEffect(hasArrived && !reduceMotion ? 1.12 : 1)
                .opacity(showsRing && !hasArrived ? 1 : 0)
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 48, height: 48)
                .scaleEffect(scale)
        }
        .frame(width: 54, height: 56)
        .animation(reduceMotion ? .smooth(duration: 0.3) : .smooth(duration: 0.8), value: phase == .installing)
        .animation(.smooth(duration: 0.4), value: showsRing)
        .onChange(of: isUpdated, initial: true) {
            guard isUpdated else { return hasArrived = false }
            withAnimation(reduceMotion ? .smooth(duration: 0.3) : .spring(duration: 0.9, bounce: 0.25).delay(0.45)) { hasArrived = true }
        }
        .accessibilityHidden(true)
    }

    private var scale: CGFloat {
        if reduceMotion { return showsRing && !hasArrived ? 0.72 : 1 }
        if isGathering { return 0.62 }
        return showsRing && !hasArrived ? 0.72 : 1
    }
}
