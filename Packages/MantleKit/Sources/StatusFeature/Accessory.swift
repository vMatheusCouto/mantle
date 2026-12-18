import Foundation
import GameController

/// Something that just connected and deserves more than an icon.
struct Accessory: Sendable, Equatable {
    enum Kind: Sendable { case headphones, controller }

    let kind: Kind
    let name: String
    var battery: Int?

    var symbolName: String {
        switch kind {
        case .headphones: headphonesSymbolName
        case .controller: "gamecontroller.fill"
        }
    }

    /// Names usually keep the model, as in "Someone's AirPods Pro".
    private var headphonesSymbolName: String {
        let name = name.lowercased()
        if name.contains("airpods max") { return "airpods.max" }
        if name.contains("airpods pro") { return "airpods.pro" }
        if name.contains("airpods") { return "airpods" }
        if name.contains("beats") { return "beats.headphones" }
        return "headphones"
    }
}

/// Reports game controllers as they connect.
@MainActor
final class ControllerMonitor {
    private var observer: NSObjectProtocol?

    func start(onConnect: @escaping @MainActor (Accessory) -> Void) {
        guard observer == nil else { return }
        // Controllers that were already connected are reported right after launch.
        let quietUntil = ContinuousClock.now + .seconds(2)
        observer = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { notification in
            guard ContinuousClock.now > quietUntil, let controller = notification.object as? GCController else { return }
            let battery = controller.battery.flatMap { $0.batteryState == .unknown ? nil : Int(($0.batteryLevel * 100).rounded()) }
            let accessory = Accessory(kind: .controller, name: controller.vendorName ?? controller.productCategory, battery: battery)
            MainActor.assumeIsolated { onConnect(accessory) }
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }
}
