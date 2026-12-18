import Foundation

/// Wire protocol between clients, the relay and the app.
@_spi(Relay)
public enum MantleService {
    public static let clientName = "io.github.vmatheuscouto.Mantle.activities"
    public static let hostName = "io.github.vmatheuscouto.Mantle.activities.host"
    public static let maximumMessageSize = 64 * 1024
    /// Reply sent when no app is connected to the relay.
    public static let notRunning = "not-running"
}

/// Offered to clients. Replies carry nil on success or a reason.
@_spi(Relay)
@objc(MantleActivityService)
public protocol ActivityService {
    func publish(_ activity: Data, reply: @escaping @Sendable (String?) -> Void)
    func end(_ id: String, reply: @escaping @Sendable (String?) -> Void)
}

/// Implemented by the app. `source` identifies the sending process.
@_spi(Relay)
@objc(MantleActivityHost)
public protocol ActivityHost {
    func publish(_ activity: Data, source: String, reply: @escaping @Sendable (String?) -> Void)
    func end(_ id: String, source: String, reply: @escaping @Sendable (String?) -> Void)
}

/// Offered to the app, which calls it once to attach itself.
@_spi(Relay)
@objc(MantleHostRegistration)
public protocol HostRegistration {
    func attach(reply: @escaping @Sendable () -> Void)
}
