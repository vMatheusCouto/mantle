import MantleDesign
import SwiftUI

extension CalendarEvent.Color {
    var swiftUI: Color { Color(.sRGB, red: red, green: green, blue: blue) }
}

struct CalendarCompactIcon: View {
    let event: CalendarEvent?

    var body: some View {
        Image(systemName: "\(Calendar.current.component(.day, from: event?.start ?? .now)).calendar")
            .foregroundStyle(event?.color.swiftUI ?? .white)
            .accessibilityLabel(event?.title ?? "")
    }
}

struct CalendarCompactTime: View {
    let event: CalendarEvent?

    var body: some View {
        if let event {
            // Ticks count from the event, as whole minutes of the clock would be early.
            TimelineView(.periodic(from: Self.firstTick(before: event.start, now: .now), by: 60)) { context in
                Group {
                    // A tick may land a moment early.
                    switch event.start.timeIntervalSince(context.date) {
                    case ...0.5: Text("Now")
                    case ...(Self.countdown + 0.5): Text(timerInterval: min(context.date, event.start)...event.start, showsHours: false)
                    default: Text(Self.remaining(until: event.start, from: context.date))
                    }
                }
                .monospacedDigit()
                .lineLimit(1)
            }
        }
    }
}

extension CalendarCompactTime {
    static let countdown: TimeInterval = 5 * 60

    static func firstTick(before start: Date, now: Date) -> Date {
        start - (start.timeIntervalSince(now) / 60).rounded(.up) * 60
    }

    static func remaining(until start: Date, from now: Date, width: Duration.UnitsFormatStyle.UnitWidth = .narrow) -> String {
        // A tick may land a moment early.
        let minutes = max(1, ((start.timeIntervalSince(now) - 0.5) / 60).rounded(.up))
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: width))
    }
}

struct CalendarAlert: View {
    let event: CalendarEvent
    let onJoin: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        MantleDesign.EventRow(
            EventSymbol("\(Calendar.current.component(.day, from: event.start)).calendar", tint: event.color.swiftUI),
            title: Text(verbatim: event.title),
            detail: detail
        ) {
            if let link = event.link {
                Button {
                    openURL(link)
                    onJoin()
                } label: {
                    Text("Join").foregroundStyle(.white)
                }
                .buttonStyle(.glassProminent)
                .tint(.green)
            }
        }
    }

    private var detail: Text {
        let now = Date.now
        let when = event.start.timeIntervalSince(now) < 30
            ? Text("Starting now") : Text("In \(CalendarCompactTime.remaining(until: event.start, from: now, width: .abbreviated))")
        guard event.link == nil, let location = event.location, !location.isEmpty else { return when }
        return Text("\(when) · \(location)")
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
