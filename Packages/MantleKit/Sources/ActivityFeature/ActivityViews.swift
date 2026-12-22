import MantleDesign
import MantleSDK
import SwiftUI

struct ActivityIcon: View {
    let activity: Activity?

    var body: some View {
        if let activity {
            Image(systemName: activity.symbolName)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityLabel(activity.title)
        }
    }
}

struct ActivityProgressView: View {
    let progress: Activity.Progress?

    var body: some View {
        switch progress {
        case .indeterminate:
            ProgressView().controlSize(.small).accessibilityLabel("Progress")
        case .determinate(let value):
            ProgressView(value: value).progressViewStyle(.circular).controlSize(.small).tint(.white)
                .accessibilityLabel("Progress")
        case .countdown(let date):
            Text(timerInterval: min(.now, date)...date, countsDown: true).monospacedDigit().lineLimit(1)
        case nil:
            EmptyView()
        }
    }
}

struct ActivityAlert: View {
    let activity: Activity

    var body: some View {
        EventRow(
            EventSymbol(activity.symbolName, tint: activity.priority == .high ? .orange : .white),
            title: Text(verbatim: activity.title),
            detail: activity.subtitle.map { Text(verbatim: $0) }
        ) {
            ActivityProgressView(progress: activity.progress).font(PanelStyle.title).foregroundStyle(.white)
        }
    }
}

struct ActivityPanel: View {
    let module: ActivityModule

    var body: some View {
        let items = module.store.items
        if items.isEmpty {
            PanelMessage("No Activities", symbol: "app.badge.fill", detail: "Activities from other apps appear here.")
        } else if items.count == 1, let item = items.first {
            ActivityDetail(activity: item.activity) { module.dismiss(item.id) }
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(items.reversed()) { item in
                        ActivityRow(activity: item.activity) { module.dismiss(item.id) }
                    }
                }
            }
            .scrollIndicators(.never)
            .frame(height: PanelStyle.tileSize)
        }
    }
}

private struct ActivityDetail: View {
    let activity: Activity
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: PanelStyle.spacing) {
            SymbolTile(activity.symbolName)
            VStack(alignment: .leading, spacing: 0) {
                PanelHeading(Text(verbatim: activity.title), detail: activity.subtitle.map { Text(verbatim: $0) })
                Spacer(minLength: 0)
                switch activity.progress {
                case .determinate(let value):
                    HStack(spacing: 8) {
                        SlimBar(fraction: value)
                        Text(value, format: .percent.precision(.fractionLength(0)))
                            .font(PanelStyle.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                case .indeterminate:
                    ProgressView().progressViewStyle(.linear).tint(.white).accessibilityLabel("Progress")
                case .countdown:
                    ActivityProgressView(progress: activity.progress)
                        .font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                case nil:
                    EmptyView()
                }
                Spacer(minLength: 0)
                GlyphButton("Dismiss", symbol: "xmark", size: 22, action: onDismiss).frame(maxWidth: .infinity)
            }
        }
        .frame(height: PanelStyle.tileSize)
    }
}

private struct ActivityRow: View {
    let activity: Activity
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: activity.symbolName)
                .font(.system(size: 18, weight: .medium)).foregroundStyle(.white).frame(width: 28)
                .accessibilityHidden(true)
            PanelHeading(Text(verbatim: activity.title), detail: activity.subtitle.map { Text(verbatim: $0) })
            ActivityProgressView(progress: activity.progress).font(PanelStyle.detail)
            Button("Dismiss", systemImage: "xmark", action: onDismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
        }
        .frame(minHeight: 34)
    }
}
