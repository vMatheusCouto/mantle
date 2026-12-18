import Foundation

public enum MantleError: Error, Equatable, LocalizedError {
    /// Mantle is not installed, not running, or has activities turned off.
    case unavailable
    /// Mantle refused the activity.
    case rejected(String)

    public var errorDescription: String? {
        switch self {
        case .unavailable: "Mantle is not running."
        case .rejected(let reason): reason
        }
    }
}

/// Shows activities from your app in the notch.
///
///     let mantle = MantleClient()
///     try await mantle.publish(Activity(id: "export", title: "Exporting", symbolName: "film"))
///     try await mantle.end("export")
///
/// Publishing again with the same identifier updates the activity. Sandboxed
/// apps need a Mach lookup exception for
/// `io.github.vmatheuscouto.Mantle.activities`.
public final class MantleClient: @unchecked Sendable {
    // NSXPCConnection is documented as safe to use from any thread.
    private let connection: NSXPCConnection

    public convenience init() {
        self.init(connection: NSXPCConnection(machServiceName: MantleService.clientName))
    }

    @_spi(Relay)
    public init(connection: NSXPCConnection) {
        self.connection = connection
        connection.remoteObjectInterface = NSXPCInterface(with: (any ActivityService).self)
        connection.resume()
    }

    deinit { connection.invalidate() }

    /// Shows an activity, or updates the one with the same identifier.
    public func publish(_ activity: Activity) async throws {
        let data = try JSONEncoder().encode(activity)
        try await call { $0.publish(data, reply: $1) }
    }

    /// Removes an activity. Does nothing if it already ended.
    public func end(_ id: Activity.ID) async throws {
        try await call { $0.end(id, reply: $1) }
    }

    private func call(_ body: (any ActivityService, @escaping @Sendable (String?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            // XPC calls exactly one of the error handler and the reply.
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in
                continuation.resume(throwing: MantleError.unavailable)
            }
            guard let service = proxy as? any ActivityService else {
                continuation.resume(throwing: MantleError.unavailable)
                return
            }
            body(service) { reason in
                switch reason {
                case nil: continuation.resume()
                case MantleService.notRunning: continuation.resume(throwing: MantleError.unavailable)
                case let reason?: continuation.resume(throwing: MantleError.rejected(reason))
                }
            }
        }
    }
}
