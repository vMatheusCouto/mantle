import Foundation
import Testing
@testable import MantleCore

@MainActor
struct FileDropModelTests {
    private let closed = CGSize(width: 180, height: 32)
    private func move(_ drop: FileDropModel, _ x: CGFloat, _ y: CGFloat, isReadable: Bool = true) {
        drop.moved(to: CGPoint(x: x, y: y), closed: closed, notchHeight: 32, isReadable: isReadable)
    }

    @Test func opensOnlyOnceTheFilesCanBeRead() {
        let drop = FileDropModel()
        move(drop, 0, 30, isReadable: false)
        #expect(!drop.isActive)
        move(drop, 0, 30)
        #expect(drop.isActive && drop.target == .keep)
        move(drop, 60, 150, isReadable: false)
        #expect(drop.isActive)
        move(drop, 400, 400)
        #expect(!drop.isActive && !drop.isNear)
        move(drop, 0, 150, isReadable: false)
        #expect(drop.isNear && !drop.isActive)
    }

    @Test func eachSideOfTheBarSendsDifferently() {
        let drop = FileDropModel()
        drop.destinations = ["a", "b"].map { .init(id: $0, title: $0, icon: nil) }
        move(drop, 0, 20)
        move(drop, -50, 190)
        #expect(drop.target == .send(0))
        move(drop, 50, 190)
        #expect(drop.target == .send(1))
        move(drop, 150, 190)
        #expect(drop.target == .send(1))
    }

    @Test func nothingMovesBetweenTheTargets() {
        let model = NotchModel(geometry: NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956),
            safeAreaTop: 32, auxiliaryLeftWidth: 645, auxiliaryRightWidth: 645, menuBarHeight: 33
        ), settings: MantleSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        let drop = model.drop
        drop.destinations = [.init(id: "a", title: "a", icon: nil)]
        move(drop, 0, 20)
        model.setHasFiles(true)
        let size = model.bodySize, bar = drop.barWidth
        move(drop, 0, 185)
        #expect(drop.target == .send(0) && model.bodySize == size && drop.barWidth == bar)
        move(drop, 0, 120)
        #expect(drop.target == .keep && model.bodySize == size)
        move(drop, 0, 190)
        #expect(drop.dropped() == .send(0) && !drop.isActive)
    }

    @Test func filesFromTheDockAimAtTheTabs() {
        let drop = FileDropModel()
        drop.destinations = ["a", "b"].map { .init(id: $0, title: $0, icon: nil) }
        drop.beginFromDock()
        drop.movedFromDock(to: CGPoint(x: 50, y: 120), panelHeight: 180)
        #expect(drop.target == .keep && drop.isFromDock && !drop.isActive)
        drop.movedFromDock(to: CGPoint(x: 50, y: 200), panelHeight: 180)
        #expect(drop.target == .send(1))
        // Still being dragged outside, so the bar stays as it is.
        drop.exited()
        #expect(drop.target == .keep && drop.isFromDock)
        drop.movedFromDock(to: CGPoint(x: -50, y: 200), panelHeight: 180)
        #expect(drop.dropped() == .send(0) && !drop.isFromDock)
    }

    @Test func keepsFilesThatNothingCanSend() {
        let drop = FileDropModel()
        move(drop, 0, 20)
        move(drop, 0, 190)
        #expect(drop.target == .keep)
    }

    @Test func filesComeBeforeOtherPresentations() {
        var machine = NotchStateMachine()
        machine.handle(.filesChanged(isPresent: true))
        machine.handle(.open)
        machine.handle(.activityChanged(isActive: true))
        machine.handle(.alertChanged(isActive: true))
        #expect(machine.presentation == .files)
        machine.handle(.filesChanged(isPresent: false))
        #expect(machine.presentation == .peek)
    }
}
