import Foundation
@_spi(Relay) import MantleSDK

/// The app's side of the relay. Reattaches whenever the relay restarts.
@MainActor
final class HostConnection {
    private let makeConnection: @MainActor () -> NSXPCConnection
    private let receiver: Receiver
    private var connection: NSXPCConnection?
    private var retry: Task<Void, Never>?
    private var failures = 0
    /// Tells callbacks of the current connection from those of an old one.
    private var generation = 0

    init(
        makeConnection: @escaping @MainActor () -> NSXPCConnection,
        publish: @escaping @MainActor (Data, String) -> String?,
        end: @escaping @MainActor (String, String) -> Void
    ) {
        self.makeConnection = makeConnection
        receiver = Receiver(publish: publish, end: end)
    }

    func start() {
        guard connection == nil else { return }
        let connection = makeConnection()
        connection.exportedInterface = NSXPCInterface(with: (any ActivityHost).self)
        connection.exportedObject = receiver
        connection.remoteObjectInterface = NSXPCInterface(with: (any HostRegistration).self)
        generation += 1
        let lost: @Sendable () -> Void = { [weak self, generation] in
            Task { @MainActor in
                guard let self, self.connection != nil, self.generation == generation else { return }
                self.reconnect()
            }
        }
        connection.interruptionHandler = lost
        connection.invalidationHandler = lost
        self.connection = connection
        connection.resume()
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in lost() } as? any HostRegistration
        proxy?.attach { [weak self] in
            Task { @MainActor in self?.failures = 0 }
        }
    }

    func stop() {
        retry?.cancel()
        retry = nil
        let connection = connection
        self.connection = nil
        connection?.invalidate()
    }

    private func reconnect() {
        stop()
        // Backs off to a minute, so a missing relay costs nothing noticeable.
        failures = min(failures + 1, 6)
        let delay = min(1 << (failures - 1), 60)
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.start()
        }
    }
}

private final class Receiver: NSObject, ActivityHost, Sendable {
    private let onPublish: @MainActor @Sendable (Data, String) -> String?
    private let onEnd: @MainActor @Sendable (String, String) -> Void

    init(
        publish: @escaping @MainActor (Data, String) -> String?,
        end: @escaping @MainActor (String, String) -> Void
    ) {
        onPublish = publish
        onEnd = end
    }

    func publish(_ activity: Data, source: String, reply: @escaping @Sendable (String?) -> Void) {
        Task { @MainActor in reply(onPublish(activity, source)) }
    }

    func end(_ id: String, source: String, reply: @escaping @Sendable (String?) -> Void) {
        Task { @MainActor in
            onEnd(id, source)
            reply(nil)
        }
    }
}
