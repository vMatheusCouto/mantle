import Foundation
import Sparkle
import UpdateFeature

/// Software updates. Off in builds without an update key, such as local ones.
@MainActor
final class Updater {
    static let shared = Updater()

    let module = UpdateModule()
    private let driver: UpdateDriver
    private let updater: SPUUpdater?

    var isAvailable: Bool { updater != nil }

    private init() {
        driver = UpdateDriver(module: module)
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        updater = key.isEmpty ? nil : SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
    }

    func start() { try? updater?.start() }
    func checkForUpdates() { updater?.checkForUpdates() }
}
