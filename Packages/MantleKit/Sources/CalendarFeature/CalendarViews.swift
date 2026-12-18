import MantleDesign
import SwiftUI

extension CalendarEvent.Color {
    var swiftUI: Color { Color(.sRGB, red: red, green: green, blue: blue) }
}

struct CalendarCompactIcon: View {
    let event: CalendarEvent?

    var body: some View {
        Image(systemName: "calendar")
            .foregroundStyle(event?.color.swiftUI ?? .primary)
            .accessibilityLabel(event?.title ?? "")
    }
}

struct CalendarCompactTime: View {
    let event: CalendarEvent?

    var body: some View {
        if let event {
            if event.start > .now {
                Text(timerInterval: min(.now, event.start)...event.start, countsDown: true).monospacedDigit().lineLimit(1)
            } else {
                Text("Now").lineLimit(1)
            }
        }
    }
}

struct CalendarPanel: View {
    let module: CalendarModule

    var body: some View {
        Group {
            switch module.access {
            case .granted:
                if let event = module.featured {
                    HStack(spacing: PanelStyle.spacing) {
                        DateTile(date: event.start)
                        VStack(alignment: .leading, spacing: 0) {
                            EventDetail(event: event)
                            Spacer(minLength: 0)
                            ForEach(module.remaining.filter { $0.id != event.id }.prefix(2)) { EventRow(event: $0) }
                        }
                    }
                    .frame(height: PanelStyle.tileSize)
                } else {
                    PanelMessage("No Upcoming Events", symbol: "calendar", detail: "You are free for the next two days.")
                }
            case .notDetermined, .denied:
                PanelMessage("See What Is Next", symbol: "calendar", detail: "Events stay on this Mac.") {
                    Button(module.access == .denied ? "Open System Settings" : "Allow Calendar Access") {
                        module.requestAccess()
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                }
            }
        }
        .onAppear { if module.access != .granted { module.refreshAccess() } }
    }
}

private struct DateTile: View {
    let date: Date

    var body: some View {
        VStack(spacing: -2) {
            Text(date, format: .dateTime.weekday(.abbreviated)).font(PanelStyle.title).foregroundStyle(.red)
            Text(date, format: .dateTime.day()).font(.system(size: 44, weight: .medium, design: .rounded)).foregroundStyle(.white)
        }
        .frame(width: PanelStyle.tileSize, height: PanelStyle.tileSize)
        .tileGlass()
        .accessibilityElement(children: .combine)
    }
}

private struct EventDetail: View {
    let event: CalendarEvent
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(event.color.swiftUI).frame(width: 4, height: 32)
            PanelHeading(Text(event.title), detail: event.timeText)
            if let link = event.link {
                Button("Join") { openURL(link) }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .tint(.green)
            }
        }
    }
}

private struct EventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(event.color.swiftUI).frame(width: 4, height: 12)
            Text(event.title).foregroundStyle(.white)
            Spacer(minLength: 8)
            event.timeText.foregroundStyle(.secondary).monospacedDigit().layoutPriority(1)
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .frame(height: 19)
        .accessibilityElement(children: .combine)
    }
}

extension CalendarEvent {
    fileprivate var timeText: Text {
        if isAllDay { return Text("All day") }
        return Text(start..<max(start, end), format: .interval.hour().minute())
    }
}
