import Foundation
@_spi(Relay) import MantleSDK
import Synchronization
import Testing
@testable import MantleRelay

/// Exercises the real XPC path through anonymous listeners.
struct RelayTests {
    private final class FakeHost: NSObject, ActivityHost, Sendable {
        let received = Mutex<[String]>([])

        func publish(_ activity: Data, source: String, reply: @escaping @Sendable (String?) -> Void) {
            let decoded = try? JSONDecoder().decode(Activity.self, from: activity)
            received.withLock { $0.append("publish \(decoded?.title ?? "?")") }
            reply(decoded?.title == "bad" ? "refused" : nil)
        }

        func end(_ id: String, source: String, reply: @escaping @Sendable (String?) -> Void) {
            received.withLock { $0.append("end \(id)") }
            reply(nil)
        }
    }

    @Test func releaseBuildsPinTheTeam() {
        #expect(!ActivityRelay.hostRequirement(team: nil).contains("subject.OU"))
        #expect(ActivityRelay.hostRequirement(team: "ABCDE12345").hasSuffix("certificate leaf[subject.OU] = \"ABCDE12345\""))
    }

    @Test func forwardsToTheAttachedAppOnly() async throws {
        let clients = NSXPCListener.anonymous()
        let hosts = NSXPCListener.anonymous()
        let relay = ActivityRelay(clients: clients, hosts: hosts)
        relay.start()
        let client = MantleClient(connection: NSXPCConnection(listenerEndpoint: clients.endpoint))

        await #expect(throws: MantleError.unavailable) {
            try await client.publish(Activity(id: "a", title: "early", symbolName: "hammer"))
        }

        let host = FakeHost()
        let connection = NSXPCConnection(listenerEndpoint: hosts.endpoint)
        connection.exportedInterface = NSXPCInterface(with: (any ActivityHost).self)
        connection.exportedObject = host
        connection.remoteObjectInterface = NSXPCInterface(with: (any HostRegistration).self)
        connection.resume()
        await withCheckedContinuation { continuation in
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in continuation.resume() }
            (proxy as? any HostRegistration)?.attach { continuation.resume() }
        }

        try await client.publish(Activity(id: "a", title: "good", symbolName: "hammer"))
        await #expect(throws: MantleError.rejected("refused")) {
            try await client.publish(Activity(id: "b", title: "bad", symbolName: "hammer"))
        }
        try await client.end("a")
        #expect(host.received.withLock { $0 } == ["publish good", "publish bad", "end a"])

        await #expect(throws: MantleError.rejected("The activity is too large.")) {
            try await client.publish(Activity(id: "c", title: String(repeating: "x", count: 100_000), symbolName: "x"))
        }
        connection.invalidate()
        withExtendedLifetime(relay) {}
    }
}
