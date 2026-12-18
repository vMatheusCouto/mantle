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
            ProgressView().controlSize(.small)
        case .determinate(let value):
            ProgressView(value: value).progressViewStyle(.circular).controlSize(.small)
        case .countdown(let date):
            Text(timerInterval: min(.now, date)...date, countsDown: true).monospacedDigit().lineLimit(1)
        case nil:
            EmptyView()
        }
    }
}

struct ActivityPanel: View {
    let module: ActivityModule

    var body: some View {
        if module.store.items.isEmpty {
            ContentUnavailableView(
                "No Activities",
                systemImage: "app.badge",
                description: Text("Activities from other apps appear here.")
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(module.store.items.reversed()) { item in
                        ActivityRow(activity: item.activity) { module.dismiss(item.id) }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

private struct ActivityRow: View {
    let activity: Activity
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: activity.symbolName).font(.title3).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let subtitle = activity.subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if case .determinate(let value) = activity.progress {
                    ProgressView(value: value)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            switch activity.progress {
            case .indeterminate, .countdown: ActivityProgressView(progress: activity.progress)
            case .determinate, nil: EmptyView()
            }
            Button("Dismiss", systemImage: "xmark", action: onDismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.small)
        }
    }
}
