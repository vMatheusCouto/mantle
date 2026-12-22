import AppKit
import MantleDesign
import SwiftUI

/// Counts up without any work in the app.
struct ElapsedTime: View {
    let since: Date

    var body: some View {
        Text(timerInterval: since...Date.distantFuture, countsDown: false)
            .monospacedDigit()
            .lineLimit(1)
    }
}

struct CallAlert: View {
    let call: Call

    var body: some View {
        HStack(spacing: PanelStyle.spacing) {
            icon.frame(width: 60, height: 60).accessibilityHidden(true)
            PanelHeading(Text(verbatim: name), detail: Text("On a call"))
            ElapsedTime(since: call.start)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(.green)
                .fixedSize()
        }
    }

    private var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: call.app.bundleID) }

    private var name: String {
        url.map { FileManager.default.displayName(atPath: $0.path).replacing(/\.app$/, with: "") } ?? String(localized: "Call")
    }

    @ViewBuilder private var icon: some View {
        if let url {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
        } else {
            Image(systemName: "phone.circle.fill").resizable().foregroundStyle(.green)
        }
    }
}

struct RecordingAlert: View {
    let duration: TimeInterval

    var body: some View {
        EventRow(EventSymbol("record.circle", tint: .red), title: Text("Recording Ended"), detail: Text("Screen Recording")) {
            Text(Duration.seconds(duration), format: .time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.red)
        }
    }
}
