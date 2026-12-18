import AppKit
import Foundation
@_spi(Relay) import MantleSDK
import Synchronization

/// Passes activities from any app to Mantle.
///
/// It exists because only launchd can publish a Mach service. It keeps no
/// activities, and only Mantle itself may attach as the receiver.
public final class ActivityRelay: NSObject, NSXPCListenerDelegate, Sendable {
    /// NSXPCConnection is documented as safe to use from any thread.
    private struct Host: @unchecked Sendable { let connection: NSXPCConnection }

    // Set once and only compared or resumed, never mutated.
    private nonisolated(unsafe) let clients: NSXPCListener
    private nonisolated(unsafe) let hosts: NSXPCListener
    private let host = Mutex<Host?>(nil)

    public init(clients: NSXPCListener, hosts: NSXPCListener) {
        self.clients = clients
        self.hosts = hosts
        super.init()
    }

    public func start() {
        clients.delegate = self
        hosts.delegate = self
        clients.resume()
        hosts.resume()
    }

    public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        if listener === hosts {
            connection.exportedInterface = NSXPCInterface(with: (any HostRegistration).self)
            connection.exportedObject = HostSession { [weak self] in
                guard let connection = NSXPCConnection.current() else { return }
                let attached = Host(connection: connection)
                self?.host.withLock { $0 = attached }
            }
            connection.remoteObjectInterface = NSXPCInterface(with: (any ActivityHost).self)
            let identifier = ObjectIdentifier(connection)
            connection.invalidationHandler = { [weak self] in
                self?.host.withLock { host in
                    if let current = host, ObjectIdentifier(current.connection) == identifier { host = nil }
                }
            }
        } else {
            connection.exportedInterface = NSXPCInterface(with: (any ActivityService).self)
            connection.exportedObject = ClientSession(relay: self, source: Self.source(of: connection.processIdentifier))
        }
        connection.resume()
        return true
    }

    fileprivate func forward(
        reply: @escaping @Sendable (String?) -> Void,
        _ body: (any ActivityHost) -> Void
    ) {
        let attached = host.withLock { $0 }
        let proxy = attached?.connection.remoteObjectProxyWithErrorHandler { _ in reply(MantleService.notRunning) }
        guard let target = proxy as? any ActivityHost else { return reply(MantleService.notRunning) }
        body(target)
    }

    /// A label for the sender, used to group and block activities.
    private static func source(of pid: pid_t) -> String {
        if let identifier = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier { return identifier }
        var path = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        guard length > 0 else { return "unknown" }
        let bytes = path.prefix(Int(length)).map { UInt8(bitPattern: $0) }
        return URL(filePath: String(decoding: bytes, as: UTF8.self)).lastPathComponent
    }
}

private final class HostSession: NSObject, HostRegistration {
    private let onAttach: @Sendable () -> Void
    init(onAttach: @escaping @Sendable () -> Void) { self.onAttach = onAttach }

    func attach(reply: @escaping @Sendable () -> Void) {
        onAttach()
        reply()
    }
}

private final class ClientSession: NSObject, ActivityService {
    private let relay: ActivityRelay
    private let source: String

    init(relay: ActivityRelay, source: String) {
        self.relay = relay
        self.source = source
    }

    func publish(_ activity: Data, reply: @escaping @Sendable (String?) -> Void) {
        guard activity.count <= MantleService.maximumMessageSize else { return reply("The activity is too large.") }
        relay.forward(reply: reply) { $0.publish(activity, source: source, reply: reply) }
    }

    func end(_ id: String, reply: @escaping @Sendable (String?) -> Void) {
        relay.forward(reply: reply) { $0.end(id, source: source, reply: reply) }
    }
}
