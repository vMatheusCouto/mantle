import AppKit
import MantleDesign
import Observation
import SwiftUI

/// The open panel, as two fingers push its song aside: all of it follows them,
/// and either springs back or makes room for the next one.
@MainActor
@Observable
final class SongTurn {
    /// How far the fingers have to go for another song.
    static let distance: CGFloat = 64

    private(set) var offset: CGFloat = 0
    private(set) var opacity = 1.0
    private(set) var blur: CGFloat = 0
    @ObservationIgnored private var drag: CGFloat = 0
    @ObservationIgnored private var turning: Task<Void, Never>?

    /// Whether letting go now means another song.
    var isFar: Bool { abs(drag) >= Self.distance }

    /// Returns whether letting go now began to mean another song.
    func move(to drag: CGFloat) -> Bool {
        turning?.cancel()
        let wasFar = isFar
        self.drag = drag
        place(drag / (1 + abs(drag) / 220), 1 - min(abs(drag) / 320, 0.55), with: .interactiveSpring(response: 0.14, dampingFraction: 0.9))
        return isFar && !wasFar
    }

    /// Where a flick was heading counts, not only how far it went. Returns nil
    /// if the song stays.
    func release(velocity: CGFloat) -> Bool? {
        let aim = drag + velocity * 0.12
        defer { drag = 0 }
        guard abs(aim) >= Self.distance, aim * drag > 0 else {
            place(0, 1, with: .spring(duration: 0.38, bounce: 0.16))
            return nil
        }
        return aim < 0
    }

    /// - Parameter hasChanged: Whether the next song is there already.
    func turn(forward: Bool, hasChanged: @escaping @MainActor () -> Bool) {
        turning?.cancel()
        let side: CGFloat = forward ? -1 : 1
        place(side * 130, 0, with: .easeOut(duration: 0.17))
        turning = Task {
            // The same song may start over, so this does not wait forever.
            for step in 0..<11 {
                try? await Task.sleep(for: .milliseconds(45))
                guard !Task.isCancelled else { return }
                if step >= 3, hasChanged() { break }
            }
            place(-side * 80, 0, with: nil)
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else { return }
            place(0, 1, with: .spring(duration: 0.44, bounce: 0.12))
        }
    }

    private func place(_ offset: CGFloat, _ opacity: Double, with animation: Animation?) {
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        var transaction = Transaction(animation: isStill && animation != nil ? .easeOut(duration: 0.15) : animation)
        transaction.disablesAnimations = animation == nil
        withTransaction(transaction) {
            self.offset = isStill ? 0 : offset
            self.opacity = opacity
            // Out of focus as far as it is gone.
            blur = isStill ? 0 : (1 - opacity) * 14
        }
    }
}

extension View {
    func turning(_ turn: SongTurn) -> some View { blur(radius: turn.blur).offset(x: turn.offset).opacity(turn.opacity) }
}
