import AppKit
import SwiftUI

/// Something only the user can turn on, in System Settings.
enum Errand {
    case calendar, accessibility

    fileprivate var title: LocalizedStringKey {
        switch self {
        case .calendar: "Turn on Mantle under Calendars"
        case .accessibility:
            if #available(macOS 27.3, *) { "Click +, then choose Mantle" } else { "Turn on Mantle under Accessibility" }
        }
    }

    fileprivate var detail: LocalizedStringKey {
        if self == .accessibility, #available(macOS 27.3, *) {
            "It is under Recently Requested. Then choose Override System Protections."
        } else {
            "Then the setup continues by itself."
        }
    }
}

/// All that stays of the setup meanwhile, so there is always a way back.
struct ErrandCard: View {
    /// Of the window around it, with the notch on top.
    static let size = CGSize(width: 520, height: 220)

    let errand: Errand
    let onReturn: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(errand.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(errand.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button("Back to Setup", action: onReturn)
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .fixedSize()
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(width: 480, height: 68)
        // Dark enough to read over any window.
        .glassEffect(.regular.tint(.black.opacity(0.55)), in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
