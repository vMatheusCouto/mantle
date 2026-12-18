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
            case .granted where module.remaining.isEmpty:
                ContentUnavailableView("No Upcoming Events", systemImage: "calendar")
            case .granted:
                HStack(alignment: .top, spacing: 16) {
                    if let event = module.upcoming ?? module.remaining.first(where: { !$0.isAllDay }) ?? module.remaining.first {
                        EventDetail(event: event).frame(width: 240)
                        EventList(events: module.remaining.filter { $0.id != event.id })
                    }
                }
            case .notDetermined, .denied:
                VStack(spacing: 8) {
                    Text("See your next event in the notch").font(.headline)
                    Text("Events stay on this Mac.").font(.caption).foregroundStyle(.secondary)
                    Button(module.access == .denied ? "Open System Settings" : "Allow Calendar Access") {
                        module.requestAccess()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if module.access != .granted { module.refreshAccess() } }
    }
}

private struct EventDetail: View {
    let event: CalendarEvent
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title).font(.headline).lineLimit(2)
            EventTime(event: event).font(.callout).foregroundStyle(.secondary)
            if let location = event.location {
                Label(location, systemImage: "mappin.and.ellipse").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let link = event.link {
                Button("Join", systemImage: "video.fill") { openURL(link) }.buttonStyle(.borderedProminent)
            }
        }
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .leading) { Capsule().fill(event.color.swiftUI).frame(width: 4) }
    }
}

private struct EventTime: View {
    let event: CalendarEvent

    var body: some View {
        if event.isAllDay {
            Text("All day")
        } else {
            Text(event.start..<max(event.start, event.end), format: .interval.hour().minute())
        }
    }
}

private struct EventList: View {
    let events: [CalendarEvent]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(events) { event in
                    HStack(spacing: 8) {
                        Circle().fill(event.color.swiftUI).frame(width: 6, height: 6)
                        Text(event.title).lineLimit(1)
                        Spacer(minLength: 8)
                        if !Calendar.current.isDateInToday(event.start) {
                            Text(event.start, format: .dateTime.weekday()).foregroundStyle(.secondary)
                        }
                        EventTime(event: event).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.caption)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollIndicators(.never)
    }
}
